import CommonCrypto
import Foundation
import SQLite3

struct CursorResolvedAuth: Sendable {
    let cookieHeader: String
    var scope: String { accountScope(cookieHeader.components(separatedBy: "%3A%3A").first ?? cookieHeader) }
    var signInHint: String {
        sourceLabel == "钥匙串 Cookie" ? "请更新备用 Cookie 或在凭证设置中恢复自动读取" : "打开 Cursor 或 Grok Bot 刷新登录态"
    }
    let sourceLabel: String
    let cachedPlan: String?
    let expiresAt: Date?
}

enum CursorAuthError: LocalizedError, Sendable {
    case notFound
    case expired
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .notFound: "未检测到 Cursor 或 Grok Bot 登录凭证"
        case .expired: "Cursor 登录凭证已过期"
        case .unreadable(let msg): msg
        }
    }
}

enum CursorAuthReader {
    private static let cache = CursorAuthCache()
    private static let cursorKeychainService = "Cursor Safe Storage"
    private static let grokBotKeychainService = "Grok Bot Safe Storage"

    static var defaultDBPath: String {
        "\(NSHomeDirectory())/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
    }

    static var defaultGrokBotSecretsPath: String {
        "\(NSHomeDirectory())/Library/Application Support/Grok Bot/sand-secrets.json"
    }

    static func resolve() async throws -> CursorResolvedAuth {
        try await cache.resolve()
    }

    static func invalidateCache(clearMasterPassword: Bool = false) async {
        await cache.invalidate(clearMasterPassword: clearMasterPassword)
    }

    static func readCachedPlanName() -> String? {
        let dbPath = defaultDBPath
        guard FileManager.default.fileExists(atPath: dbPath) else { return nil }
        guard let rawPlan = try? readItem(dbPath: dbPath, key: "cursorAuth/stripeMembershipType") else {
            return nil
        }
        return BoardHTTP.formatPlanName(rawPlan)
    }

    fileprivate static func resolveUncached(
        cachedMasterPasswords: [String: String]
    ) throws -> (
        auth: CursorResolvedAuth,
        masterPasswords: [String: String],
        cursorDBModifiedAt: Date?,
        grokSecretsModifiedAt: Date?
    ) {
        var masterPasswords = cachedMasterPasswords

        // 1. 手动钥匙串 Cookie 最高优先级
        if let manual = KeychainStore.read(.cursorManualCookie), !manual.isEmpty {
            let cookie = normalizedManualCookie(manual)
            let auth = CursorResolvedAuth(
                cookieHeader: cookie,
                sourceLabel: "钥匙串 Cookie",
                cachedPlan: nil,
                expiresAt: nil
            )
            return (auth, masterPasswords, nil, nil)
        }

        let cursorMod = fileModificationDate(atPath: defaultDBPath)
        let grokMod = fileModificationDate(atPath: defaultGrokBotSecretsPath)

        // 2. 优先读取 Cursor 桌面端 state.vscdb
        var primaryError: Error?
        do {
            let auth = try resolveFromCursorDB(masterPasswords: &masterPasswords)
            return (auth, masterPasswords, cursorMod, grokMod)
        } catch {
            primaryError = error
        }

        // 3. Cursor 凭证过期或不存在时，自动回退读取 Grok Bot 本地共享会话令牌
        do {
            let auth = try resolveFromGrokBotSecrets(masterPasswords: &masterPasswords)
            return (auth, masterPasswords, cursorMod, grokMod)
        } catch let grokError {
            if let primaryError, case CursorAuthError.expired = primaryError {
                throw primaryError
            }
            if case CursorAuthError.expired = grokError {
                throw grokError
            }
            if let primaryError, case CursorAuthError.unreadable = primaryError {
                throw primaryError
            }
            throw grokError
        }
    }

    private static func resolveFromCursorDB(
        masterPasswords: inout [String: String]
    ) throws -> CursorResolvedAuth {
        let dbPath = defaultDBPath
        guard FileManager.default.fileExists(atPath: dbPath) else {
            throw CursorAuthError.notFound
        }

        let rawToken = try readItem(dbPath: dbPath, key: "cursorAuth/accessToken")
        let cachedPlan = try? readItem(dbPath: dbPath, key: "cursorAuth/stripeMembershipType")

        guard let rawToken, !rawToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CursorAuthError.notFound
        }

