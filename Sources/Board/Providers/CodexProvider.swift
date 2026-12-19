import Foundation
import CryptoKit

func accountScope(_ identifier: String) -> String {
    SHA256.hash(data: Data(identifier.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
}

struct APISpend: Codable, Equatable, Sendable {
    let scope: String
    let start: Date
    let end: Date
    let amount: Double
}

struct CodexProvider: QuotaProvider {
    let id: ProviderID = .codex
    var session: URLSession = BoardHTTP.session
    var credentials: @Sendable () -> (Data?, String?) = {
        let file = URL(fileURLWithPath: "\(NSHomeDirectory())/.codex/auth.json")
        return (try? Data(contentsOf: file), KeychainStore.read(.openaiAdminKey))
    }

    static let apiCreditRowID = "codex-api-credit"

    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot {
        let now = Date()
        let (authData, adminKey) = credentials()
        guard let authData,
              let auth = try? JSONDecoder().decode(CodexAuthFile.self, from: authData),
              let token = auth.tokens?.accessToken,
              !token.isEmpty
        else {
            return ProviderCardSnapshot(
                providerID: .codex,
                planTier: nil,
                rows: [],
                extraMetrics: [],
                sourceLabel: nil,
                fetchedAt: now,
                health: .unauthenticated(title: "未检测到登录", detail: "请在终端运行 codex 登录")
            )
        }

        let accountID = auth.tokens?.accountId
        let scope = accountScope(accountID.flatMap { $0.isEmpty ? nil : $0 } ?? token)
        let cached = cached?.accountScope == scope ? cached : nil
        async let apiCreditTask: APICreditResult? = {
            guard let adminKey, !adminKey.isEmpty else { return nil }
            return await fetchOpenAIAPICredit(adminKey: adminKey, now: now)
        }()

        guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else {
            return fallback(cached: cached, detail: "接口地址无效", now: now)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let accountID, !accountID.isEmpty {
            request.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
        }
        request.setValue("codex-cli", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return fallback(cached: cached, detail: "网络响应异常", now: now)
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                return ProviderCardSnapshot(
                    providerID: .codex,
                    planTier: cached?.planTier,
                    rows: [],
                    extraMetrics: [],
                    sourceLabel: "~/.codex/auth.json",
                    fetchedAt: now,
                    health: .unauthenticated(title: "凭证已过期", detail: "打开 Codex CLI 后自动恢复")
                )
            }
            guard (200..<300).contains(http.statusCode) else {
                return fallback(cached: cached, detail: "HTTP \(http.statusCode)", now: now)
            }

            let usage = try JSONDecoder().decode(CodexUsageResponse.self, from: data)
            let plan = BoardHTTP.formatPlanName(usage.planType)

            var rows: [QuotaRow] = []
            func append(_ window: CodexRateWindow?, prefix: String? = nil) {
                guard let window, let row = makeRow(window: window, prefix: prefix, now: now),
                      !rows.contains(where: { $0.id == row.id }) else { return }
                rows.append(row)
            }
            append(usage.rateLimit?.primaryWindow)
            append(usage.rateLimit?.secondaryWindow)
            for item in usage.additionalRateLimits ?? [] {
                guard let prefix = item.limitName?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !prefix.isEmpty else { continue }
                append(item.rateLimit?.primaryWindow, prefix: prefix)
                append(item.rateLimit?.secondaryWindow, prefix: prefix)
            }
            var spend: APISpend?
            var extras: [ExtraMetric] = []
            var sourceLabel = "~/.codex/auth.json"
            if let apiResult = await apiCreditTask {
                switch apiResult {
                case .row(let apiRow, let reading):
                    spend = reading
                    rows.append(apiRow)
                    sourceLabel = "auth.json + Admin Key"
                case .error(let message):
                    extras.append(ExtraMetric(id: "codex-api-error", label: "API", valueText: message))
                }
            }

            if rows.isEmpty && extras.isEmpty {
                return fallback(cached: cached, detail: "接口未返回额度窗口", now: now)
            }

            return ProviderCardSnapshot(
                providerID: .codex,
                planTier: plan,
                rows: rows,
                extraMetrics: extras,
                sourceLabel: sourceLabel,
                fetchedAt: now,
                health: rows.isEmpty ? .warning(title: "拉取失败", detail: extras.first?.valueText ?? "未返回额度") : .live,
                accountScope: scope, apiSpend: spend
            )
        } catch {
            return fallback(cached: cached, detail: BoardHTTP.describeError(error), now: now)
        }
    }

    // MARK: - OpenAI Platform API Monthly Credit (Read-Only Admin Key)

    private enum APICreditResult: Sendable {
        case row(QuotaRow, APISpend)
        case error(String)
    }

    private func fetchOpenAIAPICredit(adminKey: String, now: Date) async -> APICreditResult {
        let keyScope = accountScope(adminKey)
        let cycle = Self.billingCycleRange(anchor: SettingsStore.billingAnchor, now: now)
        let budgetUSD = SettingsStore.storedOpenAIMonthlyBudgetUSD
        var totalSpentUSD: Double = 0
        var nextPage: String? = nil
        // OpenAI /v1/organization/costs 仅支持按 UTC 自然日（1d）分桶。
        // 若传入当天中途的 end_time，接口会过滤掉“今天尚未结束”的分桶导致当日费用为 0，
        // 因此省略 end_time 以包含当日实时累计。
        let startEpoch = Int(cycle.start.timeIntervalSince1970)

        var seen = Set<String>()
        for page in 0..<6 {
            var components = URLComponents(string: "https://api.openai.com/v1/organization/costs")
            var queryItems = [
                URLQueryItem(name: "start_time", value: "\(startEpoch)"),
                URLQueryItem(name: "bucket_width", value: "1d"),
                URLQueryItem(name: "limit", value: "31")
            ]
            if let nextPage, !nextPage.isEmpty {
                queryItems.append(URLQueryItem(name: "page", value: nextPage))
            }
            components?.queryItems = queryItems
            guard let url = components?.url else {
                return .error("接口地址无效")
            }

            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.setValue("Bearer \(adminKey)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")

            do {
                let (data, response) = try await session.data(for: req)
                guard let http = response as? HTTPURLResponse else {
                    return .error("响应异常")
                }
                if http.statusCode == 401 || http.statusCode == 403 {
                    return .error("账单访问被拒绝，请检查密钥和权限")
                }
                guard (200..<300).contains(http.statusCode) else {
                    return .error("HTTP \(http.statusCode)")
                }

                let decoded = try JSONDecoder().decode(OpenAICostsResponse.self, from: data)
                guard !decoded.data.isEmpty else { return .error("未返回账单数据") }
                for bucket in decoded.data {
                    for result in bucket.results {
                        let value = result.amount.value.doubleValue
                        guard result.amount.currency.lowercased() == "usd", value.isFinite else {
                            return .error("账单金额异常")
                        }
                        totalSpentUSD += value
                    }
                }
                guard decoded.hasMore else { break }
                guard let cursor = decoded.nextPage, !cursor.isEmpty,
                      seen.insert(cursor).inserted, page < 5 else { return .error("账单数据不完整") }
                nextPage = cursor
            } catch {
                return .error(BoardHTTP.describeError(error))
            }
        }

        guard totalSpentUSD.isFinite else { return .error("账单金额异常") }
        let reading = APISpend(scope: keyScope, start: cycle.start, end: cycle.resetAt, amount: totalSpentUSD)
        let offsetUSD = SettingsStore.storedOpenAICostOffset(for: reading)
        let adjustedSpentUSD = max(0, totalSpentUSD - offsetUSD)
        let safeBudget = max(1, budgetUSD)
        let remainingUSD = max(0, safeBudget - adjustedSpentUSD)
        let remainingPercent = max(0, min(100, remainingUSD * 100.0 / safeBudget))
        let detail = "\(Self.formatCompactUSD(remainingUSD)) / \(Self.formatCompactUSD(safeBudget))"

        return .row(QuotaRow(
            id: Self.apiCreditRowID,
            label: "API",
            remainingPercent: remainingPercent,
            resetAt: cycle.resetAt,
            detailText: detail,
            isCompactStrip: true
        ), reading)
    }

    // 沿用升级前的预算起点，始终从原始锚点推算，避免 31 日经过短月后逐月提前。
    static func billingCycleRange(anchor: Date?, now: Date) -> (start: Date, resetAt: Date) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let month = utc.dateInterval(of: .month, for: now)!
        guard let anchor, anchor <= now else { return (month.start, month.end) }
        let origin = utc.dateInterval(of: .month, for: anchor)!.start
        var index = utc.dateComponents([.month], from: origin, to: month.start).month ?? 0
        if utc.date(byAdding: .month, value: index, to: anchor)! > now { index -= 1 }
        return (utc.date(byAdding: .month, value: index, to: anchor)!,
                utc.date(byAdding: .month, value: index + 1, to: anchor)!)
    }

    static func formatCompactUSD(_ dollars: Double) -> String {
        let rounded = (dollars * 100).rounded() / 100
        if abs(rounded - rounded.rounded()) < 0.005 {
            return String(format: "$%.0f", rounded)
        }
        if abs((rounded * 10) - (rounded * 10).rounded()) < 0.05 {
            return String(format: "$%.1f", rounded)
        }
        return String(format: "$%.2f", rounded)
    }

    // MARK: - Helpers

    private func makeRow(window: CodexRateWindow, prefix: String?, now: Date) -> QuotaRow? {
        guard let used = window.usedPercent, used.isFinite else { return nil }
        let baseLabel = DurationFormatter.windowLabel(seconds: window.limitWindowSeconds ?? 0)
        let label: String
        if let prefix, !prefix.isEmpty {
            label = "\(prefix) · \(baseLabel)"
        } else {
            label = baseLabel
        }

        let id = "codex-\(prefix ?? "main")-\(window.limitWindowSeconds ?? 0)"
        let remaining = max(0, min(100, 100.0 - used))

        let resetAt: Date?
        if let epoch = window.resetAt, epoch > 0 {
            resetAt = Date(timeIntervalSince1970: epoch)
        } else if let after = window.resetAfterSeconds, after > 0 {
            resetAt = now.addingTimeInterval(after)
        } else {
            resetAt = nil
        }

        return QuotaRow(
            id: id,
            label: label,
            remainingPercent: remaining,
            resetAt: resetAt
        )
    }

    private func fallback(cached: ProviderCardSnapshot?, detail: String, now: Date) -> ProviderCardSnapshot {
        if let cached, !cached.rows.isEmpty {
            return cached.cachedCopy(reason: detail)
        }
        return ProviderCardSnapshot(
            providerID: .codex,
            planTier: nil,
            rows: [],
            extraMetrics: [],
            sourceLabel: nil,
            fetchedAt: now,
            health: .warning(title: "拉取失败", detail: detail)
        )
    }
}

private struct CodexAuthFile: Decodable {
    let tokens: Tokens?

    struct Tokens: Decodable {
        let accessToken: String?
        let accountId: String?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case accountId = "account_id"
        }
    }
}

