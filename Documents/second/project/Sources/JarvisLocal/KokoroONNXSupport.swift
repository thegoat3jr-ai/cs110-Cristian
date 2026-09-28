// Native, optional Kokoro ONNX runtime. Weights are installed only after an
// explicit user request and remain under Application Support (never bundled).
#if DMG_BUILD || SWIFT_PACKAGE
import Foundation
import AVFoundation
import CryptoKit
import OnnxRuntimeBindings
import ZIPFoundation

struct KokoroVoiceChoice: Identifiable, Equatable {
    let id: String
    let name: String
}

struct KokoroModelAsset: Equatable, Sendable {
    let filename: String
    let downloadURL: URL
    let byteCount: Int64
    let sha256: String
}

enum KokoroTTSConfiguration {
    static let defaultVoice = "af_heart"
    static let maximumTextCharacters = 1_200
    static let maximumPhonemeTokens = 510
    static let sampleRate = 24_000
    static let styleDimension = 256
    static let maximumOutputSamples = sampleRate * 180

    // SHA-256 and exact size correspond to the pinned upstream releases.
    static let modelAsset = KokoroModelAsset(
        filename: "kokoro-v1.0.int8.onnx",
        downloadURL: URL(string: "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/kokoro-v1.0.int8.onnx")!,
        byteCount: 114_119_327,
        sha256: "ae315a79b623f244700e4afb9246c46a26066782e049ba174bf3ba433970ee9c"
    )
    static let voicesAsset = KokoroModelAsset(
        filename: "voices-v1.0.bin",
        downloadURL: URL(string: "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/voices-v1.0.bin")!,
        byteCount: 28_214_398,
        sha256: "bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d"
    )
    static let phonemizerAsset = KokoroModelAsset(
        filename: "open-phonemizer-en-us.onnx",
        downloadURL: URL(string: "https://huggingface.co/lookbe/open-phonemizer-onnx/resolve/71262299d0e032dac5fe4b9066895d12866f78ce/model.onnx")!,
        byteCount: 61_553_088,
        sha256: "62d45a3e86e6cb111af7119a26625a2a35f979a19b7e8a7a8125ba9aaf00ad23"
    )
    static let assets = [modelAsset, voicesAsset, phonemizerAsset]
    static let totalDownloadBytes = assets.reduce(Int64(0)) { $0 + $1.byteCount }
    static let formattedDownloadSize = "\(Int((Double(totalDownloadBytes) / 1_048_576).rounded())) MiB"

    // Kokoro's v1.0 voice archive includes all these English voices. We omit
    // voices trained on CC-BY French/Japanese source audio from the picker.
    static let voices: [KokoroVoiceChoice] = [
        .init(id: "af_heart", name: "Heart (American, feminine)"),
        .init(id: "af_alloy", name: "Alloy (American, feminine)"),
        .init(id: "af_aoede", name: "Aoede (American, feminine)"),
        .init(id: "af_bella", name: "Bella (American, feminine)"),
        .init(id: "af_jessica", name: "Jessica (American, feminine)"),
        .init(id: "af_kore", name: "Kore (American, feminine)"),
        .init(id: "af_nicole", name: "Nicole (American, feminine)"),
        .init(id: "af_nova", name: "Nova (American, feminine)"),
        .init(id: "af_river", name: "River (American, feminine)"),
        .init(id: "af_sarah", name: "Sarah (American, feminine)"),
        .init(id: "af_sky", name: "Sky (American, feminine)"),
        .init(id: "am_adam", name: "Adam (American, masculine)"),
        .init(id: "am_echo", name: "Echo (American, masculine)"),
        .init(id: "am_eric", name: "Eric (American, masculine)"),
        .init(id: "am_fenrir", name: "Fenrir (American, masculine)"),
        .init(id: "am_liam", name: "Liam (American, masculine)"),
        .init(id: "am_michael", name: "Michael (American, masculine)"),
        .init(id: "am_onyx", name: "Onyx (American, masculine)"),
        .init(id: "am_puck", name: "Puck (American, masculine)"),
        .init(id: "am_santa", name: "Santa (American, masculine)"),
        .init(id: "bf_emma", name: "Emma (British, feminine)"),
        .init(id: "bf_isabella", name: "Isabella (British, feminine)"),
        .init(id: "bf_lily", name: "Lily (British, feminine)"),
        .init(id: "bm_daniel", name: "Daniel (British, masculine)"),
        .init(id: "bm_fable", name: "Fable (British, masculine)"),
        .init(id: "bm_george", name: "George (British, masculine)"),
        .init(id: "bm_lewis", name: "Lewis (British, masculine)")
    ]

    static func isValidVoice(_ voice: String) -> Bool {
        voices.contains { $0.id == voice }
    }

