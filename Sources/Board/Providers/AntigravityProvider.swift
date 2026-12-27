import Darwin
import Foundation

struct AntigravityProvider: QuotaProvider {
    let id: ProviderID = .antigravity

    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot {
        let now = Date()

        // Tier 1: Running Antigravity.app local daemon (millisecond loopback RPC, zero subprocess overhead)
        let desktop = await fetchViaLocalDaemon(now: now)
        if let snapshot = desktop, snapshot.sourceLabel != "Antigravity 模型" {
            return snapshot
        }

        // Tier 2: Official `agy usage --json` CLI (works even when Antigravity.app is closed)
        let binary = Self.findAgyBinary()
        if let cliBinary = binary,
           let snapshot = await fetchViaAgyCLI(binary: cliBinary, now: now)
        {
            return snapshot
        }

        if let desktop { return desktop }
        let reason = binary == nil ? "未运行" : "CLI 查询失败"
        // Tier 3: Cached snapshot (dimmed, non-disruptive)
        if let cached, !cached.rows.isEmpty {
            return ProviderCardSnapshot(
                providerID: .antigravity,
                planTier: cached.planTier,
                rows: cached.rows,
                extraMetrics: cached.extraMetrics,
                sourceLabel: cached.sourceLabel,
                fetchedAt: cached.fetchedAt,
                health: .cached(reason: reason)
            )
        }

        return ProviderCardSnapshot(
            providerID: .antigravity,
            planTier: nil,
            rows: [],
            extraMetrics: [],
            sourceLabel: nil,
            fetchedAt: now,
            health: .unauthenticated(title: reason, detail: binary == nil ? "打开桌面端或安装 agy CLI" : "请确认 agy 已登录，稍后重试")
        )
    }

    // MARK: - Tier 2: agy CLI

    static func findAgyBinary() -> String? {
        let home = NSHomeDirectory()
        var candidates = [
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "\(home)/.local/bin/agy",
            "\(home)/.gemini/antigravity/bin/agy",
            "\(home)/Library/Application Support/Antigravity/bin/agy"
        ]
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            for dir in envPath.split(separator: ":") {
                candidates.append("\(dir)/agy")
            }
        }
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    func fetchViaAgyCLI(binary: String, now: Date) async -> ProviderCardSnapshot? {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("board-agy-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Prevent agy from launching an interactive browser login if signed out
        let stubPath = tempDir.appendingPathComponent("open").path
        FileManager.default.createFile(
            atPath: stubPath,
            contents: Data("#!/bin/sh\nexit 1\n".utf8),
            attributes: [.posixPermissions: 0o700]
        )

        guard let output = await Self.runSubprocess(
            binary: binary,
            arguments: ["usage", "--json"],
            workingDir: tempDir,
            stubDir: tempDir.path,
            timeout: 20
        ) else {
            return nil
        }

        return parseQuotaSummaryJSON(output, sourceLabel: "agy CLI", now: now)
    }

    static func runSubprocess(
        binary: String,
        arguments: [String],
        workingDir: URL,
        stubDir: String,
        timeout: TimeInterval
    ) async -> Data? {
        await withCheckedContinuation { continuation in
            let syncQueue = DispatchQueue(label: "com.board.quota.subprocess")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: binary)
            process.arguments = arguments
            process.currentDirectoryURL = workingDir

            var env = ProcessInfo.processInfo.environment
            env["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
            env["PATH"] = "\(stubDir):\(env["PATH"] ?? "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin")"
            env["BROWSER"] = "\(stubDir)/open"
            process.environment = env

            let stdoutPipe = Pipe()
            let readHandle = stdoutPipe.fileHandleForReading
            process.standardOutput = stdoutPipe
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice

            final class RunState: @unchecked Sendable {
                var finished = false
                var terminated = false
                var eofReached = false
                var terminationStatus: Int32 = -1
                var output = Data()
                var timer: DispatchSourceTimer?
            }
            let state = RunState()

            let complete: @Sendable (Data?) -> Void = { result in
                guard !state.finished else { return }
                state.finished = true
                state.timer?.cancel()
                state.timer = nil
                readHandle.readabilityHandler = nil
                try? readHandle.close()
                continuation.resume(returning: result)
            }

            let finishIfReady: @Sendable () -> Void = {
                guard state.terminated && state.eofReached else { return }
                if state.terminationStatus == 0, !state.output.isEmpty {
                    complete(state.output)
                } else {
                    complete(nil)
                }
            }

            readHandle.readabilityHandler = { handle in
                let chunk = handle.availableData
                syncQueue.async {
                    if chunk.isEmpty {
                        handle.readabilityHandler = nil
                        state.eofReached = true
                        finishIfReady()
                    } else if !state.finished {
                        state.output.append(chunk)
                    }
                }
            }

            process.terminationHandler = { proc in
                let exitCode = proc.terminationStatus
                syncQueue.async {
                    state.terminated = true
                    state.terminationStatus = exitCode
                    finishIfReady()
                    // 兜底：若子进程已退出但孙进程仍占着 stdout 写端，短暂等待后直接按已收数据收尾，不阻塞读端
                    if !state.finished {
                        syncQueue.asyncAfter(deadline: .now() + 0.25) {
                            guard !state.finished else { return }
                            if state.terminationStatus == 0, !state.output.isEmpty {
                                complete(state.output)
                            } else {
                                complete(nil)
                            }
                        }
                    }
                }
            }

            let timer = DispatchSource.makeTimerSource(queue: syncQueue)
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler {
                guard !state.finished else { return }
                complete(nil)
                if process.isRunning {
                    let pid = process.processIdentifier
                    process.terminate()
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.0) {
                        if process.isRunning, pid > 0 {
                            kill(pid, SIGKILL)
                        }
                    }
                }
            }
            state.timer = timer

            do {
                try process.run()
                // 子进程启动后关闭父进程侧的写端，确保子进程退出时读端能收到 EOF
                try? stdoutPipe.fileHandleForWriting.close()
                timer.resume()
            } catch {
                timer.resume()
                syncQueue.async {
                    complete(nil)
                }
            }
        }
    }

