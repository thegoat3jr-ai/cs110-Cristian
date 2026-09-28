// Built-in macOS speech is the default. Kokoro is an optional local ONNX upgrade.
#if DMG_BUILD || SWIFT_PACKAGE
import Foundation
import AVFoundation

@MainActor
final class DMGSpokenResponseEngine: NSObject, @preconcurrency AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let kokoroRuntime: any KokoroSpeechSynthesizing
    private let systemSpeechFallback: ((String, String?) -> Void)?
    private var player: AVAudioPlayer?
    private var pendingTask: Task<Void, Never>?
    private var generation = UUID()
    private var currentText = ""
    var onStatus: ((String) -> Void)?

    var isSpeaking: Bool {
        synthesizer.isSpeaking || player?.isPlaying == true || pendingTask != nil
    }

    var availableVoiceIdentifiers: [String] {
        let preferred = ["ava", "alex", "samantha", "daniel", "karen", "moira", "tessa", "zoe", "oliver"]
        return AVSpeechSynthesisVoice.speechVoices().sorted { left, right in
            let leftName = left.name.lowercased()
            let rightName = right.name.lowercased()
            let leftRank = preferred.firstIndex(where: { leftName.contains($0) }) ?? preferred.count
            let rightRank = preferred.firstIndex(where: { rightName.contains($0) }) ?? preferred.count
            return leftRank == rightRank ? leftName < rightName : leftRank < rightRank
        }.map(\.identifier)
    }

    func voiceIdentifier(forProfile profile: String) -> String? {
        let preferences: [String]
        switch profile {
        case "Warm Friendly": preferences = ["samantha", "karen", "ava", "moira"]
        case "Clear Professional": preferences = ["alex", "daniel", "tessa", "karen"]
        case "Deep Cinematic": preferences = ["daniel", "oliver", "alex", "fred"]
        case "Bright Energetic": preferences = ["ava", "samantha", "zoe", "alex"]
        default: preferences = ["ava", "alex", "samantha", "karen", "daniel"]
        }
        let voices = AVSpeechSynthesisVoice.speechVoices()
        for preference in preferences {
            if let voice = voices.first(where: { $0.name.lowercased().contains(preference) }) {
                return voice.identifier
            }
        }
        return voices.first?.identifier
    }

    func voiceDisplayName(for identifier: String) -> String? {
        guard let voice = AVSpeechSynthesisVoice(identifier: identifier) else { return nil }
        return "\(voice.name) (\(voice.language))"
    }

    init(
        kokoroRuntime: any KokoroSpeechSynthesizing = KokoroONNXRuntime(),
        systemSpeechFallback: ((String, String?) -> Void)? = nil
    ) {
        self.kokoroRuntime = kokoroRuntime
        self.systemSpeechFallback = systemSpeechFallback
        super.init()
        synthesizer.delegate = self
    }

    func speak(
        _ text: String,
        useKokoro: Bool,
        voice: String = KokoroTTSConfiguration.defaultVoice,
        voiceIdentifier: String?
    ) {
        stop()
        let cleaned = String(text
            .replacingOccurrences(of: "\n", with: ". ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(KokoroTTSConfiguration.maximumTextCharacters))
        guard !cleaned.isEmpty else { return }
        currentText = cleaned
        guard useKokoro else {
            speakWithSystemVoice(identifier: voiceIdentifier)
            return
        }
        guard KokoroTTSConfiguration.isValidVoice(voice) else {
            onStatus?("Kokoro voice unavailable; using the built-in macOS voice.")
            speakWithSystemVoice(identifier: voiceIdentifier)
            return
        }

        let requestID = UUID()
        generation = requestID
        onStatus?("Synthesizing locally with Kokoro ONNX…")
        pendingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let samples = try await self.kokoroRuntime.synthesize(text: cleaned, voice: voice)
                guard !Task.isCancelled, self.generation == requestID else { return }
                let wav = try KokoroAudioFile.waveData(from: samples)
                let player = try AVAudioPlayer(data: wav)
                player.delegate = self
                guard player.prepareToPlay(), player.play() else {
                    throw KokoroTTSError.audioPlaybackFailed
                }
                self.player = player
                self.pendingTask = nil
                self.onStatus?("Speaking with on-device Kokoro ONNX.")
            } catch {
                guard !Task.isCancelled, self.generation == requestID else { return }
                self.pendingTask = nil
                self.onStatus?("Kokoro unavailable; using the built-in macOS voice. \(error.localizedDescription)")
                self.speakWithSystemVoice(identifier: voiceIdentifier)
            }
        }
    }

    func stop() {
        generation = UUID()
        pendingTask?.cancel()
        pendingTask = nil
        player?.stop()
        player = nil
        synthesizer.stopSpeaking(at: .immediate)
        currentText = ""
    }

    func isEcho(_ text: String) -> Bool {
        guard isSpeaking else { return false }
        let candidate = normalizedWords(text)
        let spoken = normalizedWords(currentText)
        guard !candidate.isEmpty else { return true }
        if candidate.contains("jarvis") { return false }
        guard !spoken.isEmpty else { return false }
        let overlap = candidate.filter { spoken.contains($0) }.count
        return Double(overlap) / Double(candidate.count) >= 0.6
    }

    private func speakWithSystemVoice(identifier: String?) {
        guard !currentText.isEmpty else { return }
        if let systemSpeechFallback {
            systemSpeechFallback(currentText, identifier)
            return
        }
        let utterance = AVSpeechUtterance(string: currentText)
        if let identifier, let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            utterance.voice = voice
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier)
        }
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        onStatus?("Speaking with the built-in macOS voice (offline).")
        synthesizer.speak(utterance)
    }

    private func normalizedWords(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard !synthesizer.isSpeaking else { return }
        currentText = ""
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if self.player === player {
            self.player = nil
            currentText = ""
            onStatus?(flag ? "Local Kokoro playback finished." : "Local Kokoro playback stopped.")
        }
    }
}
#endif