    static func isWordBoundaryToken(_ token: Int64) -> Bool { token == 16 }
    static func isSentenceEndToken(_ token: Int64) -> Bool { [4, 5, 6, 10].contains(token) }
    static func isClauseEndToken(_ token: Int64) -> Bool { [1, 2, 3].contains(token) }

    static func numberWords(_ value: String) -> [String] {
        let small = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
        let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
        let scales = ["", "thousand", "million", "billion", "trillion"]
        func underThousand(_ number: Int) -> [String] {
            var remainder = number
            var words: [String] = []
            if remainder >= 100 {
                words += [small[remainder / 100], "hundred"]
                remainder %= 100
            }
            if remainder >= 20 {
                words.append(tens[remainder / 10])
                if remainder % 10 != 0 { words.append(small[remainder % 10]) }
            } else if remainder > 0 || words.isEmpty {
                words.append(small[remainder])
            }
            return words
        }
        func integerWords(_ digits: String) -> [String]? {
            let normalizedDigits = digits.filter(\.isNumber)
            guard !normalizedDigits.isEmpty,
                  let number = UInt64(normalizedDigits),
                  number <= 999_999_999_999_999 else { return nil }
            if number == 0 { return ["zero"] }
            var rest = number
            var groups: [Int] = []
            while rest > 0 {
                groups.append(Int(rest % 1_000))
                rest /= 1_000
            }
            var words: [String] = []
            for index in groups.indices.reversed() where groups[index] > 0 {
                words += underThousand(groups[index])
                if index > 0 { words.append(scales[index]) }
            }
            return words
        }
        let normalizedValue = value.replacingOccurrences(of: ",", with: "")
        let parts = normalizedValue.split(separator: ".", omittingEmptySubsequences: false)
        let integer = String(parts.first ?? "0")
        guard var words = integerWords(integer) else {
            return normalizedValue.filter(\.isNumber).map { digit in
                guard let index = Int(String(digit)), small.indices.contains(index) else { return "zero" }
                return small[index]
            }
        }
        if parts.count > 1 {
            words.append("point")
            for digit in parts[1] {
                if let number = Int(String(digit)), small.indices.contains(number) { words.append(small[number]) }
            }
        }
        return words
    }

    static func applicationSupportDirectory(fileManager: FileManager = .default) throws -> URL {
        guard let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw KokoroTTSError.storageUnavailable
        }
        return base.appendingPathComponent("JarvisLocal/Kokoro", isDirectory: true)
    }
}

enum KokoroTTSError: LocalizedError, Equatable {
    case storageUnavailable
    case downloadFailed(String)
    case invalidDownload
    case integrityCheckFailed(String)
    case modelNotInstalled
    case invalidModel(String)
    case invalidText
    case invalidVoice
    case inferenceFailed(String)
    case audioPlaybackFailed

    var errorDescription: String? {
        switch self {
        case .storageUnavailable:
            return "Jarvis could not locate its local Application Support folder."
        case .downloadFailed(let detail):
            return "The Kokoro model download failed: \(detail)"
        case .invalidDownload:
            return "A Kokoro model download returned an unexpected response or size."
        case .integrityCheckFailed(let name):
            return "The downloaded \(name) file failed its SHA-256 integrity check. Please try downloading it again."
        case .modelNotInstalled:
            return "Download the optional Kokoro models in Settings before using the Kokoro voice."
        case .invalidModel(let detail):
            return "The local Kokoro model files are not valid: \(detail)"
        case .invalidText:
            return "There is no supported English text to synthesize."
        case .invalidVoice:
            return "Choose a supported English Kokoro voice."
        case .inferenceFailed(let detail):
            return "Kokoro could not synthesize this response: \(detail)"
        case .audioPlaybackFailed:
            return "macOS could not play the Kokoro audio output."
        }
    }
}

struct KokoroInstalledAssets: Equatable, Sendable {
    let modelURL: URL
    let voicesURL: URL
    let phonemizerURL: URL
}

/// Downloads only the pinned weights after explicit user intent. Bytes stream
/// to a temporary file, and the asset is moved into place only after size/hash.
final class KokoroAssetStore: @unchecked Sendable {
    static let shared = KokoroAssetStore()

    private let rootURL: URL
    private let fileManager: FileManager
    private let session: URLSession

    init(rootURL: URL? = nil, fileManager: FileManager = .default, session: URLSession = .shared) {
        self.rootURL = rootURL ?? (try? KokoroTTSConfiguration.applicationSupportDirectory(fileManager: fileManager))
            ?? fileManager.temporaryDirectory.appendingPathComponent("JarvisLocal/Kokoro", isDirectory: true)
        self.fileManager = fileManager
        self.session = session
    }

    var directoryURL: URL { rootURL }