    // MARK: - Tier 1: Local Antigravity Daemon

    private func fetchViaLocalDaemon(now: Date) async -> ProviderCardSnapshot? {
        let session = LocalLoopbackSession.shared

        // 优先复用上次连通的本地端口，避免每次定时刷新重复扫描 daemon 目录与解析 hub_*.json
        if let cached = await AntigravityEndpointCache.shared.get() {
            let alive = cached.pid.map { kill($0, 0) == 0 || errno != ESRCH } ?? true
            if alive, let snapshot = await queryDaemonEndpoint(
                session: session,
                scheme: cached.scheme,
                port: cached.port,
                csrfToken: cached.csrfToken,
                now: now
            ) {
                return snapshot
            }
            await AntigravityEndpointCache.shared.clear()
        }

        let daemonDir = URL(fileURLWithPath: "\(NSHomeDirectory())/.gemini/antigravity/daemon", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: daemonDir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        let hubFiles = files
            .filter { $0.pathExtension == "json" && $0.lastPathComponent.hasPrefix("hub_") }
            .sorted { lhs, rhs in
                let d1 = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let d2 = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return d1 > d2
            }

        let hubDecoder = JSONDecoder()
        let deadline = Date().addingTimeInterval(6)
        for file in hubFiles {
            guard Date() < deadline else { break }
            guard let data = try? Data(contentsOf: file),
                  let hub = try? hubDecoder.decode(AntigravityHubFile.self, from: data)
            else {
                continue
            }
            let pid = hub.pid.flatMap { $0 > 0 ? pid_t(exactly: $0) : nil }
            if let pid, kill(pid, 0) != 0, errno == ESRCH {
                continue
            }

            let endpoints: [(String, Int)] = [
                hub.httpPort.map { ("http", $0) },
                hub.httpsPort.map { ("https", $0) }
            ].compactMap { $0 }

            for (scheme, port) in endpoints where (1...65535).contains(port) {
                guard Date() < deadline else { break }
                if let snapshot = await queryDaemonEndpoint(
                    session: session,
                    scheme: scheme,
                    port: port,
                    csrfToken: hub.csrfToken,
                    now: now
                ) {
                    await AntigravityEndpointCache.shared.set(
                        AntigravityCachedEndpoint(pid: pid, scheme: scheme, port: port, csrfToken: hub.csrfToken)
                    )
                    return snapshot
                }
            }
        }
        return nil
    }

    private func queryDaemonEndpoint(
        session: URLSession,
        scheme: String,
        port: Int,
        csrfToken: String?,
        now: Date
    ) async -> ProviderCardSnapshot? {
        async let statusTask = postDaemonRPC(
            session: session,
            scheme: scheme,
            port: port,
            path: "/exa.language_server_pb.LanguageServerService/GetUserStatus",
            csrfToken: csrfToken
        )
        async let summaryTask = postDaemonRPC(
            session: session,
            scheme: scheme,
            port: port,
            path: "/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary",
            csrfToken: csrfToken
        )
        let (statusData, summaryData) = await (statusTask, summaryTask)

        let planTier = statusData.flatMap(parsePlanTierFromUserStatus)

        if let summaryData,
           let parsed = parseQuotaSummaryJSON(
               summaryData,
               fallbackPlanTier: planTier,
               sourceLabel: "Antigravity 桌面端",
               now: now
           )
        {
            return parsed
        }

        if let statusData,
           let parsed = parseUserStatusJSON(statusData, sourceLabel: "Antigravity 模型", now: now)
        {
            return parsed
        }

        return nil
    }

    private static let rpcMetadataBody: Data = Data(
        #"{"metadata":{"ideName":"antigravity","extensionName":"antigravity","locale":"en"}}"#.utf8
    )

    private func postDaemonRPC(
        session: URLSession,
        scheme: String,
        port: Int,
        path: String,
        csrfToken: String?
    ) async -> Data? {
        guard let url = URL(string: "\(scheme)://127.0.0.1:\(port)\(path)") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 4
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        if let csrfToken, !csrfToken.isEmpty {
            req.setValue(csrfToken, forHTTPHeaderField: "X-Codeium-Csrf-Token")
        }
        req.httpBody = Self.rpcMetadataBody

        do {
            let (respData, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return respData
        } catch {
            return nil
        }
    }

    // MARK: - Parsers

    private func parsePlanTierFromUserStatus(_ data: Data) -> String? {
        guard let decoded = try? JSONDecoder().decode(AGUserStatusResponse.self, from: data) else {
            return nil
        }
        let planRaw = decoded.userStatus?.userTier?.name
            ?? decoded.userStatus?.planStatus?.planInfo?.planDisplayName
            ?? decoded.userStatus?.planStatus?.planInfo?.displayName
            ?? decoded.userStatus?.planStatus?.planInfo?.planName
        return BoardHTTP.formatPlanName(planRaw)
    }

    func parseQuotaSummaryJSON(
        _ data: Data,
        fallbackPlanTier: String? = nil,
        sourceLabel: String,
        now: Date
    ) -> ProviderCardSnapshot? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let report = try? decoder.decode(AgyCLIReport.self, from: data) else {
            return nil
        }
        let payload = [report.command?.data?.groups, report.response?.payload?.groups, report.summary?.groups, report.groups]
        guard let groups = payload.compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return nil }

        // 保留全部额度池分组（如 Gemini、Claude / GPT），并固定按 Gemini -> Claude / GPT -> 其他排序
        let orderedGroups = groups.enumerated().sorted { lhs, rhs in
            let lRank = groupSortRank(lhs.element.displayName ?? lhs.element.name ?? "")
            let rRank = groupSortRank(rhs.element.displayName ?? rhs.element.name ?? "")
            if lRank != rRank { return lRank < rRank }
            return lhs.offset < rhs.offset
        }.map(\.element)

        var rows: [QuotaRow] = []
        for group in orderedGroups {
            let groupName = shortGroupName(group.displayName ?? group.name ?? "")
            let groupTag = groupName.isEmpty ? nil : groupName

            var groupRowsWithOrder: [(Int, QuotaRow)] = []
            for bucket in group.buckets ?? [] {
                if bucket.disabled == true { continue }
                let resolvedFraction: Double? = bucket.remainingFraction ?? bucket.remaining?.remainingFraction
                guard let fraction = resolvedFraction else { continue }
                let rawBucket = bucket.window ?? bucket.displayName ?? bucket.name ?? bucket.bucketId ?? bucket.id ?? ""
                let bucketLabel = shortBucketName(rawBucket)
                let label: String
                if !groupName.isEmpty && !bucketLabel.lowercased().contains(groupName.lowercased()) {
                    label = "\(groupName) · \(bucketLabel)"
                } else {
                    label = bucketLabel.isEmpty ? groupName : bucketLabel
                }
                let sortOrder: Int
                if bucketLabel == "5h" {
                    sortOrder = 0
                } else if bucketLabel == "7d" {
                    sortOrder = 1
                } else {
                    sortOrder = 2
                }
                let id = "agy-\(groupName)-\(bucket.bucketId ?? bucket.id ?? label)"
                guard !rows.contains(where: { $0.id == id }), !groupRowsWithOrder.contains(where: { $0.1.id == id }) else { continue }
                groupRowsWithOrder.append((sortOrder, QuotaRow(
                    id: id,
                    label: label,
                    remainingPercent: fraction * 100.0,
                    resetAt: ISO8601Parser.parse(bucket.resetTime),
                    group: groupTag
                )))
            }
            rows.append(contentsOf: groupRowsWithOrder.sorted { $0.0 < $1.0 }.map(\.1))
        }

        guard !rows.isEmpty else { return nil }
        let resolvedPlan = BoardHTTP.formatPlanName(report.planName ?? report.accountPlan) ?? fallbackPlanTier
        return ProviderCardSnapshot(
            providerID: .antigravity,
            planTier: resolvedPlan,
            rows: rows,
            extraMetrics: [],
            sourceLabel: sourceLabel,
            fetchedAt: now,
            health: .live
        )
    }

