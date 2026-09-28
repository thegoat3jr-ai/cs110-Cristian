import XCTest
import AppKit
@testable import JarvisLocal

/// Live smoke tests against a real local Ollama on 127.0.0.1:11434.
///
/// Every test skips cleanly when Ollama is not running or the moondream vision
/// model is not pulled, so the suite stays green everywhere. Run
/// `ollama pull moondream` once to enable the full round-trip test.
final class ScreenVisionLiveTests: XCTestCase {

    // MARK: - Live helpers

    private struct LiveTags: Decodable {
        struct Model: Decodable { let name: String }
        let models: [Model]
    }

    private func ollamaModelNames() async -> [String]? {
        guard let url = URL(string: "http://127.0.0.1:11434/api/tags") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(LiveTags.self, from: data).models.map(\.name)
        } catch {
            return nil
        }
    }

    private func liveModelNamesOrSkip() async throws -> [String] {
        guard let names = await ollamaModelNames() else {
            throw XCTSkip("Ollama is not running — start Ollama to run the live vision smoke tests")
        }
        return names
    }

    private func hasModel(_ shortName: String, in names: [String]) -> Bool {
        names.contains { $0 == shortName || $0.hasPrefix(shortName + ":") }
    }

    private func tinyTestImage() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        return try XCTUnwrap(context.makeImage())
    }

    private func tinyImageBase64() throws -> String {
        try XCTUnwrap(VisionImageEncoder.base64JPEG(from: tinyTestImage()))
    }

    // MARK: - Live: helpful setup message when the vision model is not pulled

    func testMissingVisionModelOnLiveOllamaProducesSetupMessage() async throws {
        _ = try await liveModelNamesOrSkip()
        let client = LocalModelClient()
        client.selectVisionModel("smoke-test-model-that-does-not-exist")
        let answer = await client.answerWithImage(
            question: "What is shown?",
            imageBase64: try tinyImageBase64(),
            memory: "",
            activeApp: "Finder"
        )
        guard case .needsSetup(let state) = answer else {
            XCTFail("Expected .needsSetup for a model that was never pulled, got \(answer)")
            return
        }
        XCTAssertEqual(state, .visionModelMissing("smoke-test-model-that-does-not-exist"))
        XCTAssertTrue(state.setupMessage(for: "smoke-test-model-that-does-not-exist").contains("ollama pull smoke-test-model-that-does-not-exist"))
    }

    func testDefaultMoondreamMissingOnLiveOllamaShowsPullInstructions() async throws {
        let names = try await liveModelNamesOrSkip()
        guard !hasModel("moondream", in: names) else {
            throw XCTSkip("moondream is installed — this test covers the not-pulled state")
        }
        let client = LocalModelClient()
        let answer = await client.answerWithImage(
            question: "What is shown?",
            imageBase64: try tinyImageBase64(),
            memory: "",
            activeApp: "Finder"
        )
        guard case .needsSetup(.visionModelMissing(let missing)) = answer else {
            XCTFail("Expected .needsSetup(.visionModelMissing(\"moondream\")), got \(answer)")
            return
        }
        XCTAssertEqual(missing, "moondream")
    }

    // MARK: - Live: text-only model rejects images helpfully

    func testTextOnlyModelImageRequestOnLiveOllamaMapsToSetupMessage() async throws {
        let names = try await liveModelNamesOrSkip()
        guard let textOnly = names.first(where: { $0.hasPrefix("llama3.2") }) else {
            throw XCTSkip("No known text-only model installed to probe with")
        }
        let client = LocalModelClient()
        client.selectVisionModel(textOnly)
        let answer = await client.answerWithImage(
            question: "What is shown?",
            imageBase64: try tinyImageBase64(),
            memory: "",
            activeApp: "Finder"
        )
        print("LIVE-TEXTONLY-ANSWER: \(answer)")
        guard case .needsSetup(.modelLacksVision) = answer else {
            XCTFail("Expected .needsSetup(.modelLacksVision) for a text-only model, got \(answer)")
            return
        }
    }

    // MARK: - Live: full round trip through LocalModelClient with moondream

    func testMoondreamRoundTripOnSyntheticImage() async throws {
        let names = try await liveModelNamesOrSkip()
        guard hasModel("moondream", in: names) else {
            throw XCTSkip("moondream is not pulled — run `ollama pull moondream` to enable this smoke test")
        }
        let image = try Self.drawTestCard()
        guard let base64 = VisionImageEncoder.base64JPEG(from: image) else {
            XCTFail("Image encoder returned nil for a valid test card")
            return
        }
        let client = LocalModelClient()
        let answer = await client.answerWithImage(
            question: "What single digit is drawn in large type in this image? Reply with just the digit.",
            imageBase64: base64,
            memory: "",
            activeApp: "Finder"
        )
        print("LIVE-VISION-ANSWER: \(answer)")
        guard case .reply(let text) = answer else {
            XCTFail("Expected a live .reply from moondream, got \(answer)")
            return
        }
        XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        // Recognition accuracy is intentionally not asserted — the smoke test
        // proves the request/response plumbing; the answer is printed above.
    }

    // MARK: - Helpers

    /// Renders a 512×512 white card with a huge "7" and the word JARVIS.
    private static func drawTestCard() throws -> CGImage {
        let size = NSSize(width: 512, height: 512)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let digitAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 260, weight: .bold),
            .foregroundColor: NSColor.black
        ]
        ("7" as NSString).draw(at: NSPoint(x: 215, y: 140), withAttributes: digitAttributes)
        let wordAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 56, weight: .semibold),
            .foregroundColor: NSColor.black
        ]
        ("JARVIS" as NSString).draw(at: NSPoint(x: 110, y: 50), withAttributes: wordAttributes)
        image.unlockFocus()
        var rect = NSRect(origin: .zero, size: size)
        return try XCTUnwrap(image.cgImage(forProposedRect: &rect, context: nil, hints: nil))
    }
}