private struct CodexUsageResponse: Decodable {
    let planType: String?
    let rateLimit: RateLimit?
    let additionalRateLimits: [AdditionalLimit]?

    enum CodingKeys: String, CodingKey {
        case planType = "plan_type"
        case rateLimit = "rate_limit"
        case additionalRateLimits = "additional_rate_limits"
    }

    struct RateLimit: Decodable {
        let primaryWindow: CodexRateWindow?
        let secondaryWindow: CodexRateWindow?

        enum CodingKeys: String, CodingKey {
            case primaryWindow = "primary_window"
            case secondaryWindow = "secondary_window"
        }
    }

    struct AdditionalLimit: Decodable {
        let limitName: String?
        let rateLimit: RateLimit?

        enum CodingKeys: String, CodingKey {
            case limitName = "limit_name"
            case rateLimit = "rate_limit"
        }
    }
}

private struct CodexRateWindow: Decodable {
    let usedPercent: Double?
    let limitWindowSeconds: Int?
    let resetAfterSeconds: Double?
    let resetAt: Double?

    enum CodingKeys: String, CodingKey {
        case usedPercent = "used_percent"
        case limitWindowSeconds = "limit_window_seconds"
        case resetAfterSeconds = "reset_after_seconds"
        case resetAt = "reset_at"
    }
}

private struct OpenAICostsResponse: Decodable {
    let data: [Bucket]
    let hasMore: Bool
    let nextPage: String?

    enum CodingKeys: String, CodingKey {
        case data
        case hasMore = "has_more"
        case nextPage = "next_page"
    }

    struct Bucket: Decodable {
        let results: [CostResult]
    }

    struct CostResult: Decodable {
        let amount: Amount
    }

    struct Amount: Decodable {
        let value: FlexibleDouble
        let currency: String
    }
}

private struct FlexibleDouble: Decodable {
    let doubleValue: Double

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let d = try? container.decode(Double.self) {
            self.doubleValue = d
            return
        }
        if let s = try? container.decode(String.self), let d = Double(s) {
            self.doubleValue = d
            return
        }
        throw DecodingError.typeMismatch(Double.self, .init(codingPath: decoder.codingPath, debugDescription: "Expected numeric cost"))
    }
}
