import Foundation

struct CodexProvider: QuotaProvider {
    let id: ProviderID = .codex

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

        guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else {
            return fallback(cached: cached, detail: "接口地址无效", now: now)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let accountID = auth.tokens?.accountId, !accountID.isEmpty {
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

            if rows.isEmpty {
                return fallback(cached: cached, detail: "接口未返回额度窗口", now: now)
            }

            return ProviderCardSnapshot(
                providerID: .codex,
                planTier: plan,
                rows: rows,
                extraMetrics: [],
                sourceLabel: "~/.codex/auth.json",
                fetchedAt: now,
                health: .live
            )
        } catch {
            return fallback(cached: cached, detail: BoardHTTP.describeError(error), now: now)
        }
    }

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
