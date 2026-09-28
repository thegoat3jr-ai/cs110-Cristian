import AppKit
import CoreGraphics
import Foundation

#if DMG_BUILD || SWIFT_PACKAGE
// MARK: - Vision model plumbing (DMG build / SwiftPM only)
//
// Screen Aware sends a user-selected screen region plus a question to a local
// Ollama vision model (moondream by default, llava optional). Everything runs
// on this Mac: no cloud service, no API keys, no screenshot is written to disk.

/// Result of asking the local Ollama vision model a question about an image.
enum VisionAnswer: Equatable {
    case reply(String)
    case needsSetup(VisionSetupState)
    case failed(String)
}

/// Why the local vision model could not run. Carries a helpful setup message
/// instead of crashing or failing silently.
enum VisionSetupState: Equatable {
    /// Ollama is not reachable on this Mac.
    case ollamaNotRunning
    /// Ollama is running but the requested vision model has not been pulled.
    case visionModelMissing(String)
    /// The selected model is text-only and cannot look at screen images.
    case modelLacksVision(String)

    /// User-facing instructions that get the vision feature working locally.
    func setupMessage(for modelName: String) -> String {
        switch self {
        case .ollamaNotRunning:
            return "I couldn’t reach Ollama, which runs the local vision model. Install Ollama from ollama.com (or start it with `ollama serve` in Terminal), then run `ollama pull \(modelName)` and try again. Everything stays on this Mac — no cloud service or API key is involved."
        case .visionModelMissing(let missing):
            return "Ollama is running, but the vision model `\(missing)` hasn’t been downloaded yet. In Terminal, run: `ollama pull \(missing)` — then try again. For higher-quality answers on Macs with more RAM, use llava instead: `ollama pull llava`, then switch the vision model in Jarvis. Everything stays on this Mac."
        case .modelLacksVision(let name):
            return "`\(name)` is a text-only model, so it can’t look at screen images. Install a vision model — `ollama pull moondream` (light) or `ollama pull llava` (higher quality on larger-RAM Macs) — then select it as the vision model in Jarvis. Everything stays on this Mac."
        }
    }
}

/// Decodes Ollama's error envelope: {"error":"..."}.
struct OllamaErrorResponse: Decodable {
    let error: String
}

/// Maps non-success Ollama responses to the most helpful `VisionAnswer`,
/// surfacing the server's own error text instead of a bare status code.
enum VisionErrorMapper {
    /// Returns nil for success (HTTP 200) so the caller decodes the reply.
    static func answer(forStatusCode code: Int, responseBody: Data, modelName: String) -> VisionAnswer? {
        guard code != 200 else { return nil }
        if code == 404 { return .needsSetup(.visionModelMissing(modelName)) }
        if let serverError = (try? JSONDecoder().decode(OllamaErrorResponse.self, from: responseBody))?.error {
            let lower = serverError.lowercased()
            if lower.contains("multimodal") || lower.contains("does not support images") {
                return .needsSetup(.modelLacksVision(modelName))
            }
            return .failed(SafetyGate.bounded(serverError, limit: 400))
        }
        return .failed("Ollama answered with status \(code).")
    }
}

/// Parses the spoken/typed command route for Screen Aware region vision,
/// e.g. "ask about this region what does this error say".
enum ScreenVisionCommand {
    /// Lowercased prefixes that start the region-vision flow. Longer phrases
    /// first so they win over shorter relatives.
    static let prefixes = [
        "ask about this screen region",
        "ask about this region",
        "ask about that region",
        "ask about the region",
        "ask about this area",
        "what does this region show"
    ]

    /// Question used when the command carries none (bare "ask about this
    /// region"), keeping the flow fully hands-free.
    static let defaultQuestion = "Describe what is shown in this selected region of my screen, including any visible text and anything notable about it."

    /// Returns the question part when `text` is a region-vision command —
    /// empty string when the command carries no question — or nil when `text`
    /// is some other command.
    static func question(fromCommand text: String) -> String? {
        let lower = text.lowercased()
        for prefix in prefixes where lower.hasPrefix(prefix) {
            let remainder = String(text.dropFirst(prefix.count))
                .trimmingCharacters(in: CharacterSet(charactersIn: " \t:,-"))
            // A remainder of only punctuation is not a question.
            if remainder.trimmingCharacters(in: .punctuationCharacters).isEmpty {
                return ""
            }
            return remainder
        }
        return nil
    }
}