        let accessToken = try decryptCursorDBValue(rawToken, masterPasswords: &masterPasswords)
        return try buildResolvedAuth(
            accessToken: accessToken,
            sourceLabel: "state.vscdb",
            cachedPlan: BoardHTTP.formatPlanName(cachedPlan)
        )
    }

    private static func resolveFromGrokBotSecrets(
        masterPasswords: inout [String: String]
    ) throws -> CursorResolvedAuth {
        let secretsPath = defaultGrokBotSecretsPath
        guard FileManager.default.fileExists(atPath: secretsPath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: secretsPath)),
              let root = try? JSONDecoder().decode(GrokBotSecretsFile.self, from: data),
              let accountsRaw = root.cursorAccounts,
              let accountsData = accountsRaw.data(using: .utf8),
              let accountsFile = try? JSONDecoder().decode(GrokBotCursorAccounts.self, from: accountsData)
        else {
            throw CursorAuthError.notFound
        }

        let candidateTokenBase64: String?
        if let activeID = accountsFile.active,
           let activeToken = accountsFile.accounts?[activeID]?.cursorAccessToken,
           !activeToken.isEmpty
        {
            candidateTokenBase64 = activeToken
        } else {
            candidateTokenBase64 = accountsFile.accounts?.values.first?.cursorAccessToken
        }

        guard let tokenB64 = candidateTokenBase64, !tokenB64.isEmpty else {
            throw CursorAuthError.notFound
        }

        let accessToken = try decryptV10Base64(
            tokenB64,
            service: grokBotKeychainService,
            accounts: ["Grok Bot Key", "Grok Bot"],
            masterPasswords: &masterPasswords,
            missingKeychainMessage: "需要钥匙串授权以读取 Grok Bot 凭证"
        )

        return try buildResolvedAuth(
            accessToken: accessToken,
            sourceLabel: "Grok Bot 凭证",
            cachedPlan: readCachedPlanName()
        )
    }

    private static func buildResolvedAuth(
        accessToken: String,
        sourceLabel: String,
        cachedPlan: String?
    ) throws -> CursorResolvedAuth {
        let payload = try decodeJWTPayload(accessToken)

        var expiresAt: Date?
        if let exp = payload["exp"] as? NSNumber {
            let expDate = Date(timeIntervalSince1970: exp.doubleValue)
            expiresAt = expDate
            if expDate.timeIntervalSinceNow <= 30 {
                throw CursorAuthError.expired
            }
        }

        guard let sub = payload["sub"] as? String,
              let userID = sub.split(separator: "|", omittingEmptySubsequences: true).last.map(String.init),
              !userID.isEmpty
        else {
            throw CursorAuthError.unreadable("Cursor 凭证缺少用户 ID")
        }

        let cookie = "WorkosCursorSessionToken=\(userID)%3A%3A\(accessToken)"
        return CursorResolvedAuth(
            cookieHeader: cookie,
            sourceLabel: sourceLabel,
            cachedPlan: cachedPlan,
            expiresAt: expiresAt
        )
    }

    fileprivate static func fileModificationDate(atPath path: String) -> Date? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        return attrs?[.modificationDate] as? Date
    }

    private static func normalizedManualCookie(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("WorkosCursorSessionToken=") {
            return trimmed
        }
        return "WorkosCursorSessionToken=\(trimmed)"
    }

    private static func decryptCursorDBValue(
        _ value: String,
        masterPasswords: inout [String: String]
    ) throws -> String {
        let prefix = "cursor-safe-storage:v1:"
        guard value.hasPrefix(prefix) else {
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let b64 = String(value.dropFirst(prefix.count))
        return try decryptV10Base64(
            b64,
            service: cursorKeychainService,
            accounts: ["Cursor Key", "Cursor"],
            masterPasswords: &masterPasswords,
            missingKeychainMessage: "需要钥匙串授权以读取 Cursor 凭证"
        )
    }

    private static func decryptV10Base64(
        _ b64: String,
        service: String,
        accounts: [String],
        masterPasswords: inout [String: String],
        missingKeychainMessage: String
    ) throws -> String {
        guard let encrypted = Data(base64Encoded: b64),
              encrypted.starts(with: Data("v10".utf8)),
              encrypted.count > 3
        else {
            throw CursorAuthError.unreadable("无法解码加密凭证")
        }

        // 优先复用进程内缓存的对应主密钥，避免每次刷新都重复访问钥匙串
        if let cachedPassword = masterPasswords[service],
           let plaintext = decryptChromiumV10(encrypted: encrypted, password: cachedPassword),
           let decoded = String(data: plaintext, encoding: .utf8),
           !decoded.isEmpty
        {
            return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        for account in accounts {
            guard let password = KeychainStore.readExternalPassword(
                service: service,
                account: account
            ) else { continue }

            if let plaintext = decryptChromiumV10(encrypted: encrypted, password: password),
               let decoded = String(data: plaintext, encoding: .utf8),
               !decoded.isEmpty
            {
                masterPasswords[service] = password
                return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        throw CursorAuthError.unreadable(missingKeychainMessage)
    }

    private static func decryptChromiumV10(encrypted: Data, password: String) -> Data? {
        let ciphertext = encrypted.dropFirst(3)
        guard !ciphertext.isEmpty, ciphertext.count.isMultiple(of: kCCBlockSizeAES128) else {
            return nil
        }

        var key = [UInt8](repeating: 0, count: kCCKeySizeAES128)
        let salt = Array("saltysalt".utf8)
        let passwordBytes = Array(password.utf8)
        let pbkdfStatus = passwordBytes.withUnsafeBytes { passPtr in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passPtr.bindMemory(to: Int8.self).baseAddress,
                passwordBytes.count,
                salt,
                salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                1003,
                &key,
                key.count
            )
        }
        guard pbkdfStatus == kCCSuccess else { return nil }

        let iv = [UInt8](repeating: 0x20, count: kCCBlockSizeAES128)
        var out = [UInt8](repeating: 0, count: ciphertext.count + kCCBlockSizeAES128)
        var outLen = 0
        let cryptStatus = ciphertext.withUnsafeBytes { cipherPtr in
            CCCrypt(
                CCOperation(kCCDecrypt),
                CCAlgorithm(kCCAlgorithmAES),
                CCOptions(kCCOptionPKCS7Padding),
                key,
                key.count,
                iv,
                cipherPtr.baseAddress,
                ciphertext.count,
                &out,
                out.count,
                &outLen
            )
        }
        guard cryptStatus == kCCSuccess else { return nil }
        return Data(out.prefix(outLen))
    }

    private static func decodeJWTPayload(_ jwt: String) throws -> [String: Any] {
        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else {
            throw CursorAuthError.unreadable("Cursor 令牌格式异常")
        }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = b64.count % 4
        if remainder != 0 {
            b64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: b64),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw CursorAuthError.unreadable("Cursor JWT 无法解析")
        }
        return json
    }

    private static func readItem(dbPath: String, key: String) throws -> String? {
        do {
            return try querySQLite(dbPath: dbPath, key: key, immutable: false)
        } catch {
            let walMissing = !FileManager.default.fileExists(atPath: dbPath + "-wal")
                && !FileManager.default.fileExists(atPath: dbPath + "-shm")
            if walMissing {
                return try querySQLite(dbPath: dbPath, key: key, immutable: true)
            }
            throw error
        }
    }

    private static func querySQLite(dbPath: String, key: String, immutable: Bool) throws -> String? {
        var db: OpaquePointer?
        let target: String
        let flags: Int32
        if immutable {
            target = URL(fileURLWithPath: dbPath).absoluteString + "?immutable=1"
            flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI
        } else {
            target = dbPath
            flags = SQLITE_OPEN_READONLY
        }

        let openCode = sqlite3_open_v2(target, &db, flags, nil)
        guard openCode == SQLITE_OK else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "无法打开 state.vscdb"
            sqlite3_close(db)
            throw CursorAuthError.unreadable(msg)
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 250)

        var stmt: OpaquePointer?
        let sql = "SELECT value FROM ItemTable WHERE key = ? LIMIT 1;"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw CursorAuthError.unreadable("查询 state.vscdb 失败")
        }
        defer { sqlite3_finalize(stmt) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, key, -1, transient)

        let step = sqlite3_step(stmt)
        guard step == SQLITE_ROW else {
            return nil
        }

        switch sqlite3_column_type(stmt, 0) {
        case SQLITE_TEXT:
            guard let ptr = sqlite3_column_text(stmt, 0) else { return nil }
            return String(cString: ptr)
        case SQLITE_BLOB:
            guard let bytes = sqlite3_column_blob(stmt, 0) else { return nil }
            let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, 0)))
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16LittleEndian)
        default:
            return nil
        }
    }
}

