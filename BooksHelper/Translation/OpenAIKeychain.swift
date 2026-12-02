import Foundation
import Security

actor OpenAIKeychain {
    private struct KeychainFailure: LocalizedError {
        let status: OSStatus

        var errorDescription: String? {
            SecCopyErrorMessageString(status, nil) as String?
        }
    }

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "org.bookshelper.BooksHelper.OpenAI",
            kSecAttrAccount as String: "API Key",
        ]
    }

    func containsKey() throws -> Bool {
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecItemNotFound { return false }
        try check(status)
        return true
    }

    func load() throws -> String? {
        var item = query
        item[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = result as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else {
            throw KeychainFailure(status: errSecDecode)
        }
        return key
    }

    func save(_ key: String) throws {
        let value = [kSecValueData as String: Data(key.utf8)]
        var item = query
        item.merge(value) { _, new in new }
        item[kSecAttrLabel as String] = "BooksHelper OpenAI API Key"
        let status = SecItemAdd(item as CFDictionary, nil)
        try check(status == errSecDuplicateItem
            ? SecItemUpdate(query as CFDictionary, value as CFDictionary)
            : status)
    }

    func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        if status != errSecSuccess { throw KeychainFailure(status: status) }
    }
}
