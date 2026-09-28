import Foundation

struct RAMRecommendation: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String
    let priority: String
}

enum RAMAdvisor {
    static func recommendedModel(for health: SystemHealthSnapshot, averageAvailableMemory: UInt64? = nil) -> (model: String, reason: String) {
        let measuredMemory = averageAvailableMemory ?? health.availableMemory
        let availableGB = Double(measuredMemory) / 1_073_741_824
        if health.thermalState == .serious || health.thermalState == .critical || availableGB < 4 {
            return ("llama3.2", "Jarvis recommends the lightweight model because your recent average is about \(max(0, Int(availableGB.rounded()))) GB of available RAM or thermal pressure is high.")
        }
        if availableGB < 7 {
            return ("phi3.5", "Jarvis recommends the compact 3.8B-class model because your recent average is about \(Int(availableGB.rounded())) GB free; it leaves more room for macOS and your other apps.")
        }
        if availableGB < 12 {
            return ("qwen3:8b", "Jarvis recommends Qwen 3 8B because your recent average is about \(Int(availableGB.rounded())) GB free: enough headroom for a stronger model without using most of your RAM.")
        }
        return ("qwen3:14b", "Jarvis recommends Qwen 3 14B because your recent average is about \(Int(availableGB.rounded())) GB free. It can provide stronger answers, but it will use more memory and may be slower.")
    }

    static func recommendations(health: SystemHealthSnapshot, computer: ComputerStatusSnapshot, model: String) -> [RAMRecommendation] {
        var results: [RAMRecommendation] = []
        let modelName = model.lowercased()
        let recommendedBudget = modelName.contains("qwen3") && modelName.contains("8b") ? "about 6–8 GB" : "about 3–4 GB"

        if health.availableMemory < 4 * 1024 * 1024 * 1024 {
            results.append(RAMRecommendation(title: "Close large apps before starting the model", detail: "Only close apps you recognize and no longer need. Save your work first; Jarvis will not force-quit them.", priority: "High"))
        }
        if health.thermalState == .fair {
            results.append(RAMRecommendation(title: "Let the Mac cool before heavy work", detail: "The Mac reports warm thermal pressure. Use the smaller model or pause demanding apps for better responsiveness.", priority: "Medium"))
        } else if health.thermalState == .serious || health.thermalState == .critical {
            results.append(RAMRecommendation(title: "Pause heavy local AI work", detail: "macOS reports high thermal pressure. Jarvis will avoid starting heavy model requests until the system recovers.", priority: "High"))
        }
        let largest = computer.topProcesses.first
        if let largest {
            results.append(RAMRecommendation(title: "Review \(largest.name)", detail: "It is currently near the top of the CPU/RAM list. If you are finished with it, quit it normally from its own menu rather than deleting anything.", priority: "Suggested"))
        }
        results.append(RAMRecommendation(title: "Selected model: \(model)", detail: "Plan for \(recommendedBudget) of working memory plus macOS and your other apps. The model file size is not the same as total runtime memory.", priority: "Info"))
        results.append(RAMRecommendation(title: "Do not delete files to free RAM", detail: "Deleting documents, downloads, or apps usually does not reduce active RAM and can cause data loss. Use storage cleanup only when you need disk space.", priority: "Safety"))
        return results
    }
}
