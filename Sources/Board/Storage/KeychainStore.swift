import Foundation
import os
import Security

enum KeychainStore {
    private static let service = "com.board.quota.credentials"
    private static let cache = OSAllocatedUnfairLock<[Account: String?]>(initialState: [:])

    enum Account: String, Hashable, Sendable {
        case cursorManualCookie = "cursor_manual_cookie"
        case openaiAdminKey = "openai_admin_key"
    }

    static func read(_ account: Account) -> String? {
        if let cached = cache.withLock({ $0[account] }) {
            return cached
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        let value: String?
        if status == errSecSuccess, let data = result as? Data {
            let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            value = (text?.isEmpty == false) ? text : nil
        } else {
            value = nil
        }
        if status == errSecSuccess || status == errSecItemNotFound {
            cache.withLock { $0[account] = value }
        }
        return value
    }

    @discardableResult
    static func save(_ value: String, for account: Account) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return delete(account)
        }

        let data = Data(trimmed.utf8)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            cache.withLock { $0[account] = trimmed }
            return true
        }

        guard updateStatus == errSecItemNotFound else { return false }
        var insertQuery = baseQuery
        insertQuery[kSecValueData as String] = data
        insertQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let ok = SecItemAdd(insertQuery as CFDictionary, nil) == errSecSuccess
        if ok {
            cache.withLock { $0[account] = trimmed }
        }
        return ok
    }

    @discardableResult
    static func delete(_ account: Account) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue
        ]
        let status = SecItemDelete(query as CFDictionary)
        let ok = status == errSecSuccess || status == errSecItemNotFound
        if ok {
            cache.withLock { $0[account] = .some(nil) }
        }
        return ok
    }

    static func readExternalPassword(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}
