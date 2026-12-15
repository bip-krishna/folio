import SwiftUI

struct DriveNotebookButton: View {
    @Environment(Library.self) private var library
    let id: UUID
    let link: NotebookDriveLink?

    private var state: PDFSyncState? { library.syncState[id] }

    private var label: String {
        switch state {
        case .saving: "Uploading notebook…"
        case .conflict: "Drive version changed"
        case .needsAccess: "Check Google Drive access"
        case .waiting: "Upload queued"
        default:
            if link?.automatic == false { "Auto-upload paused" }
            else if link?.hasChanges == true { "Upload queued" }
            else if link?.baseline != nil { "Saved to Google Drive" }
            else { "Google Drive notebook sync" }
        }
    }

    private var symbol: String {
        switch state {
        case .saving: "icloud.and.arrow.up"
        case .conflict, .needsAccess: "exclamationmark.icloud"
        default:
            link?.baseline == nil || link?.hasChanges == true ? "icloud.and.arrow.up" : "checkmark.icloud"
        }
    }

    var body: some View {
        Menu {
            if let link {
                Text(label)
                switch state {
                case .conflict:
                    Text("Your edits stay here. In Cloud Files, use Import Drive version as a copy to keep both.")
                case .needsAccess(let message), .waiting(let message):
                    Text(message)
                default:
                    EmptyView()
                }
                Toggle("Auto-upload changes", isOn: Binding(get: { link.automatic }, set: {
                    library.setAutomatic($0, for: id)
                }))
                Button("Upload changes now") { Task { await library.syncNow(id) } }
                    .disabled(state == .saving || state == .conflict || !link.hasChanges)
            } else {
                Button("Sync with Google Drive", systemImage: "icloud.and.arrow.up") {
                    Task {
                        do { try await library.enableDriveNotebook(id) }
                        catch { library.problem = error.localizedDescription }
                    }
                }
                Text("Saves an editable copy in My Drive → Folio Notebooks.")
            }
        } label: {
            Label { Text("Notebook Google Drive sync") } icon: {
                FolioIcon(link == nil ? "cloud" : symbol, size: 25)
            }
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 40)
            .folioGlass(Capsule(), tint: link == nil ? nil : FolioStyle.mint, interactive: true)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .accessibilityLabel("Notebook Google Drive sync")
        .accessibilityValue(label)
        .accessibilityIdentifier("notebookDriveSync")
        .help(label)
    }
}
