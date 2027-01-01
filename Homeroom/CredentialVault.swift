import Foundation
import Security

struct PortalCredentials: Codable {
    var username: String
    var password: String
}

enum CredentialVault {
    private static let servicePrefix = "com.homeroom.portal."

    static func load(for portal: String) -> PortalCredentials? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicePrefix + portal,
            kSecAttrAccount as String: "login",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(PortalCredentials.self, from: data)
    }

    static func save(_ credentials: PortalCredentials, for portal: String) throws {
        guard let data = try? JSONEncoder().encode(credentials) else {
            throw CredentialError.encodingFailed
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicePrefix + portal,
            kSecAttrAccount as String: "login"
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            newItem[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(newItem as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw CredentialError.keychain(addStatus) }
        } else if status != errSecSuccess {
            throw CredentialError.keychain(status)
        }
    }

    static func delete(for portal: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicePrefix + portal,
            kSecAttrAccount as String: "login"
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw CredentialError.keychain(status)
        }
    }

    enum CredentialError: LocalizedError {
        case encodingFailed
        case keychain(OSStatus)

        var errorDescription: String? {
            switch self {
            case .encodingFailed: return "The sign-in details could not be saved."
            case .keychain(let status): return "The sign-in details could not be saved (Keychain error \(status))."
            }
        }
    }
}
