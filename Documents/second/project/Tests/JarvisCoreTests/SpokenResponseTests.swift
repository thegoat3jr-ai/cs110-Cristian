#if DMG_BUILD || SWIFT_PACKAGE
import XCTest
@testable import JarvisLocal

private final class SpokenResponseMockModel: JarvisModelClient {
    func selectModel(_ name: String) {}
    func status() async -> String { "Spoken response test model ready" }
    func answer(question: String, screenContext: String, memory: String, activeApp: String) async -> String { "Test reply" }
    func editText(_ text: String, instruction: String) async -> String { text }
    func humanize(_ text: String) async -> String { text }
    func makeSlides(topic: String) async -> String { topic }
    func summarize(document: String, name: String) async -> String { document }
}

private actor MockKokoroSynthesizer: KokoroSpeechSynthesizing {
    private let shouldFail: Bool
    private var requests: [(text: String, voice: String)] = []

    init(shouldFail: Bool) {
        self.shouldFail = shouldFail
    }

    func synthesize(text: String, voice: String) async throws -> [Float] {
        requests.append((text, voice))
        if shouldFail { throw KokoroTTSError.modelNotInstalled }
        return [0, 0.25, -0.25]
    }

    func requestCount() -> Int { requests.count }
    func lastRequest() -> (text: String, voice: String)? { requests.last }
}

