import SwiftUI
import AppKit

/// Shared Jarvis brand glyph. Drawn in code so the menu bar can use a real
/// monochrome *template* image (it follows the menu bar tint in light/dark)
/// without adding an asset package or a dependency.
enum JarvisGlyph {
    private static var cache: [Int: NSImage] = [:]

    /// A waveform riding inside an orbit ring, sized to the menu bar.
    static func image(pointSize: CGFloat = 18) -> NSImage {
        let key = Int((pointSize * 4).rounded())
        if let cached = cache[key] { return cached }
        let image = draw(pointSize: pointSize)
        cache[key] = image
        return image
    }

    private static func draw(pointSize: CGFloat) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: size, flipped: false) { rect in
            let side = min(rect.width, rect.height)
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // Template images ignore colour; only the alpha channel is used.
            NSColor.black.setStroke()
            NSColor.black.setFill()

            let ringInset = side * 0.07
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: ringInset, dy: ringInset))
            ring.lineWidth = max(1, side * 0.075)
            ring.stroke()

            let bars: [CGFloat] = [0.32, 0.60, 0.90, 0.60, 0.32]
            let barWidth = max(1, side * 0.09)
            let gap = side * 0.062
            let totalWidth = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * gap
            var x = center.x - totalWidth / 2
            for factor in bars {
                let height = max(barWidth, side * 0.60 * factor)
                let bar = NSBezierPath(
                    roundedRect: NSRect(x: x, y: center.y - height / 2, width: barWidth, height: height),
                    xRadius: barWidth / 2,
                    yRadius: barWidth / 2
                )
                bar.fill()
                x += barWidth + gap
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// Small round Jarvis badge used in the panel header.
struct JarvisRoundGlyph: View {
    var size: CGFloat = 28
    var tint: Color = JarvisDesign.ColorToken.accent
    var isActive: Bool = false
    var isFocused: Bool = false

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(isActive ? 0.30 : 0.15))
            Image(nsImage: JarvisGlyph.image(pointSize: size * 0.56))
                .renderingMode(.template)
                .foregroundStyle(tint)
            Circle().strokeBorder(isFocused ? tint.opacity(0.75) : tint.opacity(0.32), lineWidth: isFocused ? 2 : 1)
        }
        .frame(width: size, height: size)
        .shadow(color: tint.opacity(isActive ? 0.45 : 0.18), radius: isActive ? 7 : 4)
    }
}

/// Notch-style chrome for the menu-bar panel: dark translucent material with a
/// square top edge (it meets the menu bar) and large rounded bottom corners,
/// plus a slide-down + fade entrance.
struct NotchPanelSurface<Content: View>: View {
    var cornerRadius: CGFloat = 26
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: cornerRadius,
            bottomTrailingRadius: cornerRadius,
            topTrailingRadius: 0,
            style: .continuous
        )
    }

    var body: some View {
        content()
            .background {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Color.black.opacity(colorScheme == .dark ? 0.46 : 0.30)
                    LinearGradient(
                        colors: [
                            JarvisDesign.ColorToken.accent.opacity(0.20),
                            .clear,
                            JarvisDesign.ColorToken.accentDeep.opacity(0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .blendMode(.screen)
                }
                .allowsHitTesting(false)
            }
            .overlay {
                shape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.32), lineWidth: 1)
            }
            .clipShape(shape)
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.44 : 0.22), radius: 26, y: 12)
            .offset(y: appeared ? 0 : (reduceMotion ? 0 : -26))
            .opacity(appeared ? 1 : 0)
            .onAppear {
                guard !appeared else { return }
                if reduceMotion {
                    appeared = true
                } else {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) { appeared = true }
                }
            }
    }
}

/// Turns the hosting window into a floating, transparent, borderless panel and
/// pins it to the top-centre of the screen so the popover drops down from the
/// menu bar instead of hanging off its status item.
struct NotchWindowConfigurator: NSViewRepresentable {
    var topGap: CGFloat = 0

    func makeNSView(context: Context) -> NSView {
        let view = WindowProbeView()
        view.onWindowChange = { configure($0) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let window = nsView.window
        DispatchQueue.main.async { configure(window) }
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert([.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle])
        if window.level.rawValue < NSWindow.Level.floating.rawValue {
            window.level = .floating
        }
        if window.styleMask.contains(.titled) {
            window.styleMask.remove(.titled)
            window.styleMask.insert(.fullSizeContentView)
        }
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        position(window)
    }

    private func position(_ window: NSWindow) {
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        let frame = window.frame
        guard frame.width > 0, frame.height > 0 else { return }
        let target = NSPoint(
            x: (visible.midX - frame.width / 2).rounded(),
            y: (visible.maxY - frame.height - topGap).rounded()
        )
        guard abs(frame.origin.x - target.x) > 0.5 || abs(frame.origin.y - target.y) > 0.5 else { return }
        window.setFrameOrigin(target)
    }

    private final class WindowProbeView: NSView {
        var onWindowChange: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindowChange?(window)
        }
    }
}

/// Lightweight toast shown for completed actions inside the panel.
struct JarvisToast: Identifiable {
    let id = UUID()
    var text: String
    var systemName: String = "checkmark.circle.fill"
    var tint: Color = .green
}

struct JarvisToastPill: View {
    let toast: JarvisToast

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: toast.systemName)
                .font(.system(size: 10, weight: .bold))
            Text(toast.text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, JarvisDesign.Spacing.sm)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .background(toast.tint.opacity(0.30), in: Capsule())
        .overlay {
            Capsule().strokeBorder(toast.tint.opacity(0.45), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.30), radius: 8, y: 3)
        .fixedSize(horizontal: false, vertical: true)
    }
}
