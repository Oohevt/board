import Foundation

struct CursorProvider: QuotaProvider {
    let id: ProviderID = .cursor

    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot {
        let now = Date()
        let auth: CursorResolvedAuth
        do {
            auth = try CursorAuthReader.resolve()
        } catch CursorAuthError.expired {
            return ProviderCardSnapshot(
                providerID: .cursor,
                planTier: cached?.planTier,
                rows: [],
                extraMetrics: [],
                sourceLabel: "state.vscdb",
                fetchedAt: now,
                health: .unauthenticated(title: "凭证已过期", detail: "打开 Cursor 后自动恢复")
            )
        } catch {
            return ProviderCardSnapshot(
                providerID: .cursor,
                planTier: cached?.planTier,
                rows: [],
                extraMetrics: [],
                sourceLabel: nil,
                fetchedAt: now,
                health: .unauthenticated(title: "未检测到登录", detail: error.localizedDescription)
            )
        }

        guard let url = URL(string: "https://cursor.com/api/usage-summary") else {
            return fallbackWarning(cached: cached, plan: auth.cachedPlan, detail: "接口地址无效", now: now)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(auth.cookieHeader, forHTTPHeaderField: "Cookie")

        do {
            let (data, response) = try await BoardHTTP.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return fallbackWarning(cached: cached, plan: auth.cachedPlan, detail: "网络响应异常", now: now)
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                return ProviderCardSnapshot(
                    providerID: .cursor,
                    planTier: auth.cachedPlan ?? cached?.planTier,
                    rows: [],
                    extraMetrics: [],
                    sourceLabel: auth.sourceLabel,
                    fetchedAt: now,
                    health: .unauthenticated(title: "登录已过期", detail: "打开 Cursor 刷新登录态")
                )
            }
            guard (200..<300).contains(http.statusCode) else {
                return fallbackWarning(cached: cached, plan: auth.cachedPlan, detail: "HTTP \(http.statusCode)", now: now)
            }

            let summary = try JSONDecoder().decode(CursorUsageSummaryResponse.self, from: data)
            let resetAt = ISO8601Parser.parse(summary.billingCycleEnd)
            let plan = BoardHTTP.formatPlanName(summary.membershipType) ?? auth.cachedPlan

            var rows: [QuotaRow] = []
            if let planUsage = summary.individualUsage?.plan {
                if let autoUsed = planUsage.autoPercentUsed {
                    rows.append(QuotaRow(
                        id: "cursor-auto",
                        label: "Cursor Models",
                        remainingPercent: 100.0 - clampPercent(autoUsed),
                        resetAt: resetAt
                    ))
                }
                if let apiUsed = planUsage.apiPercentUsed {
                    rows.append(QuotaRow(
                        id: "cursor-api",
                        label: "Other Models",
                        remainingPercent: 100.0 - clampPercent(apiUsed),
                        resetAt: resetAt
                    ))
                }
                if rows.isEmpty {
                    if let totalUsed = planUsage.totalPercentUsed {
                        rows.append(QuotaRow(
                            id: "cursor-plan",
                            label: "Plan",
                            remainingPercent: 100.0 - clampPercent(totalUsed),
                            resetAt: resetAt
                        ))
                    } else if let used = planUsage.used, let limit = planUsage.limit, limit > 0 {
                        let usedPct = (used / limit) * 100.0
                        rows.append(QuotaRow(
                            id: "cursor-plan",
                            label: "Plan",
                            remainingPercent: 100.0 - clampPercent(usedPct),
                            resetAt: resetAt
                        ))
                    }
                }
            } else if let overall = summary.individualUsage?.overall,
                      let used = overall.used, let limit = overall.limit, limit > 0
            {
                let usedPct = (used / limit) * 100.0
                rows.append(QuotaRow(
                    id: "cursor-overall",
                    label: "Plan",
                    remainingPercent: 100.0 - clampPercent(usedPct),
                    resetAt: resetAt
                ))
            }

            var extras: [ExtraMetric] = []
            if let onDemand = summary.individualUsage?.onDemand {
                let usedCents = onDemand.used ?? 0
                let limitCents = onDemand.limit
                if usedCents > 0 || (limitCents ?? 0) > 0 {
                    let usedStr = BoardHTTP.formatUSD(cents: usedCents)
                    let valueText: String
                    if let limitCents, limitCents > 0 {
                        valueText = "\(usedStr) / \(BoardHTTP.formatUSD(cents: limitCents))"
                    } else {
                        valueText = usedStr
                    }
                    extras.append(ExtraMetric(id: "cursor-ondemand", label: "On-Demand", valueText: valueText))
                }
            }

            if rows.isEmpty && extras.isEmpty {
                return fallbackWarning(cached: cached, plan: plan, detail: "接口未返回额度字段", now: now)
            }

            return ProviderCardSnapshot(
                providerID: .cursor,
                planTier: plan,
                rows: rows,
                extraMetrics: extras,
                sourceLabel: auth.sourceLabel,
                fetchedAt: now,
                health: .live
            )
        } catch let err as DecodingError {
            return fallbackWarning(cached: cached, plan: auth.cachedPlan, detail: "数据解析异常 (\(Self.shortDecodeError(err)))", now: now)
        } catch let err as URLError {
            return fallbackWarning(cached: cached, plan: auth.cachedPlan, detail: "网络错误 (\(err.code.rawValue))", now: now)
        } catch {
            return fallbackWarning(cached: cached, plan: auth.cachedPlan, detail: "请求失败", now: now)
        }
    }

    private static func shortDecodeError(_ err: DecodingError) -> String {
        switch err {
        case .keyNotFound(let key, _): return "missing \(key.stringValue)"
        case .typeMismatch(_, let ctx): return "type @ \(ctx.codingPath.map(\.stringValue).joined(separator: "."))"
        case .valueNotFound(_, let ctx): return "null @ \(ctx.codingPath.map(\.stringValue).joined(separator: "."))"
        case .dataCorrupted: return "invalid JSON"
        @unknown default: return "decode"
        }
    }

    private func clampPercent(_ raw: Double) -> Double {
        guard raw.isFinite else { return 0 }
        return max(0, min(100, raw))
    }

    private func fallbackWarning(
        cached: ProviderCardSnapshot?,
        plan: String?,
        detail: String,
        now: Date
    ) -> ProviderCardSnapshot {
        if let cached, !cached.rows.isEmpty {
            return ProviderCardSnapshot(
                providerID: .cursor,
                planTier: cached.planTier ?? plan,
                rows: cached.rows,
                extraMetrics: cached.extraMetrics,
                sourceLabel: cached.sourceLabel,
                fetchedAt: cached.fetchedAt,
                health: .cached(reason: detail)
            )
        }
        return ProviderCardSnapshot(
            providerID: .cursor,
            planTier: plan,
            rows: [],
            extraMetrics: [],
            sourceLabel: nil,
            fetchedAt: now,
            health: .warning(title: "拉取失败", detail: detail)
        )
    }
}

private struct CursorUsageSummaryResponse: Decodable {
    let billingCycleStart: String?
    let billingCycleEnd: String?
    let membershipType: String?
    let individualUsage: IndividualUsage?

    struct IndividualUsage: Decodable {
        let plan: PlanUsage?
        let overall: LimitUsage?
        let onDemand: LimitUsage?
    }

    struct PlanUsage: Decodable {
        let used: Double?
        let limit: Double?
        let totalPercentUsed: Double?
        let autoPercentUsed: Double?
        let apiPercentUsed: Double?
    }

    struct LimitUsage: Decodable {
        let used: Double?
        let limit: Double?
    }
}