/// Ollama `/api/generate` request body with image support. `images` holds raw
/// base64 JPEG/PNG data with no data: URI prefix. The strings-only request used
/// by `LocalModelClient.answer(...)` is intentionally left untouched.
struct OllamaVisionRequest: Encodable {
    let model: String
    let prompt: String
    let stream: Bool
    let images: [String]
}

struct OllamaVisionResponse: Decodable {
    let response: String
}

/// Converts a captured `CGImage` into the base64 payload Ollama expects.
enum VisionImageEncoder {
    /// JPEG-compressed base64 of `image`, downscaled so its longest edge is at
    /// most `maxDimension` pixels. Returns nil for degenerate images.
    static func base64JPEG(from image: CGImage, maxDimension: CGFloat = 1024, quality: CGFloat = 0.85) -> String? {
        let pixelWidth = CGFloat(image.width)
        let pixelHeight = CGFloat(image.height)
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        let longestEdge = max(pixelWidth, pixelHeight)
        let scaleFactor = longestEdge > maxDimension ? maxDimension / longestEdge : 1
        let targetWidth = max(1, Int((pixelWidth * scaleFactor).rounded()))
        let targetHeight = max(1, Int((pixelHeight * scaleFactor).rounded()))

        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let scaled = context.makeImage() else { return nil }
        let representation = NSBitmapImageRep(cgImage: scaled)
        representation.size = NSSize(width: targetWidth, height: targetHeight)
        guard let jpeg = representation.representation(using: .jpeg, properties: [.compressionFactor: quality]) else { return nil }
        return jpeg.base64EncodedString()
    }
}

// MARK: - Screen region capture (drag to select)

/// Pure geometry for turning a selection in display points (top-left origin)
/// into a pixel crop rectangle for a captured display image. Kept free of
/// AppKit so it can be unit tested.
enum ScreenRegionGeometry {
    /// Returns the clamped pixel crop rect, or nil when the selection is too
    /// small or the inputs are degenerate.
    static func pixelCropRect(for selection: CGRect, scale: CGFloat, pixelWidth: Int, pixelHeight: Int) -> CGRect? {
        guard scale > 0, pixelWidth > 0, pixelHeight > 0,
              selection.width >= 1, selection.height >= 1 else { return nil }
        let scaled = CGRect(
            x: selection.minX * scale,
            y: selection.minY * scale,
            width: selection.width * scale,
            height: selection.height * scale
        )
        let imageBounds = CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight)
        let clamped = scaled.intersection(imageBounds)
        guard clamped.width >= 2, clamped.height >= 2 else { return nil }
        return CGRect(
            x: clamped.minX.rounded(.down),
            y: clamped.minY.rounded(.down),
            width: clamped.width.rounded(.down),
            height: clamped.height.rounded(.down)
        )
    }
}

/// Result of a region selection session.
enum ScreenRegionOutcome {
    /// The cropped pixels of the region the user selected.
    case captured(CGImage)
    /// The user pressed Escape (or clicked away) without selecting.
    case cancelled
    /// Screen Recording permission is not granted.
    case permissionNeeded
    /// Capture failed for an unexpected reason.
    case captureFailed(String)
}

/// Read-only, session-scoped region capture.
///
/// Presents a transparent overlay on every display showing a screenshot frozen
/// before the overlay appeared; the user drags a rectangle and the selected
/// pixels are returned cropped, in memory only. Nothing is written to disk,
/// and no other app is clicked, typed into, or controlled in any way.
@MainActor
final class ScreenRegionSelector {
    static func selectRegion() async -> ScreenRegionOutcome {
        guard CGPreflightScreenCaptureAccess() else { return .permissionNeeded }
        var displays: [(screen: NSScreen, image: CGImage)] = []
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let image = CGDisplayCreateImage(number) else { continue }
            displays.append((screen, image))
        }
        guard !displays.isEmpty else {
            return .captureFailed("No display could be captured. Check that Screen Recording permission is enabled for JarvisLocal.")
        }
        return await withCheckedContinuation { continuation in
            RegionSelectionCoordinator(displays: displays, continuation: continuation).start()
        }
    }
}

