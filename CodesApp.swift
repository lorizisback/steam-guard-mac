import LocalAuthentication
import SwiftUI

// Use the property wrapper directly on command line toolchains without SwiftUIMacros.
private typealias ViewState<Value> = SwiftUI.State<Value>

@main
struct CodesApp: App {
  init() {
    let args = CommandLine.arguments
    if args.dropFirst().first == "--restore" {
      guard args.count == 3 else { exit(2) }
      do {
        let count = try Vault.restore(from: URL(fileURLWithPath: args[2]))
        print("Verified \(count) authenticator(s) in Keychain.")
        exit(0)
      } catch {
        print((error as? RestoreError ?? .invalid).rawValue)
        exit(1)
      }
    }
  }

  var body: some Scene {
    Window("Steam Guard Codes", id: "codes") {
      GuardWindow()
        .frame(width: 380, height: 280)
        .padding(.horizontal, 24)
    }
    .windowResizability(.contentSize)
  }
}

struct GuardWindow: View {
  @ViewState private var accounts: [Account] = []
  @ViewState private var errorMessage: String?
  @ViewState private var prompt: LAContext?

  var body: some View {
    VStack(spacing: 16) {
      if accounts.isEmpty {
        Image(systemName: "lock.shield.fill")
          .font(.system(size: 42))
          .foregroundStyle(.blue)
        Text("Steam Guard").font(.title.bold())
        Text(errorMessage ?? "Unlock to see your sign-in codes.")
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondary)
          .frame(maxWidth: 330)
        Button("Unlock", action: unlock)
          .disabled(prompt != nil)
          .controlSize(.large)
          .keyboardShortcut(.defaultAction)
      } else {
        CodeView(accounts: accounts, lock: lock)
      }
    }
    .onDisappear(perform: lock)
    .onReceive(
      NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
    ) { _ in lock() }
    .onReceive(
      NSWorkspace.shared.notificationCenter.publisher(
        for: NSWorkspace.sessionDidResignActiveNotification)
    ) { _ in lock() }
  }

  private func lock() {
    prompt?.invalidate()
    prompt = nil
    accounts = []
    errorMessage = nil
  }

  private func unlock() {
    let context = LAContext()
    prompt = context
    Task { @MainActor in
      let authorised = try? await context.evaluatePolicy(
        .deviceOwnerAuthentication, localizedReason: "Show your Steam Guard codes")
      guard context === prompt else { return }
      prompt = nil
      guard authorised == true else {
        errorMessage = "Still locked. Use Touch ID or your Mac password to try again."
        return
      }
      do {
        accounts = try Vault.load()
      } catch {
        errorMessage = (error as? RestoreError ?? .keychain).rawValue
      }
    }
  }
}

struct CodeView: View {
  let accounts: [Account]
  let lock: () -> Void
  @ViewState private var selection = 0
  @ViewState private var copiedUntil = Date.distantPast
  @ViewState private var copyFailed = false

  var body: some View {
    VStack(spacing: 18) {
      Picker("Account", selection: $selection) {
        ForEach(accounts.indices, id: \.self) { i in
          Text(accounts[i].name).tag(i)
        }
      }
      .onChange(of: selection) {
        copiedUntil = .distantPast
        copyFailed = false
      }

      TimelineView(.periodic(from: .init(timeIntervalSince1970: 0), by: 1)) { timeline in
        let seconds = Int(timeline.date.timeIntervalSince1970)
        let remaining = 30 - seconds % 30
        let code = accounts[selection].code(at: seconds)
        let accent: Color = remaining <= 5 ? .orange : .cyan
        VStack(spacing: 18) {
          VStack(spacing: 12) {
            Text(code)
              .font(.system(size: 54, weight: .semibold, design: .monospaced))
              .tracking(7)
              .accessibilityLabel(code.map(String.init).joined(separator: " "))
            HStack(spacing: 14) {
              ProgressView(value: Double(remaining), total: 30)
                .tint(accent)
                .accessibilityHidden(true)
              Text("Refreshes in \(remaining)s")
                .monospacedDigit()
                .foregroundStyle(remaining <= 5 ? .orange : .white)
            }
          }
          .padding(20)
          .foregroundStyle(.white)
          .background(
            Color(red: 0.055, green: 0.14, blue: 0.24),
            in: RoundedRectangle(cornerRadius: 14)
          )
          .environment(\.colorScheme, .dark)

          HStack {
            Button("Lock", systemImage: "lock", action: lock)
              .keyboardShortcut("l")
            Spacer()
            if copyFailed { Text("Copy failed").foregroundStyle(.red) }
            let copied = timeline.date < copiedUntil
            Button(
              copied ? "Copied" : "Copy code", systemImage: copied ? "checkmark" : "doc.on.doc"
            ) {
              copy(accounts[selection])
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("c")
          }
          .controlSize(.large)
        }
      }
    }
  }

  private func copy(_ account: Account) {
    let now = Date()
    let seconds = Int(now.timeIntervalSince1970)
    let board = NSPasteboard.general
    board.prepareForNewContents(with: .currentHostOnly)
    let item = NSPasteboardItem()
    item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
    item.setString(account.code(at: seconds), forType: .string)
    copyFailed = !board.writeObjects([item])
    let expiry = Date(timeIntervalSince1970: Double(seconds - seconds % 30 + 30))
    copiedUntil = copyFailed ? .distantPast : min(expiry, now.addingTimeInterval(2))
  }
}
