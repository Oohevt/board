import Foundation

struct CodexProvider: QuotaProvider {
    let id: ProviderID = .codex

    static let apiCreditRowID = "codex-api-credit"

    private var authURL: URL {
        URL(fileURLWithPath: "\(NSHomeDirectory())/.codex/auth.json")
    }

    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot {
        let now = Date()
        guard let authData = try? Data(contentsOf: authURL),
              let auth = try? JSONDecoder().decode(CodexAuthFile.self, from: authData),
              let token = auth.tokens?.accessToken,
              !token.isEmpty
        else {
            return ProviderCardSnapshot(
                providerID: .codex,
                planTier: cached?.planTier,
                rows: [],
                extraMetrics: [],
                sourceLabel: nil,
                fetchedAt: now,
                health: .unauthenticated(title: "未检测到登录", detail: "请在终端运行 codex 登录")
            )
        }

        let accountID = auth.tokens?.accountId
        let adminKey = KeychainStore.read(.openaiAdminKey)
        let budgetUSD = SettingsStore.storedOpenAIMonthlyBudgetUSD
        let cachedAPIRow = cached?.rows.first { $0.id == Self.apiCreditRowID }

        async let apiCreditTask: APICreditResult? = {
            guard let adminKey, !adminKey.isEmpty else { return nil }
            return await Self.fetchOpenAIAPICredit(
                adminKey: adminKey,
                budgetUSD: budgetUSD,
                chatgptToken: token,
                accountID: accountID,
                cachedAPIRow: cachedAPIRow,
                now: now
            )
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
            let (data, response) = try await BoardHTTP.session.data(for: request)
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
            if let primary = usage.rateLimit?.primaryWindow {
                rows.append(makeRow(id: "codex-primary", window: primary, prefix: nil, now: now))
            }
            if let secondary = usage.rateLimit?.secondaryWindow {
                rows.append(makeRow(id: "codex-secondary", window: secondary, prefix: nil, now: now))
            }
            if let additional = usage.additionalRateLimits {
                for (index, item) in additional.enumerated() {
                    let prefix = item.limitName?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let primary = item.rateLimit?.primaryWindow {
                        rows.append(makeRow(id: "codex-extra-\(index)-p", window: primary, prefix: prefix, now: now))
                    }
                    if let secondary = item.rateLimit?.secondaryWindow {
                        rows.append(makeRow(id: "codex-extra-\(index)-s", window: secondary, prefix: prefix, now: now))
                    }
                }
            }

            var extras: [ExtraMetric] = []
            var sourceLabel = "~/.codex/auth.json"
            if let apiResult = await apiCreditTask {
                switch apiResult {
                case .row(let apiRow):
                    rows.append(apiRow)
                    sourceLabel = "auth.json + Admin Key"
                case .error(let message):
                    extras.append(ExtraMetric(id: "codex-api-error", label: "API", valueText: message))
                }
            }

            if rows.isEmpty {
                return fallback(cached: cached, detail: "接口未返回额度窗口", now: now)
            }

            return ProviderCardSnapshot(
                providerID: .codex,
                planTier: plan,
                rows: rows,
                extraMetrics: extras,
                sourceLabel: sourceLabel,
                fetchedAt: now,
                health: .live
            )
        } catch {
            return fallback(cached: cached, detail: BoardHTTP.describeError(error), now: now)
        }
    }

    // MARK: - OpenAI Platform API Monthly Credit (Read-Only Admin Key)

    private enum APICreditResult: Sendable {
        case row(QuotaRow)
        case error(String)
    }

    private static func fetchOpenAIAPICredit(
        adminKey: String,
        budgetUSD: Double,
        chatgptToken: String,
        accountID: String?,
        cachedAPIRow: QuotaRow?,
        now: Date
    ) async -> APICreditResult {
        let renewsAt = await fetchSubscriptionRenewDate(chatgptToken: chatgptToken, accountID: accountID)
        let cycle = billingCycleRange(renewsAt: renewsAt, now: now)

        var totalSpentUSD: Double = 0
        var nextPage: String? = nil
        // OpenAI /v1/organization/costs 仅支持按 UTC 自然日（1d）分桶。
        // 若传入当天中途的 end_time，接口会过滤掉“今天尚未结束”的分桶导致当日费用为 0，
        // 因此省略 end_time 以包含当日实时累计。
        let startEpoch = Int(cycle.start.timeIntervalSince1970)

        for _ in 0..<6 {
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
                let (data, response) = try await BoardHTTP.session.data(for: req)
                guard let http = response as? HTTPURLResponse else {
                    if let cachedAPIRow { return .row(cachedAPIRow) }
                    return .error("响应异常")
                }
                if http.statusCode == 401 || http.statusCode == 403 {
                    return .error("需 sk-admin 只读权限")
                }
                guard (200..<300).contains(http.statusCode) else {
                    if let cachedAPIRow { return .row(cachedAPIRow) }
                    return .error("HTTP \(http.statusCode)")
                }

                let decoded = try JSONDecoder().decode(OpenAICostsResponse.self, from: data)
                for bucket in decoded.data ?? [] {
                    for result in bucket.results ?? [] {
                        if let amount = result.amount?.value?.doubleValue, amount.isFinite {
                            totalSpentUSD += max(0, amount)
                        }
                    }
                }

                if decoded.hasMore == true, let cursor = decoded.nextPage, !cursor.isEmpty {
                    nextPage = cursor
                } else {
                    break
                }
            } catch {
                if let cachedAPIRow { return .row(cachedAPIRow) }
                return .error(BoardHTTP.describeError(error))
            }
        }