@MainActor
final class SpokenResponseTests: XCTestCase {
    private let settingsKeys = [
        SpokenResponsePreferenceKey.repliesEnabled,
        SpokenResponsePreferenceKey.kokoroEnabled,
        SpokenResponsePreferenceKey.legacyKokoroAddress,
        SpokenResponsePreferenceKey.kokoroVoice,
        "jarvis.local.skills.v1",
        "jarvis.local.agent-skills.migrated.v1",
        "jarvis.local.messages.v1"
    ]
    private var originalSettings: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        originalSettings = Dictionary(uniqueKeysWithValues: settingsKeys.compactMap { key in
            defaults.object(forKey: key).map { (key, $0) }
        })
        settingsKeys.forEach { defaults.removeObject(forKey: $0) }
    }

    override func tearDown() {
        let defaults = UserDefaults.standard
        settingsKeys.forEach { defaults.removeObject(forKey: $0) }
        originalSettings.forEach { defaults.set($1, forKey: $0) }
        originalSettings.removeAll()
        super.tearDown()
    }

    func testSpokenRepliesAreOffByDefaultAndPersistAcrossStores() {
        let first = AssistantStore(model: SpokenResponseMockModel())
        XCTAssertFalse(first.spokenRepliesEnabled)
        first.toggleSpokenReplies()
        XCTAssertTrue(first.spokenRepliesEnabled)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: SpokenResponsePreferenceKey.repliesEnabled))

        let recreated = AssistantStore(model: SpokenResponseMockModel())
        XCTAssertTrue(recreated.spokenRepliesEnabled)
        recreated.toggleSpokenReplies()
        XCTAssertFalse(recreated.spokenRepliesEnabled)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: SpokenResponsePreferenceKey.repliesEnabled))
    }

    func testVoiceChoicesAreLimitedToBundledPickerVoices() {
        XCTAssertTrue(KokoroTTSConfiguration.isValidVoice("af_heart"))
        XCTAssertTrue(KokoroTTSConfiguration.isValidVoice("bf_emma"))
        XCTAssertFalse(KokoroTTSConfiguration.isValidVoice(""))
        XCTAssertFalse(KokoroTTSConfiguration.isValidVoice("voice id"))
        XCTAssertFalse(KokoroTTSConfiguration.isValidVoice("../voice"))
        XCTAssertFalse(KokoroTTSConfiguration.isValidVoice("ff_siwis"), "French voices require attribution not shipped with this picker")
        XCTAssertFalse(KokoroTTSConfiguration.isValidVoice("jf_nezumi"), "Japanese voices require attribution not shipped with this picker")
    }

    func testModelDownloadsArePinnedAndExplicitlyOptional() {
        XCTAssertEqual(KokoroTTSConfiguration.assets.count, 3)
        XCTAssertTrue(KokoroTTSConfiguration.assets.allSatisfy { $0.downloadURL.scheme == "https" })
        XCTAssertTrue(KokoroTTSConfiguration.assets.allSatisfy { $0.sha256.count == 64 })
        XCTAssertGreaterThan(KokoroTTSConfiguration.totalDownloadBytes, 190_000_000)
        XCTAssertTrue(KokoroTTSConfiguration.formattedDownloadSize.contains("MiB"))
    }

    func testPhonemizerInputRepeatsCharactersAndPadsToModelShape() {
        let encoded = KokoroPhonemeCodec.encodeInputWord("Ab")
        XCTAssertEqual(encoded.count, 64)
        XCTAssertEqual(Array(encoded.prefix(8)), [1, 29, 29, 29, 4, 4, 4, 2])
        XCTAssertTrue(encoded.dropFirst(8).allSatisfy { $0 == 0 })
        XCTAssertEqual(KokoroPhonemeCodec.encodeInputWord(String(repeating: "a", count: 20)).count, 64)
    }

    func testPhonemizerCTCDecodeCollapsesRepeatsAndStopsAtEndToken() {
        XCTAssertEqual(KokoroPhonemeCodec.decodeCTC([1, 3, 3, 0, 3, 2, 4]), "aa")
        XCTAssertEqual(KokoroPhonemeCodec.phonemeIDs("a b."), [43, 16, 44, 4])
    }

    func testNumberExpansionHandlesIntegersAndDecimalsWithoutLocaleDependence() {
        XCTAssertEqual(KokoroTTSConfiguration.numberWords("0"), ["zero"])
        XCTAssertEqual(KokoroTTSConfiguration.numberWords("21"), ["twenty", "one"])
        XCTAssertEqual(KokoroTTSConfiguration.numberWords("1000"), ["one", "thousand"])
        XCTAssertEqual(KokoroTTSConfiguration.numberWords("2.5"), ["two", "point", "five"])
    }

    func testVoiceStyleReadsOnlySupportedFloat32NumpyShapes() throws {
        let style = try KokoroVoiceStyle(numpyData: makeNumpyFloat32(shape: [2, 256]))
        XCTAssertEqual(style.rowCount, 2)
        XCTAssertEqual(try style.styleData(forTokenCount: 2).length, 256 * MemoryLayout<Float>.size)
        XCTAssertEqual(try style.styleData(forTokenCount: 510).length, 256 * MemoryLayout<Float>.size)

        XCTAssertThrowsError(try KokoroVoiceStyle(numpyData: makeNumpyFloat32(shape: [2, 256], dtype: ">f4")))
        XCTAssertThrowsError(try KokoroVoiceStyle(numpyData: makeNumpyFloat32(shape: [2, 128])))
    }

    func testAudioOutputIsMonoTwentyFourKilohertzPCMWave() throws {
        let wave = try KokoroAudioFile.waveData(from: [0, 0.25, -0.25])
        XCTAssertEqual(wave.count, 44 + 3 * MemoryLayout<Int16>.size)
        XCTAssertEqual(wave.prefix(4), Data("RIFF".utf8))
        XCTAssertEqual(wave.subdata(in: 8..<12), Data("WAVE".utf8))
        XCTAssertEqual(wave.subdata(in: 36..<40), Data("data".utf8))
        XCTAssertThrowsError(try KokoroAudioFile.waveData(from: []))
    }

    func testBuiltInSpeechDoesNotCallKokoro() async {
        let runtime = MockKokoroSynthesizer(shouldFail: false)
        var fallbackText: String?
        var fallbackVoice: String?
        let engine = DMGSpokenResponseEngine(kokoroRuntime: runtime) { text, voice in
            fallbackText = text
            fallbackVoice = voice
        }

        engine.speak(
            "Offline response",
            useKokoro: false,
            voiceIdentifier: "test.voice"
        )

        XCTAssertEqual(fallbackText, "Offline response")
        XCTAssertEqual(fallbackVoice, "test.voice")
        let requestCount = await runtime.requestCount()
        XCTAssertEqual(requestCount, 0)
        engine.stop()
    }

    func testUnavailableKokoroFallsBackToBuiltInSpeech() async {
        let runtime = MockKokoroSynthesizer(shouldFail: true)
        let fallback = expectation(description: "built-in speech fallback invoked")
        var fallbackText: String?
        var fallbackVoice: String?
        let engine = DMGSpokenResponseEngine(kokoroRuntime: runtime) { text, voice in
            fallbackText = text
            fallbackVoice = voice
            fallback.fulfill()
        }

        engine.speak(
            "Use the offline voice when Kokoro is unavailable.",
            useKokoro: true,
            voice: "bf_emma",
            voiceIdentifier: "test.voice"
        )

        await fulfillment(of: [fallback], timeout: 2)
        XCTAssertEqual(fallbackText, "Use the offline voice when Kokoro is unavailable.")
        XCTAssertEqual(fallbackVoice, "test.voice")
        let requestCount = await runtime.requestCount()
        let lastRequest = await runtime.lastRequest()
        XCTAssertEqual(requestCount, 1)
        XCTAssertEqual(lastRequest?.voice, "bf_emma")
        engine.stop()
    }

    func testUnsupportedVoiceFallsBackWithoutCallingKokoro() async {
        let runtime = MockKokoroSynthesizer(shouldFail: false)
        let fallback = expectation(description: "unsupported voice uses system speech")
        let engine = DMGSpokenResponseEngine(kokoroRuntime: runtime) { _, _ in fallback.fulfill() }

        engine.speak("Use the built-in voice.", useKokoro: true, voice: "ff_siwis", voiceIdentifier: nil)

        await fulfillment(of: [fallback], timeout: 1)
        let requestCount = await runtime.requestCount()
        XCTAssertEqual(requestCount, 0)
        engine.stop()
    }

    private func makeNumpyFloat32(shape: [Int], dtype: String = "<f4") -> Data {
        let dimensions = shape.map(String.init).joined(separator: ", ")
        let tuple = shape.count == 1 ? "(\(dimensions),)" : "(\(dimensions))"
        var header = "{'descr': '\(dtype)', 'fortran_order': False, 'shape': \(tuple), }"
        let padding = (16 - ((10 + header.utf8.count + 1) % 16)) % 16
        header += String(repeating: " ", count: padding) + "\n"
        let headerData = Data(header.utf8)

        var result = Data([0x93, 0x4e, 0x55, 0x4d, 0x50, 0x59, 1, 0])
        let headerLength = UInt16(headerData.count).littleEndian
        withUnsafeBytes(of: headerLength) { result.append(contentsOf: $0) }
        result.append(headerData)
        let elementCount = shape.reduce(1, *)
        for index in 0..<elementCount {
            var bits = Float(index).bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { result.append(contentsOf: $0) }
        }
        return result
    }
}
#endif
