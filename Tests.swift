import Foundation

@main
enum Tests {
  static func main() async throws {
    // Independent Python hmac.digest fixtures using the public RFC 4226 test key.
    let test = Account(name: "first", key: Data("12345678901234567890".utf8))
    for (time, expected) in [
      (0, "GG5F5"), (29, "GG5F5"), (30, "PV9M4"), (59, "PV9M4"),
      (60, "B26KJ"), (1_700_000_000, "R87JJ"), (2_147_483_648, "866PD"),
    ] {
      precondition(test.code(at: time) == expected)
    }

    let manifest = """
      {"encrypted":false,"entries":[{"filename":"1.maFile","steamid":1},{"filename":"2.maFile","steamid":2}]}
      """
    let other = Account(name: "second", key: Data("09876543210987654321".utf8))
    func record(_ account: Account, id: Int) -> String {
      """
      {"account_name":"\(account.name)","shared_secret":"\(account.key.base64EncodedString())",
       "fully_enrolled":true,"Session":{"SteamID":\(id),"token":"discard"},"identity_secret":"discard"}
      """
    }
    let first = record(test, id: 1)
    let second = record(other, id: 2)
    let files = ["manifest.json": manifest, "1.maFile": first, "2.maFile": second]
    let accounts = try Backup.accounts { Data(files[$0]!.utf8) }
    precondition(accounts == [test, other])
    try checkAccountChanges(test, other)
    let stored = try JSONEncoder().encode(accounts)
    precondition(!String(decoding: stored, as: UTF8.self).contains("discard"))

    for (name, text) in [
      ("manifest.json", manifest.replacingOccurrences(of: "false", with: "true")),
      ("manifest.json", manifest.replacingOccurrences(of: "1.maFile", with: "../1.maFile")),
      ("manifest.json", #"{"encrypted":false,"entries":[]}"#),
      ("2.maFile", second.replacingOccurrences(of: "second", with: "FIRST")),
      ("2.maFile", second.replacingOccurrences(of: "true", with: "false")),
      ("2.maFile", second.replacingOccurrences(of: other.key.base64EncodedString(), with: "AQ==")),
      ("2.maFile", record(other, id: 1)),
      ("2.maFile", "broken"),
    ] {
      let invalid = try? Backup.accounts { Data(($0 == name ? text : files[$0]!).utf8) }
      precondition(invalid == nil)
    }

    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let folder = temp.appendingPathComponent("maFiles")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    for (name, text) in files {
      try Data(text.utf8).write(to: folder.appendingPathComponent(name))
    }
    let firstURL = folder.appendingPathComponent("1.maFile")
    let secondURL = folder.appendingPathComponent("2.maFile")
    let single = try await Backup.readSelection([firstURL])
    let pair = try await Backup.readSelection([firstURL, secondURL])
    let directory = try await Backup.readSelection([folder])
    precondition(single == [test] && pair == accounts && directory == accounts)

    for format in ["7zip", "zip"] {
      let archive = temp.appendingPathComponent(format == "zip" ? "Test SDA.zip" : "Test SDA.7z")
      let tar = Process()
      tar.executableURL = URL(fileURLWithPath: "/usr/bin/bsdtar")
      tar.arguments = ["--format", format, "-cf", archive.path, "-C", temp.path, "maFiles"]
      try tar.run()
      tar.waitUntilExit()
      precondition(tar.terminationStatus == 0)
      let imported = try await Backup.readSelection([archive])
      precondition(imported == accounts)
      let missing = try? Backup.member("missing", in: archive)
      precondition(missing == nil)
      let cancelled = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try Backup.member("manifest.json", in: archive)
      }
      do {
        _ = try await cancelled.value
        preconditionFailure("Read a cancelled archive")
      } catch is CancellationError {}
    }

    let link = temp.appendingPathComponent("link.maFile")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: firstURL)
    let large = temp.appendingPathComponent("large.maFile")
    try Data((first + String(repeating: " ", count: 262_144)).utf8).write(to: large)
    let duplicateID = temp.appendingPathComponent("duplicate.maFile")
    try Data(record(other, id: 1).utf8).write(to: duplicateID)
    let invalidFile = temp.appendingPathComponent("invalid.maFile")
    try Data("broken".utf8).write(to: invalidFile)
    for selection in [
      [], [folder, firstURL], [firstURL, invalidFile], [firstURL, duplicateID],
      [firstURL, firstURL],
      [large], [link], [temp], [folder.appendingPathComponent("manifest.json")],
    ] {
      let invalid = try? await Backup.readSelection(selection)
      precondition(invalid == nil)
    }
    let many = try (1...33).map { id in
      let url = temp.appendingPathComponent("account-\(id).maFile")
      let account = Account(name: "sample_\(id)", key: Data(repeating: UInt8(id), count: 20))
      try Data(record(account, id: id).utf8).write(to: url)
      return url
    }
    let full = try await Backup.readSelection(Array(many.prefix(32)))
    precondition(full.count == 32)
    let atCapacity = try Vault.Change.add([full[0]]).applying(to: full)
    precondition(atCapacity == full)
    do {
      _ = try Vault.Change.add([test]).applying(to: full)
      preconditionFailure("Exceeded the limit across imports")
    } catch RestoreError.limit {}
    do {
      _ = try await Backup.readSelection(many)
      preconditionFailure("Accepted more than 32 accounts")
    } catch RestoreError.selection {}
    print("Passed code, rollover, validation, privacy, import and account management checks.")
  }

  @MainActor static func checkAccountChanges(_ first: Account, _ second: Account) throws {
    let third = Account(name: "third", key: Data(repeating: 9, count: 20))
    let restoredFirst = try Vault.initialRestore([first], over: [])
    let reordered = try Vault.initialRestore([second, first], over: [first, second])
    precondition(restoredFirst == [first] && reordered == [first, second])
    do {
      _ = try Vault.initialRestore([first, second], over: [first])
      preconditionFailure("Unauthenticated restore appended an account")
    } catch RestoreError.existing {}
    let initial = try Vault.Change.add([first]).applying(to: [])
    let alias = Account(name: first.name.uppercased(), key: first.key)
    let merged = try Vault.Change.add([second, alias, third]).applying(to: initial)
    precondition(merged == [first, second, third])
    let replay = try Vault.Change.add([third, first]).applying(to: merged)
    precondition(replay == merged)

    let conflict = Account(name: alias.name, key: third.key)
    do {
      _ = try Vault.Change.add([second, conflict]).applying(to: initial)
      preconditionFailure("Accepted a new key for a saved account")
    } catch RestoreError.conflict {}

    let remaining = try Vault.Change.remove(second).applying(to: merged)
    precondition(remaining == [first, third])
    let last = try Vault.Change.remove(first).applying(to: remaining)
    precondition(last == [third])
    let empty = try Vault.Change.remove(third).applying(to: last)
    precondition(empty.isEmpty)
    let restored = try Vault.Change.add([second]).applying(to: empty)
    precondition(restored == [second])
    let stale = Account(name: second.name, key: first.key)
    for removed in [stale, third] {
      do {
        _ = try Vault.Change.remove(removed).applying(to: restored)
        preconditionFailure("Removed a stale or missing account")
      } catch RestoreError.changed {}
    }
  }
}
