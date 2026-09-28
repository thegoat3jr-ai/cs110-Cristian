import Foundation

enum ConversationSupport {
    static func shouldSuppressDuplicateAssistant(previous: String?, current: String) -> Bool {
        guard let previous else { return false }
        let normalize: (String) -> String = { value in
            value.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return !normalize(current).isEmpty && normalize(previous) == normalize(current)
    }

    static func isPublicQuestion(_ input: String) -> Bool {
        let normalized = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let starters = ["what ", "what's ", "whats ", "who ", "when ", "where ", "why ", "how ", "can you ", "can u ", "could you ", "could u ", "is ", "are ", "do ", "does ", "explain ", "tell me about "]
        let looksLikeQuestion = normalized.contains("?") || starters.contains(where: { normalized.hasPrefix($0) })
        guard looksLikeQuestion else { return false }
        let privateMarkers = [" my ", " i ", " me ", " mine", " our ", " personal ", " private ", " password", " api key", " token", " account "]
        return !privateMarkers.contains(where: { normalized.contains($0) })
    }

    static func videoEditingResponse(for input: String) -> String? {
        let normalized = input
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9 ]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let asksForEditingHelp = normalized.contains("help me with editing")
            || normalized.contains("help me edit")
            || normalized.contains("how do i edit")
            || normalized.contains("how can i edit")
            || normalized.contains("can you edit")
            || normalized.contains("editing a video")
            || normalized.contains("edit a video")
            || normalized.contains("edit my video")
            || normalized.contains("video editing")
            || normalized.contains("edit videos")
        guard asksForEditingHelp else { return nil }

        return "Yes — I can help plan an edit and perform safe local edits now. Try “trim video 10 42”, “join videos”, “resize video 720”, or “extract audio from video”. Jarvis will let you choose the file, show an approval step, and export a new copy without changing the original. I can also help plan captions, transitions, pacing, music cues, and a full edit for iMovie, Final Cut Pro, DaVinci Resolve, or Premiere."
    }

    static func capabilityResponse(for input: String) -> String? {
        let normalized = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let requests = ["what can you do", "what can u do", "what do you do", "what are your features", "show me your features", "help", "how can you help me"]
        guard requests.contains(where: { normalized == $0 || normalized.hasPrefix($0 + "?") }) else { return nil }
        return "I can answer locally, research public topics, manage notes and tasks, help with student work, read your screen, control approved mouse and keyboard actions, edit local text/code files with a preview and backup, edit videos by exporting safe copies, speak replies, and show computer health. Say “open Settings → What Jarvis can do” for the full feature list. I’ll ask before changing files or controlling other apps."
    }

    static func greetingResponse(for input: String, date: Date = Date()) -> String? {
        let normalized = input
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9' ]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "helo", with: "hello")
            .replacingOccurrences(of: "helllo", with: "hello")
            .replacingOccurrences(of: "hii", with: "hi")
            .replacingOccurrences(of: "heyy", with: "hey")

        let greetings = ["hello", "hi", "hey", "yo", "good morning", "good afternoon", "good evening", "how are you", "how's it going", "whats up", "what's up"]
        guard greetings.contains(normalized) else { return nil }

        let hour = Calendar.current.component(.hour, from: date)
        let timeGreeting: String
        switch hour {
        case 5..<12: timeGreeting = "Good morning"
        case 12..<18: timeGreeting = "Good afternoon"
        case 18..<22: timeGreeting = "Good evening"
        default: timeGreeting = "Hey"
        }

        if normalized == "how are you" || normalized == "how's it going" {
            return "I’m doing well and ready to help. What are you working on?"
        }
        return "\(timeGreeting)! I’m here and listening. You can ask me a question, say “what can you do?”, or give me a command."
    }
}
