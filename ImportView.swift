import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
  @Binding var errorMessage: String?
  let lock: (() -> Void)?
  let cancel: () -> Void
  let save: ([Account]) -> Void

  @ViewState private var choosing = false
  @ViewState private var selection: [URL] = []
  @ViewState private var pending: [Account] = []

  private static let types = [
    UTType.folder, .zip, UTType(filenameExtension: "7z"),
    UTType(filenameExtension: "mafile"),
  ].compactMap { $0 }

  var body: some View {
    VStack(spacing: 14) {
      Image(systemName: pending.isEmpty ? "folder.badge.plus" : "checkmark.shield.fill")
        .font(.system(size: 36))
        .foregroundStyle(.blue)
        .accessibilityHidden(true)
      Text(title).font(.title2.bold())
      if !selection.isEmpty {
        ProgressView("Checking backup…").controlSize(.small)
      } else {
        Text(errorMessage ?? instructions)
          .foregroundStyle(errorMessage == nil ? Color.primary : Color.red)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 350)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack(spacing: 12) {
        if let lock {
          Button("Lock", systemImage: "lock", action: lock)
            .labelStyle(.iconOnly)
            .help("Lock and cancel import")
            .keyboardShortcut("l")
        }
        Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
        if pending.isEmpty {
          Button("Choose backup…") { choosing = true }
            .disabled(!selection.isEmpty)
            .keyboardShortcut(.defaultAction)
        } else {
          Button("Import and unlock") { save(pending) }
            .keyboardShortcut(.defaultAction)
        }
      }
      .controlSize(.large)
    }
    .fileImporter(
      isPresented: $choosing, allowedContentTypes: Self.types, allowsMultipleSelection: true
    ) { result in
      do {
        selection = try result.get()
        errorMessage = nil
      } catch {
        errorMessage = RestoreError.unreadable.rawValue
      }
    }
    .task(id: selection) {
      let urls = selection
      guard !urls.isEmpty else { return }
      defer { selection = [] }
      do {
        let accounts = try await Backup.readSelection(urls)
        guard !Task.isCancelled else { return }
        pending = accounts
      } catch {
        guard !Task.isCancelled else { return }
        errorMessage = (error as? RestoreError ?? .invalid).rawValue
      }
    }
  }

  private var title: String {
    if pending.isEmpty { return "Import SDA backup" }
    return pending.count == 1 ? "1 account ready" : "\(pending.count) accounts ready"
  }

  private var instructions: String {
    if pending.isEmpty {
      return
        "Choose an unencrypted ZIP or 7z archive, a maFiles folder or individual .maFile files."
    }
    return
      "New accounts will be added to this Mac’s Keychain. Matching accounts are skipped. Saved keys won’t be replaced."
  }
}
