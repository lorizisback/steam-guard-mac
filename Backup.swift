import Foundation

enum Backup {
  private static let byteLimit = 262_144
  private static let accountLimit = 32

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

    func account(expectedID: UInt64? = nil) throws -> Account {
      guard fullyEnrolled, session.steamID > 0, expectedID == nil || expectedID == session.steamID
      else { throw RestoreError.invalid }
      return Account(name: accountName, key: sharedSecret)
    }
  }

  // The picker can grant temporary access to URLs outside the app's container.
  static func readSelection(_ urls: [URL]) async throws -> [Account] {
    guard let first = urls.first, urls.count <= accountLimit else { throw RestoreError.selection }
    let scoped = urls.filter { $0.startAccessingSecurityScopedResource() }
    defer { for url in scoped { url.stopAccessingSecurityScopedResource() } }

    if urls.count == 1 {
      let info = try first.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
      if info.isDirectory == true {
        return try accounts { try readFile(first.appendingPathComponent($0)) }
      }
      guard info.isRegularFile == true else { throw RestoreError.selection }
      if ["7z", "zip"].contains(first.pathExtension.lowercased()) {
        return try accounts { try member($0, in: first) }
      }
    }
    guard urls.allSatisfy({ $0.pathExtension.lowercased() == "mafile" }) else {
      throw RestoreError.selection
    }
    let decoder = JSONDecoder()
    let records = try urls.map { url in
      try Task.checkCancellation()
      return try decoder.decode(Record.self, from: readFile(url))
    }
    guard Set(records.map { $0.session.steamID }).count == records.count else {
      throw RestoreError.invalid
    }
    let result = try records.map { try $0.account() }
    try Account.validate(result)
    return result
  }

  // A folder selected in the picker may contain links or special files.
  private static func readFile(_ url: URL) throws -> Data {
    let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    guard fd >= 0 else { throw RestoreError.unreadable }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    var info = stat()
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
      let data = try file.read(upToCount: byteLimit + 1), data.count <= byteLimit
    else { throw RestoreError.invalid }
    return data
  }

  static func accounts(read: (String) throws -> Data) throws -> [Account] {
    let decoder = JSONDecoder()
    let manifest = try decoder.decode(Manifest.self, from: read("manifest.json"))
    guard !manifest.encrypted else { throw RestoreError.encrypted }
    guard (1...accountLimit).contains(manifest.entries.count) else { throw RestoreError.invalid }

    let accounts = try manifest.entries.map { entry in
      try Task.checkCancellation()
      guard entry.filename == "\(entry.steamid).maFile" else { throw RestoreError.invalid }
      let record = try decoder.decode(Record.self, from: read(entry.filename))
      return try record.account(expectedID: entry.steamid)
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
    // A scan for a missing member can be silent. Check cancellation while waiting for bytes.
    var pipeStatus = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
    while true {
      try Task.checkCancellation()
      let ready = poll(&pipeStatus, 1, 100)
      if ready == 0 || (ready < 0 && errno == EINTR) { continue }
      guard ready > 0 else { throw RestoreError.archive }
      guard let block = try reader.read(upToCount: 65536), !block.isEmpty else { break }
      data += block
      guard data.count <= byteLimit else { throw RestoreError.invalid }
    }
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw RestoreError.archive }
    return data
  }
}
