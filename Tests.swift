import Foundation

@main
enum Tests {
  static func main() throws {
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
    let archive = temp.appendingPathComponent("Test SDA.7z")
    let tar = Process()
    tar.executableURL = URL(fileURLWithPath: "/usr/bin/bsdtar")
    tar.arguments = ["--format", "7zip", "-cf", archive.path, "-C", temp.path, "maFiles"]
    try tar.run()
    tar.waitUntilExit()
    precondition(tar.terminationStatus == 0)
    let imported = try Backup.accounts { try Backup.member($0, in: archive) }
    precondition(imported == accounts)
    let missing = try? Backup.member("missing", in: archive)
    precondition(missing == nil)
    print("Passed code, rollover, validation, privacy and archive checks.")
  }
}