        SettingsStore.recordOpenAIRawCost(spentUSD: totalSpentUSD, cycleStart: cycle.start)
        let offsetUSD = SettingsStore.storedOpenAICostOffset(for: cycle.start)
        let adjustedSpentUSD = max(0, totalSpentUSD - offsetUSD)
        let safeBudget = max(1, budgetUSD)
        let remainingUSD = max(0, safeBudget - adjustedSpentUSD)
        let remainingPercent = max(0, min(100, (remainingUSD / safeBudget) * 100.0))
        let detail = "\(formatCompactUSD(remainingUSD)) / \(formatCompactUSD(safeBudget))"

        return .row(QuotaRow(
            id: apiCreditRowID,
            label: "API",
            remainingPercent: remainingPercent,
            resetAt: cycle.resetAt,
            detailText: detail,
            isCompactStrip: true
        ))
    }

    private static func fetchSubscriptionRenewDate(chatgptToken: String, accountID: String?) async -> Date? {
        guard let accountID, !accountID.isEmpty,
              var components = URLComponents(string: "https://chatgpt.com/backend-api/subscriptions")
        else {
            return nil
        }
        components.queryItems = [URLQueryItem(name: "account_id", value: accountID)]
        guard let url = components.url else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(chatgptToken)", forHTTPHeaderField: "Authorization")
        req.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
        req.setValue("codex-cli", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await BoardHTTP.session.data(for: req),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let sub = try? JSONDecoder().decode(ChatGPTSubscriptionResponse.self, from: data)
        else {
            return nil
        }
        return ISO8601Parser.parse(sub.entitlement?.renewsAt ?? sub.activeUntil)
    }

    static func billingCycleRange(renewsAt: Date?, now: Date) -> (start: Date, resetAt: Date?) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt

        if let renewsAt, renewsAt > now,
           let start = utc.date(byAdding: .month, value: -1, to: renewsAt),
           start <= now
        {
            return (start, renewsAt)
        }

        // 回退到当前自然月（UTC）1 日 00:00 至下月 1 日 00:00
        let comps = utc.dateComponents([.year, .month], from: now)
        let monthStart = utc.date(from: comps) ?? now.addingTimeInterval(-30 * 86400)
        let nextMonth = utc.date(byAdding: .month, value: 1, to: monthStart)
        return (monthStart, nextMonth)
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

    private func makeRow(id: String, window: CodexRateWindow, prefix: String?, now: Date) -> QuotaRow {
        let baseLabel = DurationFormatter.windowLabel(seconds: window.limitWindowSeconds ?? 0)
        let label: String
        if let prefix, !prefix.isEmpty {
            label = "\(prefix) · \(baseLabel)"
        } else {
            label = baseLabel
        }

        let used = window.usedPercent ?? 0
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
            return ProviderCardSnapshot(
                providerID: .codex,
                planTier: cached.planTier,
                rows: cached.rows,
                extraMetrics: cached.extraMetrics,
                sourceLabel: cached.sourceLabel,
                fetchedAt: cached.fetchedAt,
                health: .cached(reason: detail)
            )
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

private struct ChatGPTSubscriptionResponse: Decodable {
    let entitlement: Entitlement?
    let activeUntil: String?

    enum CodingKeys: String, CodingKey {
        case entitlement
        case activeUntil = "active_until"
    }

    struct Entitlement: Decodable {
        let renewsAt: String?

        enum CodingKeys: String, CodingKey {
            case renewsAt = "renews_at"
        }
    }
}

private struct OpenAICostsResponse: Decodable {
    let data: [Bucket]?
    let hasMore: Bool?
    let nextPage: String?

    enum CodingKeys: String, CodingKey {
        case data
        case hasMore = "has_more"
        case nextPage = "next_page"
    }

    struct Bucket: Decodable {
        let results: [CostResult]?
    }

    struct CostResult: Decodable {
        let amount: Amount?
    }

    struct Amount: Decodable {
        let value: FlexibleDouble?
        let currency: String?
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
