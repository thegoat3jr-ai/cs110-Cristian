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

    /// User-facing instructions that get the vision feature working locally.
    func setupMessage(for modelName: String) -> String {
        switch self {
        case .ollamaNotRunning:
            return "I couldn’t reach Ollama, which runs the local vision model. Install Ollama from ollama.com (or start it with `ollama serve` in Terminal), then run `ollama pull \(modelName)` and try again. Everything stays on this Mac — no cloud service or API key is involved."
        case .visionModelMissing(let missing):
            return "Ollama is running, but the vision model `\(missing)` hasn’t been downloaded yet. In Terminal, run: `ollama pull \(missing)` — then try again. For higher-quality answers on Macs with more RAM, use llava instead: `ollama pull llava`, then switch the vision model in Jarvis. Everything stays on this Mac."
        }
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
#endif
