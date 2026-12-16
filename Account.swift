import CryptoKit
import Foundation

struct Account: Codable, Hashable {
  static let limit = 32
  let name: String
  let key: Data

  var isValid: Bool {
    key.count == 20 && name.wholeMatch(of: /[A-Za-z0-9_]{1,64}/) != nil
  }

  // SteamAuth uses the HOTP truncation step with a custom, least-significant-first alphabet.
  func code(at seconds: Int) -> String {
    let alphabet = Array("23456789BCDFGHJKMNPQRTVWXY")
    var counter = Int64(seconds / 30).bigEndian
    let digest = withUnsafeBytes(of: &counter) {
      Array(HMAC<Insecure.SHA1>.authenticationCode(for: $0, using: SymmetricKey(data: key)))
    }
    let offset = Int(digest[19] & 15)
    var value = digest[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) } & 0x7fff_ffff
    var result = ""
    for _ in 0..<5 {
      result.append(alphabet[value % alphabet.count])
      value /= alphabet.count
    }
    return result
  }

  static func validate(_ accounts: [Account]) throws {
    guard !accounts.isEmpty, accounts.allSatisfy(\.isValid),
      Set(accounts.map { $0.name.lowercased() }).count == accounts.count
    else { throw RestoreError.invalid }
  }
}

enum RestoreError: String, Error {
  case invalid = "Check the SDA backup. It must contain valid, enrolled accounts."
  case encrypted = "This importer requires an unencrypted SDA backup."
  case archive = "Cannot read the SDA archive. Check its path and permissions."
  case existing = "Different accounts are already stored. Use the app to add accounts."
  case conflict =
    "A saved account has a different sign-in key. Nothing changed. Choose only new accounts."
  case changed = "This account has changed. Unlock again to refresh your accounts."
  case limit = "This import would exceed 32 saved accounts. Nothing changed."
  case busy = "Another account change is in progress. Try again shortly."
  case keychain = "Cannot access Steam Guard Codes in your login keychain. Unlock it and retry."
  case selection = "Choose one ZIP, 7z or maFiles folder, or up to 32 .maFile files together."
  case unreadable =
    "Check that the selected files are readable and the folder contains manifest.json."
  case missing = "No accounts saved. Choose Import backup to get started."
}