    private func parseUserStatusJSON(_ data: Data, sourceLabel: String, now: Date) -> ProviderCardSnapshot? {
        guard let decoded = try? JSONDecoder().decode(AGUserStatusResponse.self, from: data) else {
            return nil
        }
        let configs = decoded.userStatus?.cascadeModelConfigData?.clientModelConfigs
            ?? decoded.clientModelConfigs
            ?? []
        guard !configs.isEmpty else { return nil }

        struct PoolBest {
            let label: String
            let fraction: Double
            let resetAt: Date?
        }

        var pools: [String: PoolBest] = [:]
        for config in configs {
            guard let fraction = config.quotaInfo?.remainingFraction else { continue }
            let rawText = "\(config.modelOrAlias?.model ?? "") \(config.label ?? "")".lowercased()
            let poolKey: String
            let poolLabel: String
            if rawText.contains("gemini") && rawText.contains("flash") {
                poolKey = "gemini-flash"
                poolLabel = "Gemini Flash"
            } else if rawText.contains("gemini") {
                poolKey = "gemini"
                poolLabel = "Gemini"
            } else if rawText.contains("claude") {
                poolKey = "claude"
                poolLabel = "Claude"
            } else if rawText.contains("gpt") || rawText.contains("openai") {
                poolKey = "gpt"
                poolLabel = "GPT"
            } else {
                continue
            }

            let reset = ISO8601Parser.parse(config.quotaInfo?.resetTime)
            if let existing = pools[poolKey] {
                if fraction < existing.fraction {
                    pools[poolKey] = PoolBest(label: poolLabel, fraction: fraction, resetAt: reset)
                }
            } else {
                pools[poolKey] = PoolBest(label: poolLabel, fraction: fraction, resetAt: reset)
            }
        }

        let orderedKeys = ["gemini", "gemini-flash", "claude", "gpt"]
        let rows = orderedKeys.compactMap { key -> QuotaRow? in
            guard let best = pools[key] else { return nil }
            let groupTag = key.hasPrefix("gemini") ? "Gemini" : "Claude / GPT"
            return QuotaRow(
                id: "agy-\(key)",
                label: best.label,
                remainingPercent: best.fraction * 100.0,
                resetAt: best.resetAt,
                group: groupTag
            )
        }

        guard !rows.isEmpty else { return nil }
        let planRaw = decoded.userStatus?.userTier?.name
            ?? decoded.userStatus?.planStatus?.planInfo?.planDisplayName
            ?? decoded.userStatus?.planStatus?.planInfo?.displayName
            ?? decoded.userStatus?.planStatus?.planInfo?.planName
        return ProviderCardSnapshot(
            providerID: .antigravity,
            planTier: BoardHTTP.formatPlanName(planRaw),
            rows: rows,
            extraMetrics: [],
            sourceLabel: sourceLabel,
            fetchedAt: now,
            health: .live
        )
    }

