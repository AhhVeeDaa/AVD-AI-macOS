// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation
import Security

public final class KeychainVaultService: @unchecked Sendable {
    public static let shared = KeychainVaultService()
    
    private let serviceName = "com.alexholland.witness.vault"
    private let queue = DispatchQueue(label: "com.awitness.keychainvault", attributes: .concurrent)
    
    private init() {}
    
    // MARK: - Store Secret (Hardware / Keychain Protected)
    
    public func storeSecret(key: String, secret: String) -> Bool {
        guard let data = secret.data(using: .utf8) else { return false }
        
        return queue.sync(flags: .barrier) {
            // Delete existing item if present
            let deleteQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: self.serviceName,
                kSecAttrAccount as String: key
            ]
            SecItemDelete(deleteQuery as CFDictionary)
            
            // Add new keychain item
            let addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: self.serviceName,
                kSecAttrAccount as String: key,
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
            ]
            
            let status = SecItemAdd(addQuery as CFDictionary, nil)
            return status == errSecSuccess
        }
    }
    
    // MARK: - Retrieve Secret
    
    public func getSecret(key: String) -> String? {
        return queue.sync {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: self.serviceName,
                kSecAttrAccount as String: key,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            
            var item: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &item)
            
            guard status == errSecSuccess, let data = item as? Data else {
                return nil
            }
            return String(data: data, encoding: .utf8)
        }
    }
    
    // MARK: - Delete Secret
    
    public func deleteSecret(key: String) -> Bool {
        return queue.sync(flags: .barrier) {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: self.serviceName,
                kSecAttrAccount as String: key
            ]
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
    }
    
    // MARK: - Check Secret Existence
    
    public func hasSecret(key: String) -> Bool {
        return getSecret(key: key) != nil
    }
}
