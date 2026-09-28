import SwiftUI

struct WelcomeView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                JarvisIconChip(systemName: "bolt.circle.fill", color: JarvisDesign.ColorToken.accent, size: 64)
                    .shadow(color: JarvisDesign.Shadow.glow, radius: 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to Jarvis")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("Your private local command center")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
#if DMG_BUILD || SWIFT_PACKAGE
                    Text("Version \(JarvisAppVersion.display)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
#endif
                }
            }

            Text("Ask questions, inspect your desktop, remember useful facts, research public topics, and prepare computer actions — all with clear controls and your approval. Jarvis refuses dangerous or illegal requests and is not a substitute for a qualified professional.")
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 24)

            VStack(alignment: .leading, spacing: 13) {
                welcomeRow(icon: "mic.fill", title: "Talk when you choose", detail: "Use Record command for one deliberate voice request.")
                welcomeRow(icon: "eye.fill", title: "See local context", detail: "Capture your desktop only when you ask or enable ambient mode.")
                welcomeRow(icon: "hand.raised.fill", title: "You stay in control", detail: "Every computer action pauses for your approval before it runs.")
                welcomeRow(icon: "globe.americas.fill", title: "Research and learn", detail: "Ask about unfamiliar topics and Jarvis can look up public sources, explain them, and show where the information came from.")
                welcomeRow(icon: "lock.fill", title: "Private by design", detail: "Memory and lessons stay in this Mac's local storage. Research only uses public sources when you ask.")
            }
            .padding(JarvisDesign.Spacing.md)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.large, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: JarvisDesign.Radius.large, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            }
            .shadow(color: JarvisDesign.Shadow.card, radius: 12, y: 5)
            .padding(.vertical, JarvisDesign.Spacing.lg)

            HStack {
                Text("You can revisit this guide in Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                JarvisPrimaryButton(title: "Get started", systemName: "arrow.right") {
                    onContinue()
                }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(30)
        .frame(width: 520)
    }

    private func welcomeRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            JarvisIconChip(systemName: icon, color: JarvisDesign.ColorToken.accent, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}
