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
  static func restore(from archive: URL) throws -> Int {
    let accounts = try Backup.accounts { try Backup.member($0, in: archive) }
    var entry = item
    entry[kSecAttrLabel as String] = "Steam Guard Codes"
    entry[kSecValueData as String] = try JSONEncoder().encode(accounts)
    let status = SecItemAdd(entry as CFDictionary, nil)
    guard status == errSecSuccess || status == errSecDuplicateItem else {
      throw RestoreError.keychain
    }
    guard try load() == accounts else { throw RestoreError.existing }
    return accounts.count
  }
}
