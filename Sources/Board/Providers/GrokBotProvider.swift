import Foundation

struct GrokBotProvider: QuotaProvider {
    let id: ProviderID = .grokBot

    static var persistenceDirectoryPath: String {
        "\(NSHomeDirectory())/Library/Application Support/Grok Bot/sand-client-persistence"
    }

    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot {
        let now = Date()
        let auth: CursorResolvedAuth
        do {
            auth = try await CursorAuthReader.resolve()
        } catch CursorAuthError.expired {
            if let local = Self.readLocalPersistenceSnapshot(cached: cached, now: now) {
                return local
            }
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
            if let local = Self.readLocalPersistenceSnapshot(cached: cached, now: now) {
                return local
            }
            return ProviderCardSnapshot(
                providerID: .grokBot,
                planTier: cached?.planTier,
                rows: [],
                extraMetrics: [],
                sourceLabel: nil,
                fetchedAt: now,
                health: .unauthenticated(title: "未检测到登录", detail: "需本机已登录 Cursor 或 Grok Bot")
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
                await CursorAuthReader.invalidateCache()
                if let local = Self.readLocalPersistenceSnapshot(cached: cached, now: now) {
                    return local
                }
                return ProviderCardSnapshot(
                    providerID: .grokBot,
                    planTier: auth.cachedPlan ?? cached?.planTier,
                    rows: [],
                    extraMetrics: [],
                    sourceLabel: auth.sourceLabel,
                    fetchedAt: now,
                    health: .unauthenticated(title: "登录已过期", detail: "请刷新 Cursor 或 Grok Bot 登录态")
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
            return fallback(
                cached: cached,
                plan: auth.cachedPlan,
                detail: BoardHTTP.describeError(error),
                now: now
            )
        }
    }

    // MARK: - Local Grok Bot Persistence Fallback

    /// 当 Cursor 桌面端未开导致共享凭证过期时，只读 Grok Bot 桌面端自己维护的本地周额度数据，无需额外钥匙串授权。
    static func readLocalPersistenceSnapshot(
        directoryPath: String = persistenceDirectoryPath,
        cached: ProviderCardSnapshot?,
        now: Date = Date()
    ) -> ProviderCardSnapshot? {
        let dirURL = URL(fileURLWithPath: directoryPath, isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var activeAccountEncoded: String?
        var usageCandidates: [(key: String, url: URL, modDate: Date)] = []

        for file in files where file.pathExtension == "blob" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard let decodedKey = decodeBase32UTF8(stem) else { continue }

            if decodedKey == "sand.client.slice.client-meta.account-slot" {
                if let data = try? Data(contentsOf: file),
                   let slot = try? JSONDecoder().decode(GrokBotAccountSlotBlob.self, from: data),
                   let account = slot.value?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !account.isEmpty
                {
                    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.!~*'()"))
                    activeAccountEncoded = account.addingPercentEncoding(withAllowedCharacters: allowed)
                }
            } else if decodedKey.hasPrefix("sand.client.slice.account."),
                      decodedKey.hasSuffix(".weekly-usage.cache")
            {
                let modDate = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                    ?? .distantPast
                usageCandidates.append((decodedKey, file, modDate))
            }
        }

        guard !usageCandidates.isEmpty else { return nil }

        // 优先匹配当前活跃账号，其次按数据读取时间 / 文件修改时间取最新一份
        let targetKey = activeAccountEncoded.map { "sand.client.slice.account.\($0).weekly-usage.cache" }
        let orderedCandidates = usageCandidates.sorted { lhs, rhs in
            if let targetKey {
                let lhsMatches = lhs.key == targetKey
                let rhsMatches = rhs.key == targetKey
                if lhsMatches != rhsMatches { return lhsMatches }
            }
            return lhs.modDate > rhs.modDate
        }

        var bestParsed: (blob: GrokBotWeeklyUsageBlob, readAt: Date, fileModDate: Date)?
        for candidate in orderedCandidates {
            guard let data = try? Data(contentsOf: candidate.url),
                  let blob = try? JSONDecoder().decode(GrokBotWeeklyUsageBlob.self, from: data),
                  blob.value?.kind == "present",
                  blob.value?.reading?.usage?.percentUsed != nil
            else {
                continue
            }
            let readAt = blob.value?.reading?.readAtMs.map { Date(timeIntervalSince1970: $0 / 1000.0) }
                ?? candidate.modDate
            if let targetKey, candidate.key == targetKey {
                bestParsed = (blob, readAt, candidate.modDate)
                break
            }
            if let existing = bestParsed {
                if readAt > existing.readAt {
                    bestParsed = (blob, readAt, candidate.modDate)
                }
            } else {
                bestParsed = (blob, readAt, candidate.modDate)
            }
        }

        guard let parsed = bestParsed,
              let usage = parsed.blob.value?.reading?.usage,
              let usedPercent = usage.percentUsed
        else {
            return nil
        }

        let isTrial = usage.isSandTrial == true
        let hasLimit = usage.hasNonZeroIncludedLimit ?? true
        guard hasLimit || isTrial else { return nil }

        let resetAt = usage.nextResetMs.map { Date(timeIntervalSince1970: $0 / 1000.0) }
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
            tier = CursorAuthReader.readCachedPlanName()
                ?? (cached?.planTier == "Weekly" ? nil : cached?.planTier)
                ?? BoardHTTP.formatPlanName(usage.grokPlanLabel)
        }

        let expiresAt = parsed.blob.value?.expiresAtMs.map { Date(timeIntervalSince1970: $0 / 1000.0) }
        let isFresh: Bool
        if let expiresAt {
            isFresh = expiresAt > now
        } else {
            isFresh = now.timeIntervalSince(parsed.readAt) < 24 * 3600
        }

        return ProviderCardSnapshot(
            providerID: .grokBot,
            planTier: tier,
            rows: [row],
            extraMetrics: [],
            sourceLabel: "Grok Bot 本地",
            fetchedAt: parsed.readAt,
            health: isFresh ? .live : .cached(reason: "Grok Bot 缓存")
        )
    }

    static func decodeBase32UTF8(_ encoded: String) -> String? {
        var buffer: UInt32 = 0
        var bitsLeft = 0
        var bytes: [UInt8] = []
        bytes.reserveCapacity((encoded.count * 5) / 8)

        for scalar in encoded.unicodeScalars {
            let value: UInt32
            switch scalar.value {
            case 65...90: // A-Z
                value = scalar.value - 65
            case 97...122: // a-z
                value = scalar.value - 97
            case 50...55: // 2-7
                value = scalar.value - 50 + 26
            case 61: // '=' padding
                continue
            default:
                return nil
            }
            buffer = (buffer << 5) | value
            bitsLeft += 5
            if bitsLeft >= 8 {
                bitsLeft -= 8
                bytes.append(UInt8((buffer >> bitsLeft) & 0xFF))
            }
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    private func fallback(cached: ProviderCardSnapshot?, plan: String?, detail: String, now: Date) -> ProviderCardSnapshot {
        if let local = Self.readLocalPersistenceSnapshot(cached: cached, now: now) {
            return local
        }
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

private struct GrokBotAccountSlotBlob: Decodable {
    let value: String?
}

private struct GrokBotWeeklyUsageBlob: Decodable {
    let value: ValuePayload?

    struct ValuePayload: Decodable {
        let kind: String?
        let reading: Reading?
        let expiresAtMs: Double?
    }

    struct Reading: Decodable {
        let usage: Usage?
        let readAtMs: Double?
    }

    struct Usage: Decodable {
        let percentUsed: Double?
        let nextResetMs: Double?
        let isSandTrial: Bool?
        let hasNonZeroIncludedLimit: Bool?
        let grokPlanLabel: String?
    }
}
