import AVFoundation
import Foundation

struct VideoEditRequest {
    enum Operation {
        case trim(start: Double, end: Double)
        case extractAudio
        case resize(height: Int)
        case join
    }

    let inputURLs: [URL]
    let operation: Operation
}

enum LocalVideoEditor {
    static func perform(_ request: VideoEditRequest) async -> String {
        do {
            let outputURL: URL
            switch request.operation {
            case .trim(let start, let end):
                outputURL = try await trim(request.inputURLs[0], start: start, end: end)
            case .extractAudio:
                outputURL = try await extractAudio(request.inputURLs[0])
            case .resize(let height):
                outputURL = try await resize(request.inputURLs[0], height: height)
            case .join:
                outputURL = try await join(request.inputURLs)
            }
            return "Done — I exported a new video file here:\n\(outputURL.path)\nYour original file was not changed."
        } catch {
            return "I couldn’t export the edited video: \(error.localizedDescription). Your original file was not changed."
        }
    }

    private static func trim(_ url: URL, start: Double, end: Double) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard start >= 0, end > start, end <= duration else {
            throw VideoEditError.invalidRange
        }
        let composition = AVMutableComposition()
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                end: CMTime(seconds: end, preferredTimescale: 600))
        try await insertTracks(from: asset, into: composition, range: range, at: .zero)
        return try await export(composition, source: url, suffix: "-trimmed", preset: AVAssetExportPresetHighestQuality)
    }

    private static func extractAudio(_ url: URL) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let composition = AVMutableComposition()
        guard let source = try await asset.loadTracks(withMediaType: .audio).first,
              let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoEditError.noAudioTrack
        }
        try target.insertTimeRange(CMTimeRange(start: .zero, duration: try await asset.load(.duration)), of: source, at: .zero)
        return try await export(composition, source: url, suffix: "-audio", preset: AVAssetExportPresetAppleM4A)
    }

    private static func resize(_ url: URL, height: Int) async throws -> URL {
        guard [360, 480, 720, 1080, 1440, 2160].contains(height) else { throw VideoEditError.invalidSize }
        let asset = AVURLAsset(url: url)
        let composition = AVMutableComposition()
        let range = CMTimeRange(start: .zero, duration: try await asset.load(.duration))
        try await insertTracks(from: asset, into: composition, range: range, at: .zero)
        guard let sourceTrack = try await asset.loadTracks(withMediaType: .video).first else { throw VideoEditError.noVideoTrack }
        let videoComposition = AVMutableVideoComposition()
        let scale = CGFloat(height) / max(try await sourceTrack.load(.naturalSize).height, 1)
        videoComposition.renderSize = CGSize(width: try await sourceTrack.load(.naturalSize).width * scale, height: CGFloat(height))
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = range
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: composition.tracks(withMediaType: .video)[0])
        layer.setTransform(try await sourceTrack.load(.preferredTransform).concatenating(CGAffineTransform(scaleX: scale, y: scale)), at: .zero)
        instruction.layerInstructions = [layer]
        videoComposition.instructions = [instruction]
        return try await export(composition, source: url, suffix: "-\(height)p", preset: AVAssetExportPresetHighestQuality, videoComposition: videoComposition)
    }

    private static func join(_ urls: [URL]) async throws -> URL {
        guard urls.count >= 2 else { throw VideoEditError.needTwoVideos }
        let composition = AVMutableComposition()
        var cursor = CMTime.zero
        for url in urls {
            let asset = AVURLAsset(url: url)
            try await insertTracks(from: asset, into: composition, range: CMTimeRange(start: .zero, duration: try await asset.load(.duration)), at: cursor)
            cursor = CMTimeAdd(cursor, try await asset.load(.duration))
        }
        return try await export(composition, source: urls[0], suffix: "-joined", preset: AVAssetExportPresetHighestQuality)
    }

    private static func insertTracks(from asset: AVAsset, into composition: AVMutableComposition, range: CMTimeRange, at time: CMTime) async throws {
        for mediaType in [AVMediaType.video, AVMediaType.audio] {
            guard let source = try await asset.loadTracks(withMediaType: mediaType).first else { continue }
            guard let target = composition.addMutableTrack(withMediaType: mediaType, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            try target.insertTimeRange(range, of: source, at: time)
        }
    }

    private static func export(_ asset: AVAsset, source: URL, suffix: String, preset: String, videoComposition: AVVideoComposition? = nil) async throws -> URL {
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { throw VideoEditError.exportUnavailable }
        let outputExtension = preset == AVAssetExportPresetAppleM4A ? "m4a" : "mov"
        let base = source.deletingPathExtension().lastPathComponent + suffix
        let output = source.deletingLastPathComponent().appendingPathComponent(base).appendingPathExtension(outputExtension)
        try? FileManager.default.removeItem(at: output)
        session.outputURL = output
        session.outputFileType = preset == AVAssetExportPresetAppleM4A ? .m4a : .mov
        session.shouldOptimizeForNetworkUse = true
        session.videoComposition = videoComposition
        let sessionBox = ExportSessionBox(session)
        return try await withCheckedThrowingContinuation { continuation in
            sessionBox.session.exportAsynchronously {
                if let error = sessionBox.session.error { continuation.resume(throwing: error) }
                else if sessionBox.session.status == .completed { continuation.resume(returning: output) }
                else { continuation.resume(throwing: VideoEditError.exportFailed) }
            }
        }
    }
}

private final class ExportSessionBox: @unchecked Sendable {
    let session: AVAssetExportSession
    init(_ session: AVAssetExportSession) { self.session = session }
}

enum VideoEditError: LocalizedError {
    case invalidRange, invalidSize, noAudioTrack, noVideoTrack, needTwoVideos, exportUnavailable, exportFailed

    var errorDescription: String? {
        switch self {
        case .invalidRange: return "the trim range is outside the video duration"
        case .invalidSize: return "use a supported height such as 360, 480, 720, 1080, 1440, or 2160"
        case .noAudioTrack: return "the video has no audio track"
        case .noVideoTrack: return "the file has no video track"
        case .needTwoVideos: return "choose at least two videos to join"
        case .exportUnavailable: return "macOS could not create a compatible export session"
        case .exportFailed: return "the export did not complete"
        }
    }
}
