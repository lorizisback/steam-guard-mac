import Foundation
import Security

@MainActor
enum Vault {
  enum Change {
    case add([Account])
    case remove(Account)

    func applying(to stored: [Account]) throws -> [Account] {
      switch self {
      case .add(let incoming):
        try Account.validate(incoming)
        var result = stored
        for account in incoming {
          if let saved = stored.first(where: { $0.name.lowercased() == account.name.lowercased() })
          {
            guard saved.key == account.key else { throw RestoreError.conflict }
          } else {
            result.append(account)
          }
        }
        guard result.count <= Account.limit else { throw RestoreError.limit }
        return result
      case .remove(let selected):
        // Never delete a replacement key from a stale window.
        guard stored.contains(selected) else { throw RestoreError.changed }
        return stored.filter { $0 != selected }
      }
    }
  }

  private static let item: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "local.steamguard.codes",
    kSecAttrAccount as String: "Accounts",
  ]

  private static func read() throws -> (accounts: [Account], reference: Data)? {
    var query = item
    query[kSecReturnData as String] = true
    query[kSecReturnPersistentRef as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let fields = result as? [String: Any],
      let reference = fields[kSecValuePersistentRef as String] as? Data,
      let data = fields[kSecValueData as String] as? Data,
      let accounts = try? JSONDecoder().decode([Account].self, from: data)
    else { throw RestoreError.keychain }
    try Account.validate(accounts)
    return (accounts, reference)
  }

  static func load() throws -> [Account] {
    guard let saved = try read() else { throw RestoreError.missing }
    return saved.accounts
  }

  // The legacy command has no owner prompt. It can create or verify, never merge.
  static func initialRestore(_ incoming: [Account], over stored: [Account]) throws -> [Account] {
    try Account.validate(incoming)
    guard stored.isEmpty || Set(incoming) == Set(stored) else { throw RestoreError.existing }
    return stored.isEmpty ? incoming : stored
  }

  static func restore(_ incoming: [Account]) throws -> Int {
    try update { try initialRestore(incoming, over: $0) }.accounts.count
  }

  static func apply(_ change: Change) throws -> (accounts: [Account], previousCount: Int) {
    try update(change.applying)
  }

  private static func update(_ transform: ([Account]) throws -> [Account]) throws -> (
    accounts: [Account], previousCount: Int
  ) {
    // All launches must share the same lock, even with different temporary directories.
    let support = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let url = support.appendingPathComponent("local.steamguard.codes.lock")
    let fd = open(url.path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { throw RestoreError.keychain }
    defer { close(fd) }
    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw RestoreError.busy }

    let saved = try read()
    let before = saved?.accounts ?? []
    let after = try transform(before)
    guard after != before else { return (before, before.count) }

    let status: OSStatus
    if let saved {
      var target = item
      target[kSecMatchItemList as String] = [saved.reference]
      if after.isEmpty {
        status = SecItemDelete(target as CFDictionary)
      } else {
        let update = [kSecValueData as String: try JSONEncoder().encode(after)]
        status = SecItemUpdate(target as CFDictionary, update as CFDictionary)
      }
    } else {
      var entry = item
      entry[kSecAttrLabel as String] = "Steam Guard Codes"
      entry[kSecValueData as String] = try JSONEncoder().encode(after)
      status = SecItemAdd(entry as CFDictionary, nil)
    }
    guard status == errSecSuccess, (try read()?.accounts ?? []) == after else {
      throw RestoreError.keychain
    }
    return (after, before.count)
  }
}
