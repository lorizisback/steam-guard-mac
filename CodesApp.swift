import LocalAuthentication
import SwiftUI

// Use the property wrapper directly on command line toolchains without SwiftUIMacros.
typealias ViewState<Value> = SwiftUI.State<Value>

@main
struct CodesApp: App {
  init() {
    let args = CommandLine.arguments
    if args.dropFirst().first == "--restore" {
      guard args.count == 3 else { exit(2) }
      do {
        let accounts = try Backup.accounts {
          try Backup.member($0, in: URL(fileURLWithPath: args[2]))
        }
        let count = try Vault.restore(accounts)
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
  @ViewState private var selection = ""
  @ViewState private var importSession: UUID?
  @ViewState private var summary: String?
  @ViewState private var errorMessage: String?
  @ViewState private var prompt: LAContext?

  var body: some View {
    VStack(spacing: 16) {
      if let session = importSession {
        ImportView(
          errorMessage: $errorMessage,
          lock: accounts.isEmpty ? nil : { lock() },
          cancel: {
            errorMessage = nil
            importSession = nil
          }
        ) { authenticate(.add($0)) }
        .id(session)
      } else if accounts.isEmpty {
        Image(systemName: "lock.shield.fill")
          .font(.system(size: 42))
          .foregroundStyle(.blue)
        Text("Steam Guard").font(.title.bold())
        Text(errorMessage ?? "Unlock to see your sign-in codes.")
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondary)
          .frame(maxWidth: 330)
        HStack(spacing: 12) {
          Button("Import backup…", action: startImport)
          Button("Unlock") { authenticate() }
            .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
      } else {
        CodeView(
          accounts: accounts, selection: $selection, summary: summary, lock: lock, add: startImport
        ) {
          authenticate(.remove($0))
        }
      }
    }
    .disabled(prompt != nil)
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
    selection = ""
    importSession = nil
    summary = nil
    errorMessage = nil
  }

  private func startImport() {
    errorMessage = nil
    summary = nil
    importSession = UUID()
  }

  private func showResult(_ saved: [Account], previousCount: Int) {
    accounts = saved
    importSession = nil
    errorMessage = nil
    let delta = saved.count - previousCount
    if delta > 0 {
      selection = saved[previousCount].name
      summary = delta == 1 ? "1 account added" : "\(delta) accounts added"
    } else if delta == 0 {
      if !saved.contains(where: { $0.name == selection }) { selection = saved[0].name }
      summary = "Already saved on this Mac"
    } else {
      selection = saved.first?.name ?? ""
      summary = "Account removed from this Mac"
      if saved.isEmpty { errorMessage = summary }
    }
  }

  private func authenticate(_ change: Vault.Change? = nil) {
    guard prompt == nil else { return }
    summary = nil
    let context = LAContext()
    prompt = context
    let reason =
      switch change {
      case .add: "Add Steam Guard accounts to this Mac"
      case .remove: "Remove the selected Steam Guard account from this Mac"
      case nil: "Show your Steam Guard codes"
      }
    Task { @MainActor in
      let authorised = try? await context.evaluatePolicy(
        .deviceOwnerAuthentication, localizedReason: reason)
      guard context === prompt else { return }
      defer { if context === prompt { prompt = nil } }
      guard authorised == true else {
        if case .remove = change {
          summary = "Account not removed"
          return
        }
        errorMessage = "Use Touch ID or your Mac password to try again."
        return
      }
      do {
        if let change {
          let result = try Vault.apply(change)
          guard context === prompt else { return }
          showResult(result.accounts, previousCount: result.previousCount)
        } else {
          let saved = try Vault.load()
          guard context === prompt else { return }
          accounts = saved
          selection = saved[0].name
          errorMessage = nil
        }
      } catch {
        guard context === prompt else { return }
        if case RestoreError.missing = error, change == nil {
          startImport()
        } else {
          if case .remove = change { lock() }
          let failure = error as? RestoreError ?? .keychain
          // A different selection is required. Keep the pending files for transient errors.
          if failure == .conflict || failure == .limit { startImport() }
          errorMessage = failure.rawValue
        }
      }
    }
  }
}

struct CodeView: View {
  let accounts: [Account]
  @Binding var selection: String
  let summary: String?
  let lock: () -> Void
  let add: () -> Void
  let remove: (Account) -> Void
  @ViewState private var confirmingRemoval = false
  @ViewState private var copiedUntil = Date.distantPast
  @ViewState private var copyFailed = false

  var body: some View {
    let account = accounts.first { $0.name == selection } ?? accounts[0]
    VStack(spacing: 12) {
      HStack {
        Picker("Account", selection: $selection) {
          ForEach(accounts, id: \.name) { entry in
            Text(entry.name).tag(entry.name)
          }
        }
        Menu("Manage") {
          Button("Add accounts…", systemImage: "person.badge.plus", action: add)
          Divider()
          Button("Remove account…", systemImage: "trash", role: .destructive) {
            confirmingRemoval = true
          }
        }
        .fixedSize()
      }
      .alert("Remove \(account.name) from this Mac?", isPresented: $confirmingRemoval) {
        Button("Cancel", role: .cancel) {}
        Button("Remove", role: .destructive) { remove(account) }
      } message: {
        Text(
          "Keep a backup first. This removes the account from this Mac’s Keychain. Steam Guard stays active on Steam. Lock any other open copies of this app."
        )
      }
      .onChange(of: selection) {
        copiedUntil = .distantPast
        copyFailed = false
      }

      if let summary {
        Text(summary).font(.callout).foregroundStyle(.secondary)
      }

      TimelineView(.periodic(from: .init(timeIntervalSince1970: 0), by: 1)) { timeline in
        let seconds = Int(timeline.date.timeIntervalSince1970)
        let remaining = 30 - seconds % 30
        let code = account.code(at: seconds)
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
              copy(account)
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
