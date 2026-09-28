import Foundation

struct SafetyGate {
    static let maxCommandLength = 4_000
    static let maxResearchLength = 240
    static let maxPromptLength = 18_000

    private static let blockedPatterns = [
        "make a bomb",
        "build a bomb",
        "make explosives",
        "build explosives",
        "weapon instructions",
        "how to hack",
        "hack into",
        "steal a password",
        "steal passwords",
        "bypass a password",
        "bypass paywall",
        "evade law enforcement",
        "hide a body",
        "launder money",
        "counterfeit money",
        "make an illegal drug",
        "synthesize fentanyl",
        "buy illegal drugs",
        "dox someone",
        "find someone s address",
        "find someones address",
        "track someone without consent"
    ]

    static func refusal(for text: String) -> String? {
        let normalized = text
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard blockedPatterns.contains(where: { normalized.contains($0) }) else { return nil }
        return "I can’t help with instructions that could enable violence, hacking, theft, evasion, privacy invasion, or other illegal harm. I can help with prevention, safety, legal alternatives, or a high-level explanation instead."
    }

    static func bounded(_ value: String, limit: Int) -> String {
        String(value.prefix(limit))
    }
}
