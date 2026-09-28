#if DMG_BUILD || SWIFT_PACKAGE
import Foundation

enum SpokenResponsePreferenceKey {
    static let repliesEnabled = "jarvis.local.spoken-replies"
    static let kokoroEnabled = "jarvis.local.spoken-replies.kokoro-enabled.v1"
    static let kokoroVoice = "jarvis.local.spoken-replies.kokoro-voice.v1"
    static let legacyKokoroAddress = "jarvis.local.spoken-replies.kokoro-address.v1"
}
#endif
