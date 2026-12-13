import Foundation

struct GrokBotProvider: QuotaProvider {
    let id: ProviderID = .grokBot

    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot {
        let now = Date()
        let auth: CursorResolvedAuth
        do {
            auth = try CursorAuthReader.resolve()
        } catch CursorAuthError.expired {
            return ProviderCardSnapshot(
                providerID: .grokBot,
                planTier: cached?.planTier,
                rows: [],
                extraMetrics: [],
                sourceLabel: "复用 Cursor 凭证",
                fetchedAt: now,
                health: .unauthenticated(title: "凭证已过期", detail: "打开 Cursor 或 Grok Bot 刷新")
            )
        } catch {
            return ProviderCardSnapshot(
                providerID: .grokBot,
                planTier: cached?.planTier,
                rows: [],
                extraMetrics: [],
                sourceLabel: nil,
                fetchedAt: now,
                health: .unauthenticated(title: "未检测到登录", detail: "需本机已登录 Cursor 账号")
            )
        }

        guard let url = URL(string: "https://cursor.com/api/dashboard/get-sand-usage-status") else {
            return fallback(cached: cached, plan: auth.cachedPlan, detail: "接口地址无效", now: now)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://cursor.com", forHTTPHeaderField: "Origin")
        request.setValue(auth.cookieHeader, forHTTPHeaderField: "Cookie")
        request.httpBody = Data("{}".utf8)

        do {
            let (data, response) = try await BoardHTTP.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return fallback(cached: cached, plan: auth.cachedPlan, detail: "网络响应异常", now: now)
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                return ProviderCardSnapshot(
                    providerID: .grokBot,
                    planTier: auth.cachedPlan ?? cached?.planTier,
                    rows: [],
                    extraMetrics: [],
                    sourceLabel: auth.sourceLabel,
                    fetchedAt: now,
                    health: .unauthenticated(title: "登录已过期", detail: "请刷新 Cursor 登录态")
                )
            }
            guard (200..<300).contains(http.statusCode) else {
                return fallback(cached: cached, plan: auth.cachedPlan, detail: "HTTP \(http.statusCode)", now: now)
            }

            let status = try JSONDecoder().decode(SandUsageResponse.self, from: data)
            let hasLimit = status.includedLimitZero.map { !$0 } ?? status.hasNonZeroIncludedLimit ?? true
            let trialExpiry = ISO8601Parser.parse(status.sandTrialExpiresAt)
            let isTrial = !hasLimit && (trialExpiry.map { $0 > now } ?? false)

            guard let usedPercent = status.usagePercent, (hasLimit || isTrial) else {
                return ProviderCardSnapshot(
                    providerID: .grokBot,
                    planTier: auth.cachedPlan ?? cached?.planTier,
                    rows: [],
                    extraMetrics: [],
                    sourceLabel: auth.sourceLabel,
                    fetchedAt: now,
                    health: .warning(title: "暂无周额度", detail: "当前账号未开通 Grok Bot 额度")
                )
            }

            let resetAt = isTrial ? trialExpiry : ISO8601Parser.parse(status.nextResetTimestampUtc)
            let remaining = max(0, min(100, 100.0 - usedPercent))
            let row = QuotaRow(
                id: "grok-bot-weekly",
                label: isTrial ? "Trial" : "7d",
                remainingPercent: remaining,
                resetAt: resetAt
            )

            let tier: String?
            if isTrial {
                tier = "Trial"
            } else {
                tier = BoardHTTP.formatPlanName(status.cursorPlanName)
                    ?? auth.cachedPlan
                    ?? (cached?.planTier == "Weekly" ? nil : cached?.planTier)
            }

            return ProviderCardSnapshot(
                providerID: .grokBot,
                planTier: tier,
                rows: [row],
                extraMetrics: [],
                sourceLabel: "复用 \(auth.sourceLabel)",
                fetchedAt: now,
                health: .live
            )
        } catch {
            return fallback(cached: cached, plan: auth.cachedPlan, detail: "请求失败", now: now)
        }
    }

    private func fallback(cached: ProviderCardSnapshot?, plan: String?, detail: String, now: Date) -> ProviderCardSnapshot {
        if let cached, !cached.rows.isEmpty {
            let resolvedPlan = (cached.planTier == "Weekly" ? nil : cached.planTier) ?? plan
            return ProviderCardSnapshot(
                providerID: .grokBot,
                planTier: resolvedPlan,
                rows: cached.rows,
                extraMetrics: cached.extraMetrics,
                sourceLabel: cached.sourceLabel,
                fetchedAt: cached.fetchedAt,
                health: .cached(reason: detail)
            )
        }
        return ProviderCardSnapshot(
            providerID: .grokBot,
            planTier: plan,
            rows: [],
            extraMetrics: [],
            sourceLabel: nil,
            fetchedAt: now,
            health: .warning(title: "拉取失败", detail: detail)
        )
    }
}

private struct SandUsageResponse: Decodable {
    let currentPeriodStart: String?
    let nextResetTimestampUtc: String?
    let usagePercent: Double?
    let hasAvailableUsage: Bool?
    let hasNonZeroIncludedLimit: Bool?
    let includedLimitZero: Bool?
    let sandTrialExpiresAt: String?
    let isUnified: Bool?
    let cursorPlanName: String?
    let grokPlanLabel: String?
}
