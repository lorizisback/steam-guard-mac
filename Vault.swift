import Foundation
import Security

@MainActor
enum Vault {
  private static let item: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "local.steamguard.codes",
    kSecAttrAccount as String: "Accounts",
  ]

  static func load() throws -> [Account] {
    var query = item
    query[kSecReturnData as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { throw RestoreError.missing }
    guard status == errSecSuccess, let data = result as? Data,
      let accounts = try? JSONDecoder().decode([Account].self, from: data)
    else { throw RestoreError.keychain }
    try Account.validate(accounts)
    return accounts
  }

  // Store the entire set atomically and verify the read-back even on a repeat import.
  static func restore(_ accounts: [Account]) throws -> [Account] {
    try Account.validate(accounts)
    var entry = item
    entry[kSecAttrLabel as String] = "Steam Guard Codes"
    entry[kSecValueData as String] = try JSONEncoder().encode(accounts)
    let status = SecItemAdd(entry as CFDictionary, nil)
    guard status == errSecSuccess || status == errSecDuplicateItem else {
      throw RestoreError.keychain
    }
    return try verified(load(), matching: accounts)
  }

  // The file picker can return the same accounts in a different order.
  static func verified(_ stored: [Account], matching selected: [Account]) throws -> [Account] {
    guard Set(stored) == Set(selected) else { throw RestoreError.existing }
    return stored
  }
}
