#if DMG_BUILD || SWIFT_PACKAGE
import SwiftUI

struct BackupPreviewSheet: View {
    let preview: JarvisBackupPreview
    let onImport: () -> Void
    let onCancel: () -> Void
    @EnvironmentObject private var assistant: AssistantStore

    var body: some View {
        VStack(alignment: .leading, spacing: JarvisDesign.Spacing.md) {
            HStack {
                JarvisIconChip(systemName: "externaldrive.badge.checkmark", color: assistant.accentColor, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Review backup")
                        .font(.title2.weight(.semibold))
                    Text("Nothing has changed yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Text("This local backup will replace the corresponding Jarvis data after you confirm.")
                .font(.body)

            JarvisSurface(padding: JarvisDesign.Spacing.sm) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(preview.summary)
                        .font(.subheadline.weight(.semibold))
                    Text("Created \(preview.createdAt, style: .date) at \(preview.createdAt, style: .time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if preview.includesClipboardHistory {
                        Label("Clipboard history is included", systemImage: "doc.on.clipboard")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else {
                        Label("Clipboard history is not included", systemImage: "lock.shield")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Text("Importing can overwrite current conversations, notes, settings, skills, and tasks. Keep a backup of the current state if you may need to undo this.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("Cancel") { onCancel() }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                Button("Import and replace", systemImage: "arrow.down.doc") { onImport() }
                    .buttonStyle(JarvisPrimaryButtonStyle())
            }
        }
        .padding(JarvisDesign.Spacing.lg)
        .frame(width: 520)
        .background(.ultraThinMaterial)
    }
}
#endif