private struct GrokBotSecretsFile: Decodable {
    let cursorAccounts: String?

    enum CodingKeys: String, CodingKey {
        case cursorAccounts = "cursor-accounts"
    }
}

private struct GrokBotCursorAccounts: Decodable {
    let active: String?
    let accounts: [String: AccountEntry]?

    struct AccountEntry: Decodable {
        let cursorAccessToken: String?

        enum CodingKeys: String, CodingKey {
            case cursorAccessToken = "cursor-access-token"
        }
    }
}

private actor CursorAuthCache {
    private struct CachedEntry {
        let auth: CursorResolvedAuth
        let resolvedAt: Date
        let cursorDBModifiedAt: Date?
        let grokSecretsModifiedAt: Date?
    }

    private let ttl: TimeInterval = 45
    private var entry: CachedEntry?
    private var masterPasswords: [String: String] = [:]
    private var generation: UInt64 = 0
    private var inFlight: Task<(
        auth: CursorResolvedAuth,
        masterPasswords: [String: String],
        cursorDBModifiedAt: Date?,
        grokSecretsModifiedAt: Date?
    ), Error>?

    func resolve() async throws -> CursorResolvedAuth {
        if let entry, isReusable(entry) {
            return entry.auth
        }

        if let existing = inFlight {
            return try await existing.value.auth
        }

        let currentGeneration = generation
        let currentPasswords = masterPasswords
        let task = Task.detached(priority: .utility) {
            try CursorAuthReader.resolveUncached(cachedMasterPasswords: currentPasswords)
        }
        inFlight = task

        do {
            let result = try await task.value
            if generation == currentGeneration {
                masterPasswords = result.masterPasswords
                entry = CachedEntry(
                    auth: result.auth,
                    resolvedAt: Date(),
                    cursorDBModifiedAt: result.cursorDBModifiedAt,
                    grokSecretsModifiedAt: result.grokSecretsModifiedAt
                )
                inFlight = nil
            }
            return result.auth
        } catch {
            if generation == currentGeneration {
                inFlight = nil
            }
            throw error
        }
    }

    func invalidate(clearMasterPassword: Bool) {
        generation &+= 1
        entry = nil
        inFlight = nil
        if clearMasterPassword {
            masterPasswords.removeAll()
        }
    }

    private func isReusable(_ cached: CachedEntry) -> Bool {
        guard Date().timeIntervalSince(cached.resolvedAt) < ttl else {
            return false
        }
        if let expiresAt = cached.auth.expiresAt, expiresAt.timeIntervalSinceNow <= 30 {
            return false
        }
        if cached.cursorDBModifiedAt != nil || cached.grokSecretsModifiedAt != nil {
            let currentCursorMod = CursorAuthReader.fileModificationDate(atPath: CursorAuthReader.defaultDBPath)
            let currentGrokMod = CursorAuthReader.fileModificationDate(atPath: CursorAuthReader.defaultGrokBotSecretsPath)
            if currentCursorMod != cached.cursorDBModifiedAt || currentGrokMod != cached.grokSecretsModifiedAt {
                return false
            }
        }
        return true
    }
}