    func hasInstalledAssets() -> Bool {
        KokoroTTSConfiguration.assets.allSatisfy { asset in
            let url = rootURL.appendingPathComponent(asset.filename)
            guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
                  let size = attributes[.size] as? NSNumber else { return false }
            return size.int64Value == asset.byteCount
        }
    }

    func install(progress: @escaping @Sendable (Double, String) -> Void) async throws {
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        for (index, asset) in KokoroTTSConfiguration.assets.enumerated() {
            try Task.checkCancellation()
            let destination = rootURL.appendingPathComponent(asset.filename)
            let verified: Bool
            do {
                verified = try Self.isVerified(asset, at: destination, fileManager: fileManager)
            } catch KokoroTTSError.integrityCheckFailed {
                // A same-sized but corrupted local file must be replaceable by
                // the explicit installer rather than permanently blocking it.
                verified = false
            }
            if verified {
                progress(Double(index + 1) / Double(KokoroTTSConfiguration.assets.count), "Verified \(asset.filename).")
                continue
            }
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            let temporary = rootURL.appendingPathComponent(".\(asset.filename).download-\(UUID().uuidString)")
            defer { try? fileManager.removeItem(at: temporary) }
            let completedBefore = KokoroTTSConfiguration.assets.prefix(index).reduce(Int64(0)) { $0 + $1.byteCount }
            let request = URLRequest(url: asset.downloadURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120)
            do {
                let (bytes, response) = try await session.bytes(for: request)
                guard let http = response as? HTTPURLResponse,
                      http.statusCode == 200,
                      response.url?.scheme?.lowercased() == "https",
                      let finalHost = response.url?.host?.lowercased(),
                      Self.allowedRedirectHosts.contains(finalHost) else {
                    throw KokoroTTSError.invalidDownload
                }
                if response.expectedContentLength > 0, response.expectedContentLength != asset.byteCount {
                    throw KokoroTTSError.invalidDownload
                }
                guard fileManager.createFile(atPath: temporary.path, contents: nil) else {
                    throw KokoroTTSError.storageUnavailable
                }
                let handle = try FileHandle(forWritingTo: temporary)
                defer { try? handle.close() }
                var hasher = SHA256()
                var pending = Data()
                pending.reserveCapacity(128 * 1024)
                var received: Int64 = 0
                var lastProgressAt = Date.distantPast

                for try await byte in bytes {
                    try Task.checkCancellation()
                    guard received < asset.byteCount else { throw KokoroTTSError.invalidDownload }
                    pending.append(byte)
                    received += 1
                    if pending.count >= 128 * 1024 {
                        try handle.write(contentsOf: pending)
                        hasher.update(data: pending)
                        pending.removeAll(keepingCapacity: true)
                        let now = Date()
                        if now.timeIntervalSince(lastProgressAt) >= 0.12 {
                            let fraction = Double(completedBefore + received) / Double(KokoroTTSConfiguration.totalDownloadBytes)
                            progress(fraction, "Downloading \(asset.filename) (\(index + 1) of \(KokoroTTSConfiguration.assets.count))…")
                            lastProgressAt = now
                        }
                    }
                }
                if !pending.isEmpty {
                    try handle.write(contentsOf: pending)
                    hasher.update(data: pending)
                }
                try handle.synchronize()
                guard received == asset.byteCount else { throw KokoroTTSError.invalidDownload }
                let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
                guard digest == asset.sha256 else { throw KokoroTTSError.integrityCheckFailed(asset.filename) }
                try Task.checkCancellation()
                try fileManager.moveItem(at: temporary, to: destination)
                progress(Double(index + 1) / Double(KokoroTTSConfiguration.assets.count), "Installed \(asset.filename).")
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as KokoroTTSError {
                throw error
            } catch {
                if Task.isCancelled { throw CancellationError() }
                throw KokoroTTSError.downloadFailed(error.localizedDescription)
            }
        }
    }

    func verifiedAssets() throws -> KokoroInstalledAssets {
        let urls = try KokoroTTSConfiguration.assets.map { asset -> URL in
            let url = rootURL.appendingPathComponent(asset.filename)
            guard try Self.isVerified(asset, at: url, fileManager: fileManager) else {
                throw KokoroTTSError.modelNotInstalled
            }
            return url
        }
        return KokoroInstalledAssets(modelURL: urls[0], voicesURL: urls[1], phonemizerURL: urls[2])
    }

    private static let allowedRedirectHosts: Set<String> = [
        "github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com",
        "huggingface.co", "cdn-lfs.huggingface.co", "cas-bridge.xethub.hf.co", "us.aws.cdn.hf.co"
    ]

    private static func isVerified(_ asset: KokoroModelAsset, at url: URL, fileManager: FileManager) throws -> Bool {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber,
              size.int64Value == asset.byteCount else { return false }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let data = try handle.read(upToCount: 256 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            hasher.update(data: data)
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == asset.sha256 else { throw KokoroTTSError.integrityCheckFailed(asset.filename) }
        return true
    }
}

struct KokoroVoiceStyle: Equatable {
    let rowCount: Int
    private let floatBytes: Data

    init(numpyData: Data) throws {
        let parsed = try Self.parseNumpyFloat32(numpyData)
        rowCount = parsed.rows
        floatBytes = parsed.values
    }

    func styleData(forTokenCount tokenCount: Int) throws -> NSMutableData {
        guard tokenCount > 0, rowCount > 0 else { throw KokoroTTSError.invalidVoice }
        let row = min(tokenCount, rowCount) - 1
        let start = row * KokoroTTSConfiguration.styleDimension * MemoryLayout<Float>.size
        let length = KokoroTTSConfiguration.styleDimension * MemoryLayout<Float>.size
        guard start >= 0, start + length <= floatBytes.count else {
            throw KokoroTTSError.invalidModel("voice style row is out of bounds")
        }
        return NSMutableData(data: floatBytes.subdata(in: start..<(start + length)))
    }

    static func loadVoice(_ voice: String, from archiveURL: URL) throws -> KokoroVoiceStyle {
        guard KokoroTTSConfiguration.isValidVoice(voice) else { throw KokoroTTSError.invalidVoice }
        let archive = try Archive(url: archiveURL, accessMode: .read)
        let expectedPath = "\(voice).npy"
        guard let entry = archive[expectedPath], entry.type == .file,
              entry.uncompressedSize <= 600 * 1024, entry.path == expectedPath else {
            throw KokoroTTSError.invalidModel("the selected voice was not found in the voices archive")
        }
        var numpyData = Data()
        numpyData.reserveCapacity(Int(entry.uncompressedSize))
        _ = try archive.extract(entry, bufferSize: 64 * 1024, consumer: { chunk in
            guard chunk.count <= 600 * 1024 - numpyData.count else {
                throw KokoroTTSError.invalidModel("voice archive member exceeded its size limit")
            }
            numpyData.append(chunk)
        })
        return try KokoroVoiceStyle(numpyData: numpyData)
    }

    static func parseNumpyFloat32(_ data: Data) throws -> (rows: Int, values: Data) {
        let signature: [UInt8] = [0x93, 0x4e, 0x55, 0x4d, 0x50, 0x59]
        guard data.count >= 10, Array(data.prefix(6)) == signature,
              (data[6] == 1 || data[6] == 2 || data[6] == 3),
              data[7] == 0 else {
            throw KokoroTTSError.invalidModel("invalid NPY header")
        }
        let headerLength: Int
        let headerStart: Int
        if data[6] == 1 {
            headerLength = Int(data[8]) | (Int(data[9]) << 8)
            headerStart = 10
        } else {
            guard data.count >= 12 else { throw KokoroTTSError.invalidModel("truncated NPY header") }
            headerLength = Int(data[8]) | (Int(data[9]) << 8) | (Int(data[10]) << 16) | (Int(data[11]) << 24)
            headerStart = 12
        }
        guard headerLength > 0, headerLength <= 16 * 1024,
              headerStart + headerLength <= data.count,
              let header = String(data: data[headerStart..<(headerStart + headerLength)], encoding: .ascii),
              header.range(of: #"['\"]descr['\"]\s*:\s*['\"]<f4['\"]"#, options: .regularExpression) != nil,
              header.range(of: #"['\"]fortran_order['\"]\s*:\s*False"#, options: .regularExpression) != nil,
              let shapeRange = header.range(of: #"['\"]shape['\"]\s*:\s*\([^)]*\)"#, options: .regularExpression),
              let openParen = header[shapeRange].firstIndex(of: "("),
              let closeParen = header[shapeRange].lastIndex(of: ")") else {
            throw KokoroTTSError.invalidModel("unsupported voice NPY header")
        }
        let dimensions = header[header.index(after: openParen)..<closeParen]
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard (dimensions.count == 2 || dimensions.count == 3),
              let rows = dimensions.first, (1...510).contains(rows),
              dimensions.last == KokoroTTSConfiguration.styleDimension,
              dimensions.count == 2 || dimensions[1] == 1 else {
            throw KokoroTTSError.invalidModel("unexpected voice style dimensions")
        }
        let dataOffset = headerStart + headerLength
        let expectedByteCount = rows * KokoroTTSConfiguration.styleDimension * MemoryLayout<Float>.size
        guard data.count - dataOffset == expectedByteCount else {
            throw KokoroTTSError.invalidModel("voice style data length did not match its shape")
        }
        return (rows, data.subdata(in: dataOffset..<data.count))
    }
}

enum KokoroPhonemeCodec {
    static let inputIDs: [Character: Int64] = {
        var result: [Character: Int64] = [:]
        for (index, character) in "abcdefghijklmnopqrstuvwxyz".enumerated() {
            result[character] = Int64(index + 3)
        }
        for (index, character) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() {
            result[character] = Int64(index + 29)
        }
        return result
    }()

    static let phonemeSymbols: [Int: String] = [
        0: "_", 1: "<en_us>", 2: "<end>", 3: "a", 4: "b", 5: "d", 6: "e", 7: "f", 8: "g",
        9: "h", 10: "i", 11: "j", 12: "k", 13: "l", 14: "m", 15: "n", 16: "o", 17: "p",
        18: "r", 19: "s", 20: "t", 21: "u", 22: "v", 23: "w", 24: "x", 25: "y", 26: "z",
        27: "æ", 28: "ç", 29: "ð", 30: "ø", 31: "ŋ", 32: "œ", 33: "ɐ", 34: "ɑ", 35: "ɔ",
        36: "ə", 37: "ɛ", 38: "ɜ", 39: "ɝ", 40: "ɹ", 41: "ɚ", 42: "ɡ", 43: "ɪ", 44: "ʁ",
        45: "ʃ", 46: "ʊ", 47: "ʌ", 48: "ʏ", 49: "ʒ", 50: "ʔ", 51: "ˈ", 52: "ˌ", 53: "ː",
        54: "̃", 55: "̍", 56: "̥", 57: "̩", 58: "̯", 59: "͡", 60: "θ", 61: "'", 62: "ɾ", 63: "ᵻ"
    ]

    static let kokoroVocabulary: [String: Int64] = [
        ";": 1, ":": 2, ",": 3, ".": 4, "!": 5, "?": 6, "—": 9, "…": 10, "\"": 11,
        "(": 12, ")": 13, "“": 14, "”": 15, " ": 16, "̃": 17, "ʣ": 18, "ʥ": 19, "ʦ": 20,
        "ʨ": 21, "ᵝ": 22, "ꭧ": 23, "A": 24, "I": 25, "O": 31, "Q": 33, "S": 35, "T": 36,
        "W": 39, "Y": 41, "ᵊ": 42, "a": 43, "b": 44, "c": 45, "d": 46, "e": 47, "f": 48,
        "h": 50, "i": 51, "j": 52, "k": 53, "l": 54, "m": 55, "n": 56, "o": 57, "p": 58,
        "q": 59, "r": 60, "s": 61, "t": 62, "u": 63, "v": 64, "w": 65, "x": 66, "y": 67,
        "z": 68, "ɑ": 69, "ɐ": 70, "ɒ": 71, "æ": 72, "β": 75, "ɔ": 76, "ɕ": 77, "ç": 78,
        "ɖ": 80, "ð": 81, "ʤ": 82, "ə": 83, "ɚ": 85, "ɛ": 86, "ɜ": 87, "ɟ": 90, "ɡ": 92,
        "ɥ": 99, "ɨ": 101, "ɪ": 102, "ʝ": 103, "ɯ": 110, "ɰ": 111, "ŋ": 112, "ɳ": 113,
        "ɲ": 114, "ɴ": 115, "ø": 116, "ɸ": 118, "θ": 119, "œ": 120, "ɹ": 123, "ɾ": 125,
        "ɻ": 126, "ʁ": 128, "ɽ": 129, "ʂ": 130, "ʃ": 131, "ʈ": 132, "ʧ": 133, "ʊ": 135,
        "ʋ": 136, "ʌ": 138, "ɣ": 139, "ɤ": 140, "χ": 142, "ʎ": 143, "ʒ": 147, "ʔ": 148,
        "ˈ": 156, "ˌ": 157, "ː": 158, "ʰ": 162, "ʲ": 164, "↓": 169, "→": 171, "↗": 172,
        "↘": 173, "ᵻ": 177
    ]

    static func encodeInputWord(_ word: String) -> [Int64] {
        var ids: [Int64] = [1]
        for character in word {
            guard let id = inputIDs[character] else { continue }
            ids.append(contentsOf: [id, id, id])
        }
        ids.append(2)
        if ids.count > 64 { ids = Array(ids.prefix(64)) }
        if ids.count < 64 { ids.append(contentsOf: repeatElement(0, count: 64 - ids.count)) }
        return ids
    }

    static func decodeCTC(_ ids: [Int]) -> String {
        var previous = -1
        var result = ""
        for id in ids {
            if id == previous { continue }
            previous = id
            if id == 0 { continue }
            if id == 2 { break }
            guard let symbol = phonemeSymbols[id], !symbol.hasPrefix("<") else { continue }
            result += symbol
        }
        return result
    }

    static func phonemeIDs(_ phonemes: String) -> [Int64] {
        phonemes.unicodeScalars.compactMap { kokoroVocabulary[String($0)] }
    }
}

protocol KokoroSpeechSynthesizing: Sendable {
    func synthesize(text: String, voice: String) async throws -> [Float]
}

/// One actor owns both local sessions; they're loaded only when first needed.
actor KokoroONNXRuntime: KokoroSpeechSynthesizing {
    private let assetStore: KokoroAssetStore
    private var environment: ORTEnv?
    private var speechSession: ORTSession?
    private var phonemizerSession: ORTSession?
    private var voiceStyles: [String: KokoroVoiceStyle] = [:]
    private var speechTokenInput = ""
    private var speechOutput = ""

    init(assetStore: KokoroAssetStore = .shared) {
        self.assetStore = assetStore
    }

    func synthesize(text: String, voice: String) async throws -> [Float] {
        guard KokoroTTSConfiguration.isValidVoice(voice) else { throw KokoroTTSError.invalidVoice }
        let cleaned = String(text
            .replacingOccurrences(of: "\n", with: ". ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(KokoroTTSConfiguration.maximumTextCharacters))
        guard !cleaned.isEmpty else { throw KokoroTTSError.invalidText }
        try Task.checkCancellation()
        let assets = try assetStore.verifiedAssets()
        try ensureSessions(assets: assets)
        let voiceStyle: KokoroVoiceStyle
        if let cached = voiceStyles[voice] {
            voiceStyle = cached
        } else {
            let loaded = try KokoroVoiceStyle.loadVoice(voice, from: assets.voicesURL)
            voiceStyles[voice] = loaded
            voiceStyle = loaded
        }
        let tokens = try phonemizeTokens(cleaned)
        guard !tokens.isEmpty else { throw KokoroTTSError.invalidText }
        let chunks = Self.chunk(tokens, maximum: KokoroTTSConfiguration.maximumPhonemeTokens)
        guard !chunks.isEmpty else { throw KokoroTTSError.invalidText }

        var audio: [Float] = []
        for (index, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            let style = try voiceStyle.styleData(forTokenCount: chunk.count)
            let samples = try inferSpeech(tokens: chunk, style: style)
            guard samples.count <= KokoroTTSConfiguration.maximumOutputSamples - audio.count else {
                throw KokoroTTSError.invalidModel("audio output exceeded the three-minute safety limit")
            }
            audio.append(contentsOf: samples)
            if index < chunks.count - 1, let finalToken = chunk.last {
                let pause: Int
                if KokoroTTSConfiguration.isSentenceEndToken(finalToken) {
                    pause = KokoroTTSConfiguration.sampleRate / 4
                } else if KokoroTTSConfiguration.isClauseEndToken(finalToken) {
                    pause = KokoroTTSConfiguration.sampleRate / 10
                } else {
                    pause = KokoroTTSConfiguration.sampleRate / 20
                }
                audio.append(contentsOf: repeatElement(0, count: pause))
            }
        }
        guard !audio.isEmpty else { throw KokoroTTSError.invalidText }
        return audio
    }

    private func ensureSessions(assets: KokoroInstalledAssets) throws {
        guard speechSession == nil || phonemizerSession == nil else { return }
        do {
            let env = try ORTEnv(loggingLevel: ORTLoggingLevel.warning)
            let speechOptions = try Self.sessionOptions()
            let phonemizerOptions = try Self.sessionOptions()
            let speech = try ORTSession(env: env, modelPath: assets.modelURL.path, sessionOptions: speechOptions)
            let phonemizer = try ORTSession(env: env, modelPath: assets.phonemizerURL.path, sessionOptions: phonemizerOptions)
            let speechInputs = try speech.inputNames()
            let speechOutputs = try speech.outputNames()
            let phonemizerInputs = try phonemizer.inputNames()
            let phonemizerOutputs = try phonemizer.outputNames()
            guard let tokenInput = ["input_ids", "tokens"].first(where: speechInputs.contains),
                  speechInputs.contains("style"), speechInputs.contains("speed"),
                  let output = speechOutputs.first,
                  phonemizerInputs.contains("text"), phonemizerOutputs.contains("logits") else {
                throw KokoroTTSError.invalidModel("the ONNX input or output names were not recognized")
            }
            environment = env
            speechSession = speech
            phonemizerSession = phonemizer
            speechTokenInput = tokenInput
            speechOutput = output
        } catch let error as KokoroTTSError {
            throw error
        } catch {
            throw KokoroTTSError.inferenceFailed(error.localizedDescription)
        }
    }

    private static func sessionOptions() throws -> ORTSessionOptions {
        let options = try ORTSessionOptions()
        try options.setIntraOpNumThreads(2)
        try options.setGraphOptimizationLevel(ORTGraphOptimizationLevel.all)
        return options
    }

    private func phonemizeTokens(_ text: String) throws -> [Int64] {
        let normalized = Self.normalizePunctuation(text)
        let pattern = #"[A-Za-z]+(?:'[A-Za-z]+)*|[0-9]+(?:\.[0-9]+)?|[^A-Za-z0-9\s]"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let session = phonemizerSession else { throw KokoroTTSError.invalidText }
        let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
        let matches = regex.matches(in: normalized, range: range)
        var pieces: [String] = []
        for match in matches {
            try Task.checkCancellation()
            guard let tokenRange = Range(match.range, in: normalized) else { continue }
            let token = String(normalized[tokenRange])
            if token.first?.isNumber == true {
                for word in KokoroTTSConfiguration.numberWords(token) {
                    pieces.append(try phonemizeWord(word, using: session))
                }
            } else if token.first?.isLetter == true {
                pieces.append(try phonemizeWord(token.lowercased(), using: session))
            } else if token == "“" || token == "”" {
                pieces.append("\"")
            } else if KokoroPhonemeCodec.kokoroVocabulary[token] != nil {
                pieces.append(token)
            }
        }
        return KokoroPhonemeCodec.phonemeIDs(Self.joinPhonemes(pieces))
    }

    private func phonemizeWord(_ word: String, using session: ORTSession) throws -> String {
        let chunks = Self.splitASCIIWord(word)
        var phonemes = ""
        for chunk in chunks {
            try Task.checkCancellation()
            let inputIDs = KokoroPhonemeCodec.encodeInputWord(chunk)
            let tensor = try Self.makeTensor(inputIDs, elementType: ORTTensorElementDataType.int64, shape: [1, 64])
            let outputs = try session.run(withInputs: ["text": tensor], outputNames: ["logits"], runOptions: nil)
            guard let output = outputs["logits"] else {
                throw KokoroTTSError.invalidModel("the English phonemizer returned no logits")
            }
            let shapeInfo = try output.tensorTypeAndShapeInfo()
            let tensorData = try output.tensorData()
            guard shapeInfo.shape.map(\.intValue) == [1, 64, 64],
                  shapeInfo.elementType == ORTTensorElementDataType.float,
                  tensorData.length == 64 * 64 * MemoryLayout<Float>.size else {
                throw KokoroTTSError.invalidModel("the English phonemizer returned an unexpected logits tensor")
            }
            let logits = tensorData.mutableBytes.assumingMemoryBound(to: Float.self)
            var argmax = [Int](repeating: 0, count: 64)
            for position in 0..<64 {
                let rowStart = position * 64
                var best = 0
                for symbol in 1..<64 where logits[rowStart + symbol] > logits[rowStart + best] {
                    best = symbol
                }
                argmax[position] = best
            }
            phonemes.append(KokoroPhonemeCodec.decodeCTC(argmax))
        }
        return phonemes
    }

    private func inferSpeech(tokens: [Int64], style: NSMutableData) throws -> [Float] {
        guard let session = speechSession else { throw KokoroTTSError.modelNotInstalled }
        let paddedTokens = [Int64(0)] + tokens + [Int64(0)]
        let tokenTensor = try Self.makeTensor(paddedTokens, elementType: ORTTensorElementDataType.int64, shape: [1, Int64(paddedTokens.count)])
        let styleTensor = try ORTValue(tensorData: style, elementType: ORTTensorElementDataType.float, shape: [NSNumber(value: 1), NSNumber(value: KokoroTTSConfiguration.styleDimension)])
        let speedTensor = try Self.makeTensor([Float(1.0)], elementType: ORTTensorElementDataType.float, shape: [1])
        let outputs = try session.run(
            withInputs: [speechTokenInput: tokenTensor, "style": styleTensor, "speed": speedTensor],
            outputNames: [speechOutput],
            runOptions: nil
        )
        guard let output = outputs[speechOutput] else {
            throw KokoroTTSError.invalidModel("the speech model did not return an audio tensor")
        }
        let shapeInfo = try output.tensorTypeAndShapeInfo()
        let data = try output.tensorData()
        guard shapeInfo.elementType == ORTTensorElementDataType.float else {
            throw KokoroTTSError.invalidModel("the speech model did not return a float audio tensor")
        }
        let dimensions = shapeInfo.shape.map(\.intValue)
        guard !dimensions.isEmpty, dimensions.allSatisfy({ $0 > 0 }) else {
            throw KokoroTTSError.invalidModel("the speech model returned an invalid audio shape")
        }
        let sampleCount = dimensions.reduce(1) { partial, dimension in
            let product = partial.multipliedReportingOverflow(by: dimension)
            return product.overflow ? Int.max : product.partialValue
        }
        guard sampleCount > 0, sampleCount <= KokoroTTSConfiguration.maximumOutputSamples,
              data.length == sampleCount * MemoryLayout<Float>.size else {
            throw KokoroTTSError.invalidModel("the speech model returned an invalid audio length")
        }
        let pointer = data.mutableBytes.assumingMemoryBound(to: Float.self)
        return Array(UnsafeBufferPointer(start: pointer, count: sampleCount))
    }

    private static func makeTensor<T>(_ values: [T], elementType: ORTTensorElementDataType, shape: [Int64]) throws -> ORTValue {
        let data = values.withUnsafeBytes { bytes -> NSMutableData in
            guard let baseAddress = bytes.baseAddress else { return NSMutableData() }
            return NSMutableData(bytes: baseAddress, length: bytes.count)
        }
        return try ORTValue(tensorData: data, elementType: elementType, shape: shape.map { NSNumber(value: $0) })
    }

    private static func chunk(_ tokens: [Int64], maximum: Int) -> [[Int64]] {
        guard !tokens.isEmpty else { return [] }
        var chunks: [[Int64]] = []
        var start = 0
        while start < tokens.count {
            let hardEnd = min(start + maximum, tokens.count)
            if hardEnd == tokens.count {
                chunks.append(Array(tokens[start..<hardEnd]))
                break
            }
            let preferred = (start..<hardEnd).last(where: { KokoroTTSConfiguration.isSentenceEndToken(tokens[$0]) })
                ?? (start..<hardEnd).last(where: { KokoroTTSConfiguration.isClauseEndToken(tokens[$0]) })
                ?? (start..<hardEnd).last(where: { KokoroTTSConfiguration.isWordBoundaryToken(tokens[$0]) })
            let end = max(start + 1, (preferred ?? (hardEnd - 1)) + 1)
            chunks.append(Array(tokens[start..<end]))
            start = end
        }
        return chunks
    }

    private static func splitASCIIWord(_ word: String) -> [String] {
        let letters = word.filter { KokoroPhonemeCodec.inputIDs[$0] != nil }
        guard !letters.isEmpty else { return [] }
        return stride(from: 0, to: letters.count, by: 20).map { start in
            let lower = letters.index(letters.startIndex, offsetBy: start)
            let upper = letters.index(lower, offsetBy: min(20, letters.distance(from: lower, to: letters.endIndex)))
            return String(letters[lower..<upper])
        }
    }

    private static func normalizePunctuation(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "–", with: "—")
            .replacingOccurrences(of: "...", with: "…")
    }

    private static func joinPhonemes(_ pieces: [String]) -> String {
        var result = ""
        for piece in pieces where !piece.isEmpty {
            if KokoroPhonemeCodec.kokoroVocabulary[piece] != nil {
                let closing = [".", ",", "!", "?", ";", ":", ")", "\"", "…", "—"].contains(piece)
                if closing {
                    while result.last?.isWhitespace == true { result.removeLast() }
                } else if !result.isEmpty,
                          !result.hasSuffix(" "),
                          !result.hasSuffix("("),
                          !result.hasSuffix("\"") {
                    result.append(" ")
                }
                result.append(piece)
            } else {
                if !result.isEmpty, !result.hasSuffix(" "), !result.hasSuffix("(") { result.append(" ") }
                result.append(piece)
            }
        }
        return result
    }
}

enum KokoroAudioFile {
    static func waveData(from samples: [Float], sampleRate: Int = KokoroTTSConfiguration.sampleRate) throws -> Data {
        guard !samples.isEmpty, samples.count <= Int(UInt32.max / 2) else { throw KokoroTTSError.audioPlaybackFailed }
        guard samples.count <= KokoroTTSConfiguration.maximumOutputSamples else {
            throw KokoroTTSError.audioPlaybackFailed
        }
        let sampleBytes = samples.count * MemoryLayout<Int16>.size
        guard sampleBytes <= Int(UInt32.max) - 36,
              sampleRate > 0,
              sampleRate <= Int(UInt32.max / 2) else { throw KokoroTTSError.audioPlaybackFailed }
        var data = Data()
        data.reserveCapacity(44 + sampleBytes)
        data.append(contentsOf: Array("RIFF".utf8))
        data.appendLE(UInt32(36 + sampleBytes))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        data.appendLE(UInt32(16))
        data.appendLE(UInt16(1))
        data.appendLE(UInt16(1))
        data.appendLE(UInt32(sampleRate))
        data.appendLE(UInt32(sampleRate * 2))
        data.appendLE(UInt16(2))
        data.appendLE(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        data.appendLE(UInt32(sampleBytes))
        for sample in samples {
            let value = sample.isFinite ? max(-1, min(1, sample)) : 0
            let int16 = Int16((value * Float(Int16.max)).rounded()).littleEndian
            withUnsafeBytes(of: int16) { data.append(contentsOf: $0) }
        }
        return data
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
#endif
