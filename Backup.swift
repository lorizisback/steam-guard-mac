import Foundation

enum Backup {
  private struct Manifest: Decodable {
    struct Entry: Decodable {
      let filename: String
      let steamid: UInt64
    }
    let encrypted: Bool
    let entries: [Entry]
  }

  private struct Record: Decodable {
    struct SessionID: Decodable {
      let steamID: UInt64
      enum CodingKeys: String, CodingKey { case steamID = "SteamID" }
    }
    enum CodingKeys: String, CodingKey {
      case session = "Session"
      case accountName = "account_name"
      case sharedSecret = "shared_secret"
      case fullyEnrolled = "fully_enrolled"
    }
    let accountName: String
    let sharedSecret: Data
    let fullyEnrolled: Bool
    let session: SessionID
  }

  static func accounts(read: (String) throws -> Data) throws -> [Account] {
    let decoder = JSONDecoder()
    let manifest = try decoder.decode(Manifest.self, from: read("manifest.json"))
    guard !manifest.encrypted else { throw RestoreError.encrypted }
    guard (1...32).contains(manifest.entries.count) else { throw RestoreError.invalid }

    let accounts = try manifest.entries.map { entry in
      guard entry.filename == "\(entry.steamid).maFile" else { throw RestoreError.invalid }
      let record = try decoder.decode(Record.self, from: read(entry.filename))
      guard record.fullyEnrolled, record.session.steamID == entry.steamid else {
        throw RestoreError.invalid
      }
      return Account(name: record.accountName, key: record.sharedSecret)
    }
    try Account.validate(accounts)
    return accounts
  }

  // Only stream selected files into memory. Never unpack the Windows application.
  static func member(_ name: String, in archive: URL) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/bsdtar")
    process.arguments = ["-xOf", archive.path, "maFiles/\(name)"]
    process.standardInput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    let reader = pipe.fileHandleForReading
    defer {
      reader.closeFile()
      if process.isRunning { process.terminate() }
    }
    var data = Data()
    while let block = try reader.read(upToCount: 65536), !block.isEmpty {
      data += block
      guard data.count <= 262144 else { throw RestoreError.invalid }
    }
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw RestoreError.archive }
    return data
  }
}