    private func groupSortRank(_ raw: String) -> Int {
        let lower = raw.lowercased()
        if lower.contains("gemini") { return 0 }
        if lower.contains("claude") || lower.contains("gpt") || lower.contains("3p") || lower.contains("third") {
            return 1
        }
        return 2
    }

    private func shortGroupName(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("gemini") { return "Gemini" }
        if lower.contains("claude") || lower.contains("gpt") || lower.contains("3p") || lower.contains("third") {
            return "Claude / GPT"
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func shortBucketName(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("5h") || lower.contains("5-hour") || lower.contains("five") || lower.contains("session") {
            return "5h"
        }
        if lower.contains("7d") || lower.contains("week") {
            return "7d"
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct AntigravityCachedEndpoint: Sendable {
    let pid: pid_t?
    let scheme: String
    let port: Int
    let csrfToken: String?
}

private actor AntigravityEndpointCache {
    static let shared = AntigravityEndpointCache()
    private var endpoint: AntigravityCachedEndpoint?

    func get() -> AntigravityCachedEndpoint? { endpoint }
    func set(_ value: AntigravityCachedEndpoint) { endpoint = value }
    func clear() { endpoint = nil }
}

private final class LocalLoopbackSession: NSObject, URLSessionDelegate, Sendable {
    static let shared: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 4
        config.timeoutIntervalForResource = 5
        return URLSession(configuration: config, delegate: LocalLoopbackSession(), delegateQueue: nil)
    }()

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let host = challenge.protectionSpace.host
        if (host == "127.0.0.1" || host == "localhost"),
           let trust = challenge.protectionSpace.serverTrust
        {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

private struct AntigravityHubFile: Decodable {
    let pid: Int?
    let httpPort: Int?
    let httpsPort: Int?
    let csrfToken: String?
}

private struct AgyCLIReport: Decodable {
    let status: String?
    let planName: String?
    let accountPlan: String?
    let command: Command?
    // agy 的 response 可能只是说明文字，真正的额度在 command.data。
    let response: AgyResponse?
    let summary: AgyQuotaPayload?
    let groups: [AgyQuotaGroup]?

    struct Command: Decodable {
        let name: String?
        let data: AgyQuotaPayload?
    }
}

private struct AgyResponse: Decodable {
    let payload: AgyQuotaPayload?

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if (try? value.decode(String.self)) != nil {
            payload = nil
        } else {
            payload = try value.decode(AgyQuotaPayload.self)
        }
    }
}

private struct AgyQuotaPayload: Decodable {
    let groups: [AgyQuotaGroup]?
}

private struct AgyQuotaGroup: Decodable {
    let displayName: String?
    let name: String?
    let buckets: [AgyQuotaBucket]?
}

private struct AgyQuotaBucket: Decodable {
    let bucketId: String?
    let id: String?
    let displayName: String?
    let name: String?
    let disabled: Bool?
    let remainingFraction: Double?
    let remaining: AgyRemaining?
    let resetTime: String?
    let window: String?

    struct AgyRemaining: Decodable {
        let remainingFraction: Double?
    }
}

private struct AGUserStatusResponse: Decodable {
    let userStatus: AGUserStatus?
    let clientModelConfigs: [AGModelConfig]?
}

private struct AGUserStatus: Decodable {
    let userTier: AGUserTier?
    let planStatus: AGPlanStatus?
    let cascadeModelConfigData: AGModelConfigData?
}

private struct AGUserTier: Decodable {
    let name: String?
}

private struct AGPlanStatus: Decodable {
    let planInfo: AGPlanInfo?
}

private struct AGPlanInfo: Decodable {
    let planName: String?
    let planDisplayName: String?
    let displayName: String?
}

private struct AGModelConfigData: Decodable {
    let clientModelConfigs: [AGModelConfig]?
}

private struct AGModelConfig: Decodable {
    let label: String?
    let modelOrAlias: AGModelAlias?
    let quotaInfo: AGQuotaInfo?
}

private struct AGModelAlias: Decodable {
    let model: String?
}

private struct AGQuotaInfo: Decodable {
    let remainingFraction: Double?
    let resetTime: String?
}
