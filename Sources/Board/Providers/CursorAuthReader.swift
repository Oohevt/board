import CommonCrypto
import Foundation
import SQLite3

struct CursorResolvedAuth: Sendable {
    let cookieHeader: String
    let sourceLabel: String
    let cachedPlan: String?
}

enum CursorAuthError: LocalizedError, Sendable {
    case notFound
    case expired
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .notFound: "未检测到 Cursor 登录凭证"
        case .expired: "Cursor 登录凭证已过期"
        case .unreadable(let msg): msg
        }
    }
}

enum CursorAuthReader {
    static var defaultDBPath: String {
        "\(NSHomeDirectory())/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
    }

    static func resolve() throws -> CursorResolvedAuth {
        if let manual = KeychainStore.read(.cursorManualCookie), !manual.isEmpty {
            let cookie = normalizedManualCookie(manual)
            return CursorResolvedAuth(cookieHeader: cookie, sourceLabel: "钥匙串 Cookie", cachedPlan: nil)
        }

        let dbPath = defaultDBPath
        guard FileManager.default.fileExists(atPath: dbPath) else {
            throw CursorAuthError.notFound
        }

        let rawToken = try readItem(dbPath: dbPath, key: "cursorAuth/accessToken")
        let cachedPlan = try? readItem(dbPath: dbPath, key: "cursorAuth/stripeMembershipType")

        guard let rawToken, !rawToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CursorAuthError.notFound
        }

        let accessToken = try decryptIfNeeded(rawToken)
        let payload = try decodeJWTPayload(accessToken)

        if let exp = payload["exp"] as? NSNumber {
            let expDate = Date(timeIntervalSince1970: exp.doubleValue)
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
            sourceLabel: "state.vscdb",
            cachedPlan: BoardHTTP.formatPlanName(cachedPlan)
        )
    }

    private static func normalizedManualCookie(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("WorkosCursorSessionToken=") {
            return trimmed
        }
        return "WorkosCursorSessionToken=\(trimmed)"
    }

    private static func decryptIfNeeded(_ value: String) throws -> String {
        let prefix = "cursor-safe-storage:v1:"
        guard value.hasPrefix(prefix) else {
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let b64 = String(value.dropFirst(prefix.count))
        guard let encrypted = Data(base64Encoded: b64),
              encrypted.starts(with: Data("v10".utf8)),
              encrypted.count > 3
        else {
            throw CursorAuthError.unreadable("无法解码 Cursor 加密凭证")
        }

        for account in ["Cursor Key", "Cursor"] {
            guard let password = KeychainStore.readExternalPassword(
                service: "Cursor Safe Storage",
                account: account
            ) else { continue }

            if let plaintext = decryptChromiumV10(encrypted: encrypted, password: password),
               let decoded = String(data: plaintext, encoding: .utf8),
               !decoded.isEmpty
            {
                return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        throw CursorAuthError.unreadable("需要钥匙串授权以读取 Cursor 凭证")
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