/// Drives one selection session across all displays and resolves the
/// continuation exactly once.
private final class RegionSelectionCoordinator {
    private let displays: [(screen: NSScreen, image: CGImage)]
    private let continuation: CheckedContinuation<ScreenRegionOutcome, Never>
    private var windows: [NSWindow] = []
    private var finished = false

    init(displays: [(screen: NSScreen, image: CGImage)], continuation: CheckedContinuation<ScreenRegionOutcome, Never>) {
        self.displays = displays
        self.continuation = continuation
    }

    func start() {
        NSApp.activate(ignoringOtherApps: true)
        for (screen, image) in displays {
            let view = RegionSelectionView(image: image, viewSize: screen.frame.size)
            view.onCommit = { [self] rect in commit(selection: rect, from: view) }
            view.onCancel = { [self] in finish(.cancelled) }
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false, screen: screen)
            window.contentView = view
            window.level = .screenSaver
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.isReleasedWhenClosed = false
            window.ignoresMouseEvents = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            windows.append(window)
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(view)
        }
    }

    private func commit(selection: CGRect, from view: RegionSelectionView) {
        guard let pixelRect = ScreenRegionGeometry.pixelCropRect(
            for: selection,
            scale: view.scale,
            pixelWidth: view.image.width,
            pixelHeight: view.image.height
        ), let cropped = view.image.cropping(to: pixelRect) else {
            finish(.captureFailed("The selected region could not be cropped. Try again."))
            return
        }
        finish(.captured(cropped))
    }

    private func finish(_ outcome: ScreenRegionOutcome) {
        guard !finished else { return }
        finished = true
        for window in windows {
            if let view = window.contentView as? RegionSelectionView {
                view.onCommit = nil
                view.onCancel = nil
            }
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        continuation.resume(returning: outcome)
    }
}

/// Full-screen overlay that draws the frozen display image, dims everything
/// outside the selection, and resolves on drag or Escape.
private final class RegionSelectionView: NSView {
    let image: CGImage
    let scale: CGFloat
    var onCommit: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    private var startPoint: CGPoint?
    private var selectionRect: CGRect = .zero

    init(image: CGImage, viewSize: CGSize) {
        self.image = image
        self.scale = CGFloat(image.width) / max(viewSize.width, 1)
        super.init(frame: CGRect(origin: .zero, size: viewSize))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSImage(cgImage: image, size: bounds.size).draw(in: bounds)

        let dimPath = NSBezierPath(rect: bounds)
        if selectionRect.width > 1, selectionRect.height > 1 {
            dimPath.append(NSBezierPath(rect: selectionRect))
        }
        dimPath.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.45).setFill()
        dimPath.fill()

        if selectionRect.width > 1, selectionRect.height > 1 {
            let border = NSBezierPath(rect: selectionRect)
            border.lineWidth = 2
            NSColor.controlAccentColor.setStroke()
            border.stroke()
        } else {
            drawHint()
        }
    }

    private func drawHint() {
        let text = "Drag to select a screen region · Esc to cancel"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        let point = NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
        let background = NSBezierPath(
            roundedRect: NSRect(x: point.x - 14, y: point.y - 8, width: size.width + 28, height: size.height + 16),
            xRadius: 10,
            yRadius: 10
        )
        NSColor.black.withAlphaComponent(0.65).setFill()
        background.fill()
        (text as NSString).draw(at: point, withAttributes: attributes)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        startPoint = point
        selectionRect = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let startPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        selectionRect = CGRect(
            x: min(startPoint.x, point.x),
            y: min(startPoint.y, point.y),
            width: abs(point.x - startPoint.x),
            height: abs(point.y - startPoint.y)
        )
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let startPoint else { return }
        self.startPoint = nil
        let point = convert(event.locationInWindow, from: nil)
        let rect = CGRect(
            x: min(startPoint.x, point.x),
            y: min(startPoint.y, point.y),
            width: abs(point.x - startPoint.x),
            height: abs(point.y - startPoint.y)
        )
        // A plain click is not a selection; keep the overlay up.
        guard rect.width >= 8, rect.height >= 8 else {
            selectionRect = .zero
            needsDisplay = true
            return
        }
        selectionRect = rect
        onCommit?(rect)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onCancel?()
        } else {
            super.keyDown(with: event)
        }
    }
}
#endif
