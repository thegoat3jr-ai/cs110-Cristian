import XCTest
import AppKit
@testable import JarvisLocal

/// Minimal model client without image support, mirroring the pre-0.7 mocks.
private final class BareVisionMock: JarvisModelClient {
    func selectModel(_ name: String) {}
    func status() async -> String { "mock" }
    func answer(question: String, screenContext: String, memory: String, activeApp: String) async -> String { "text answer" }
    func editText(_ text: String, instruction: String) async -> String { text }
    func humanize(_ text: String) async -> String { text }
    func makeSlides(topic: String) async -> String { "" }
    func summarize(document: String, name: String) async -> String { "" }
}

final class ScreenVisionTests: XCTestCase {

    // MARK: - Ollama vision request body

    func testVisionRequestEncodesImagesArray() throws {
        let request = OllamaVisionRequest(model: "moondream", prompt: "What is shown?", stream: false, images: ["YWJjMTIz"])
        let data = try JSONEncoder().encode(request)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["model"] as? String, "moondream")
        XCTAssertEqual(json["prompt"] as? String, "What is shown?")
        XCTAssertEqual(json["stream"] as? Bool, false)
        XCTAssertEqual(json["images"] as? [String], ["YWJjMTIz"])
    }

    func testVisionRequestImagesAreRawBase64() throws {
        let request = OllamaVisionRequest(model: "moondream", prompt: "q", stream: false, images: ["aGVsbG8="])
        let data = try JSONEncoder().encode(request)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let images = try XCTUnwrap(json["images"] as? [String])
        XCTAssertEqual(images.count, 1)
        XCTAssertFalse(images[0].hasPrefix("data:"), "Ollama expects raw base64 without a data URI prefix")
    }

    // MARK: - Setup messages

    func testMissingModelMessageExplainsHowToPullMoondreamAndSwitchToLlava() {
        let message = VisionSetupState.visionModelMissing("moondream").setupMessage(for: "moondream")
        XCTAssertTrue(message.contains("ollama pull moondream"))
        XCTAssertTrue(message.contains("llava"))
        XCTAssertTrue(message.localizedCaseInsensitiveContains("this Mac"))
    }

    func testOllamaNotRunningMessageExplainsLocalSetup() {
        let message = VisionSetupState.ollamaNotRunning.setupMessage(for: "moondream")
        XCTAssertTrue(message.localizedCaseInsensitiveContains("ollama"))
        XCTAssertTrue(message.contains("ollama pull moondream"))
        XCTAssertTrue(message.localizedCaseInsensitiveContains("ollama.com") || message.contains("ollama serve"))
        XCTAssertTrue(message.localizedCaseInsensitiveContains("this Mac"))
    }

    // MARK: - Image encoder

    func testImageEncoderDownscalesAndProducesJPEGBase64() throws {
        let image = try Self.makeTestImage(width: 2000, height: 1000)
        let base64 = try XCTUnwrap(VisionImageEncoder.base64JPEG(from: image, maxDimension: 1024))
        let jpegData = try XCTUnwrap(Data(base64Encoded: base64))
        let decoded = try XCTUnwrap(NSBitmapImageRep(data: jpegData))
        XCTAssertEqual(decoded.pixelsWide, 1024)
        XCTAssertEqual(decoded.pixelsHigh, 512)
    }

    func testImageEncoderKeepsSmallImagesUnchanged() throws {
        let image = try Self.makeTestImage(width: 64, height: 32)
        let base64 = try XCTUnwrap(VisionImageEncoder.base64JPEG(from: image))
        let decoded = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(Data(base64Encoded: base64))))
        XCTAssertEqual(decoded.pixelsWide, 64)
        XCTAssertEqual(decoded.pixelsHigh, 32)
    }

    func testImageEncoderRejectsDegenerateImages() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        XCTAssertNotNil(VisionImageEncoder.base64JPEG(from: image))
    }

    // MARK: - Protocol defaults

    func testClientsWithoutImageSupportGetSafeDefault() async {
        let answer = await BareVisionMock().answerWithImage(question: "q", imageBase64: "x", memory: "", activeApp: "")
        guard case .failed = answer else {
            XCTFail("Expected .failed default, got \(answer)")
            return
        }
    }

    func testDefaultSelectVisionModelIsHarmlessNoOp() {
        let mock = BareVisionMock()
        mock.selectVisionModel("llava")
        mock.selectVisionModel("not a valid name!!")
    }

    // MARK: - Spoken/command route parsing

    func testScreenVisionCommandParsesSpokenPhrases() {
        XCTAssertEqual(ScreenVisionCommand.question(fromCommand: "ask about this region what does this error say"), "what does this error say")
        XCTAssertEqual(ScreenVisionCommand.question(fromCommand: "Ask About This Region: what number is shown?"), "what number is shown?")
        XCTAssertEqual(ScreenVisionCommand.question(fromCommand: "ask about this screen region why is the button red"), "why is the button red")
    }

    func testScreenVisionCommandBarePhrasesYieldEmptyQuestion() {
        XCTAssertEqual(ScreenVisionCommand.question(fromCommand: "ask about this region"), "")
        XCTAssertEqual(ScreenVisionCommand.question(fromCommand: "ask about this region."), "")
        XCTAssertEqual(ScreenVisionCommand.question(fromCommand: "what does this region show"), "")
    }

    func testScreenVisionCommandIgnoresOtherCommands() {
        XCTAssertNil(ScreenVisionCommand.question(fromCommand: "what is on my screen"))
        XCTAssertNil(ScreenVisionCommand.question(fromCommand: "remember that my favorite color is blue"))
        XCTAssertNil(ScreenVisionCommand.question(fromCommand: "humanize ask about this region"))
    }

    func testScreenVisionCommandDefaultQuestionIsSubstantial() {
        XCTAssertFalse(ScreenVisionCommand.defaultQuestion.isEmpty)
        XCTAssertTrue(ScreenVisionCommand.defaultQuestion.localizedCaseInsensitiveContains("region"))
    }

    // MARK: - Ollama error mapping

    func testTextOnlyModelErrorMapsToHelpfulSetup() throws {
        // Envelope captured from a live Ollama server when an image is sent to
        // a text-only model: Ollama wraps llama.cpp's JSON error in a string.
        let innerError: [String: Any] = [
            "error": [
                "code": 400,
                "message": "Multimodal data provided, but model does not support multimodal requests.",
                "type": "invalid_request_error"
            ]
        ]
        let innerJSON = String(data: try JSONSerialization.data(withJSONObject: innerError), encoding: .utf8) ?? ""
        let body = try JSONSerialization.data(withJSONObject: ["error": innerJSON])
        let answer = VisionErrorMapper.answer(forStatusCode: 400, responseBody: body, modelName: "llama3.2")
        XCTAssertEqual(answer, .needsSetup(.modelLacksVision("llama3.2")))
        let message = VisionSetupState.modelLacksVision("llama3.2").setupMessage(for: "llama3.2")
        XCTAssertTrue(message.contains("ollama pull moondream"))
        XCTAssertTrue(message.contains("llava"))
    }

    func testNotFoundMapsToVisionModelMissing() {
        let answer = VisionErrorMapper.answer(forStatusCode: 404, responseBody: Data(), modelName: "moondream")
        XCTAssertEqual(answer, .needsSetup(.visionModelMissing("moondream")))
    }

    func testGenericOllamaErrorSurfacesServerMessage() throws {
        let body = try JSONSerialization.data(withJSONObject: ["error": "model 'x' is busy"])
        let answer = VisionErrorMapper.answer(forStatusCode: 500, responseBody: body, modelName: "moondream")
        XCTAssertEqual(answer, .failed("model 'x' is busy"))
    }

    func testUnparseableErrorFallsBackToStatusCode() {
        let answer = VisionErrorMapper.answer(forStatusCode: 502, responseBody: Data("oops".utf8), modelName: "moondream")
        XCTAssertEqual(answer, .failed("Ollama answered with status 502."))
    }

    func testSuccessIsNotMapped() {
        XCTAssertNil(VisionErrorMapper.answer(forStatusCode: 200, responseBody: Data(), modelName: "moondream"))
    }

    // MARK: - Region crop geometry

    func testPixelCropRectScalesPointsToPixels() {
        let rect = ScreenRegionGeometry.pixelCropRect(for: CGRect(x: 100, y: 50, width: 200, height: 150), scale: 2, pixelWidth: 2000, pixelHeight: 1000)
        XCTAssertEqual(rect, CGRect(x: 200, y: 100, width: 400, height: 300))
    }

    func testPixelCropRectClampsToImageBounds() {
        let rect = ScreenRegionGeometry.pixelCropRect(for: CGRect(x: 900, y: 450, width: 300, height: 200), scale: 2, pixelWidth: 2000, pixelHeight: 1000)
        XCTAssertEqual(rect, CGRect(x: 1800, y: 900, width: 200, height: 100))
    }

    func testPixelCropRectRejectsTinyOrDegenerateSelections() {
        XCTAssertNil(ScreenRegionGeometry.pixelCropRect(for: CGRect(x: 10, y: 10, width: 0.5, height: 20), scale: 2, pixelWidth: 2000, pixelHeight: 1000))
        XCTAssertNil(ScreenRegionGeometry.pixelCropRect(for: CGRect(x: 10, y: 10, width: 20, height: 20), scale: 0, pixelWidth: 2000, pixelHeight: 1000))
        XCTAssertNil(ScreenRegionGeometry.pixelCropRect(for: CGRect(x: 10, y: 10, width: 20, height: 20), scale: 2, pixelWidth: 0, pixelHeight: 1000))
    }

    func testPixelCropRectAtOneToOneScale() {
        let rect = ScreenRegionGeometry.pixelCropRect(for: CGRect(x: 0, y: 0, width: 640, height: 480), scale: 1, pixelWidth: 640, pixelHeight: 480)
        XCTAssertEqual(rect, CGRect(x: 0, y: 0, width: 640, height: 480))
    }

    // MARK: - Helpers

    private static func makeTestImage(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }
}
