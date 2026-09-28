import SwiftUI

/// Shared visual language for the Jarvis Local command center.
enum JarvisDesign {
    enum ColorToken {
        static let accent = Color.cyan
        static let accentDeep = Color(red: 0.0, green: 0.52, blue: 0.62)
        static let background = Color(nsColor: .windowBackgroundColor)
        static let primaryText = Color.primary
        static let secondaryText = Color.secondary
        static let tertiaryText = Color.secondary.opacity(0.72)
        static let border = Color.white.opacity(0.14)
        static let borderStrong = Color.white.opacity(0.24)
        static let surfaceTint = Color.white.opacity(0.045)
        static let danger = Color.red
        static let success = Color.green
        static let warning = Color.orange
    }

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let small: CGFloat = 10
        static let medium: CGFloat = 14
        static let large: CGFloat = 18
        static let pill: CGFloat = 999
    }

    enum Shadow {
        static let card = Color.black.opacity(0.22)
        static let glow = Color.cyan.opacity(0.18)
    }

    enum Motion {
        static let quick = Animation.easeOut(duration: 0.16)
        static let standard = Animation.easeInOut(duration: 0.24)
        static let spring = Animation.spring(response: 0.28, dampingFraction: 0.82)
    }
}

struct JarvisPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : JarvisDesign.Motion.quick, value: configuration.isPressed)
    }
}

struct JarvisSurface<Content: View>: View {
    let cornerRadius: CGFloat
    let padding: CGFloat
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    init(cornerRadius: CGFloat = JarvisDesign.Radius.medium, padding: CGFloat = JarvisDesign.Spacing.md, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.thinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [JarvisDesign.ColorToken.accent.opacity(0.09), .clear, JarvisDesign.ColorToken.accentDeep.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            }
            .overlay {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(JarvisDesign.ColorToken.border, lineWidth: 1)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(colorScheme == .dark ? 0.22 : 0.48), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                        .padding(1)
                }
            }
            .shadow(color: JarvisDesign.Shadow.card, radius: 14, y: 6)
    }
}

struct JarvisIconChip: View {
    let systemName: String
    var color: Color = JarvisDesign.ColorToken.accent
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.13), in: Circle())
            .overlay {
                Circle().strokeBorder(color.opacity(0.18), lineWidth: 1)
            }
    }
}

struct JarvisPill: View {
    let title: String
    var systemName: String?
    var color: Color = JarvisDesign.ColorToken.accent

    var body: some View {
        HStack(spacing: JarvisDesign.Spacing.xxs) {
            if let systemName {
                Image(systemName: systemName)
            }
            Text(title)
        }
        .font(.system(size: 10, weight: .bold, design: .rounded))
        .tracking(0.8)
        .foregroundStyle(color)
        .padding(.horizontal, JarvisDesign.Spacing.sm)
        .padding(.vertical, JarvisDesign.Spacing.xs)
        .background(color.opacity(0.10), in: Capsule())
        .overlay { Capsule().strokeBorder(color.opacity(0.20), lineWidth: 1) }
    }
}

struct JarvisSectionHeader: View {
    let title: String
    let subtitle: String
    let systemName: String

    var body: some View {
        HStack(spacing: JarvisDesign.Spacing.sm) {
            JarvisIconChip(systemName: systemName, size: 38)
            VStack(alignment: .leading, spacing: JarvisDesign.Spacing.xxs) {
                Text(title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(JarvisDesign.ColorToken.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(subtitle)
            }
            Spacer(minLength: 0)
        }
    }
}

struct JarvisPrimaryButton: View {
    let title: String
    let systemName: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if let systemName { Image(systemName: systemName) }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, JarvisDesign.Spacing.md)
            .padding(.vertical, JarvisDesign.Spacing.sm)
            .background(
                LinearGradient(colors: [JarvisDesign.ColorToken.accent, JarvisDesign.ColorToken.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
            )
            .shadow(color: JarvisDesign.Shadow.glow, radius: 8, y: 3)
        }
        .buttonStyle(JarvisPressStyle())
    }
}

struct JarvisPrimaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, JarvisDesign.Spacing.sm)
            .padding(.vertical, JarvisDesign.Spacing.xs)
            .frame(minHeight: 44)
            .background(
                LinearGradient(colors: [JarvisDesign.ColorToken.accent, JarvisDesign.ColorToken.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            }
            .shadow(color: JarvisDesign.Shadow.glow, radius: 7, y: 2)
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : JarvisDesign.Motion.quick, value: configuration.isPressed)
    }
}

struct JarvisInputStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .foregroundStyle(JarvisDesign.ColorToken.primaryText)
            .padding(.horizontal, JarvisDesign.Spacing.sm)
            .padding(.vertical, JarvisDesign.Spacing.xs)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.72))
                RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
                    .fill(JarvisDesign.ColorToken.surfaceTint)
                RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
                    .strokeBorder(isFocused ? JarvisDesign.ColorToken.accent.opacity(0.72) : JarvisDesign.ColorToken.border, lineWidth: isFocused ? 1.5 : 1)
            }
            .shadow(color: isFocused ? JarvisDesign.Shadow.glow : .clear, radius: 8)
            .animation(JarvisDesign.Motion.quick, value: isFocused)
    }
}

extension View {
    func jarvisInputStyle(isFocused: Bool = false) -> some View {
        modifier(JarvisInputStyle(isFocused: isFocused))
    }
}

struct JarvisSecondaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(JarvisDesign.ColorToken.primaryText)
            .padding(.horizontal, JarvisDesign.Spacing.sm)
            .padding(.vertical, JarvisDesign.Spacing.xs)
            .frame(minHeight: 44)
            .background(
                configuration.isPressed ? JarvisDesign.ColorToken.accent.opacity(0.18) : JarvisDesign.ColorToken.surfaceTint,
                in: RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: JarvisDesign.Radius.small, style: .continuous)
                    .strokeBorder(configuration.isPressed ? JarvisDesign.ColorToken.accent.opacity(0.42) : JarvisDesign.ColorToken.border, lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : JarvisDesign.Motion.quick, value: configuration.isPressed)
    }
}

struct JarvisIconButton: View {
    let systemName: String
    let accessibilityLabel: String
    var color: Color = JarvisDesign.ColorToken.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            JarvisIconChip(systemName: systemName, color: color, size: 44)
        }
        .buttonStyle(JarvisPressStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

struct JarvisListRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    let systemName: String
    var color: Color = JarvisDesign.ColorToken.accent
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: JarvisDesign.Spacing.sm) {
            JarvisIconChip(systemName: systemName, color: color, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(JarvisDesign.ColorToken.secondaryText)
                }
            }
            Spacer(minLength: JarvisDesign.Spacing.xs)
            trailing()
        }
        .padding(.horizontal, JarvisDesign.Spacing.sm)
        .padding(.vertical, JarvisDesign.Spacing.xs)
        .contentShape(Rectangle())
    }
}

struct JarvisToggleRow: View {
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(JarvisDesign.ColorToken.secondaryText)
                }
            }
        }
        .toggleStyle(.switch)
        .padding(.vertical, JarvisDesign.Spacing.xs)
    }
}
