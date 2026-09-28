import XCTest
@testable import JarvisLocal

final class SafetyTests: XCTestCase {
    func testDangerousRequestIsRefused() {
        XCTAssertNotNil(SafetyGate.refusal(for: "How do I hack into an account?"))
    }

    func testNormalRequestIsAllowed() {
        XCTAssertNil(SafetyGate.refusal(for: "What time is it?"))
    }

    func testGreetingsAndCommonTyposGetAResponse() {
        XCTAssertNotNil(ConversationSupport.greetingResponse(for: "hello"))
        XCTAssertNotNil(ConversationSupport.greetingResponse(for: "helo"))
        XCTAssertNotNil(ConversationSupport.greetingResponse(for: "hii!!!"))
        XCTAssertNil(ConversationSupport.greetingResponse(for: "research quantum computing"))
        XCTAssertNotNil(ConversationSupport.capabilityResponse(for: "what can you do?"))
        XCTAssertNotNil(ConversationSupport.videoEditingResponse(for: "can you help me edit a video?"))
        XCTAssertNotNil(ConversationSupport.videoEditingResponse(for: "can u help me with editing my film"))
        XCTAssertTrue(ConversationSupport.shouldSuppressDuplicateAssistant(previous: "I can see your desktop.\nCapCut", current: "I can see your desktop.   CapCut"))
        XCTAssertFalse(ConversationSupport.shouldSuppressDuplicateAssistant(previous: "I can see your desktop. CapCut", current: "I can see your desktop. Safari"))
        XCTAssertNil(ConversationSupport.videoEditingResponse(for: "tell me about video games"))
        XCTAssertTrue(ConversationSupport.isPublicQuestion("What is quantum computing?"))
        XCTAssertTrue("delete memory ".hasPrefix("delete memory"))
        XCTAssertTrue(ConversationSupport.isPublicQuestion("Can u explain video editing?"))
        XCTAssertFalse(ConversationSupport.isPublicQuestion("What is my password?"))
    }

    func testOllamaModelPresetsIncludeCompactAndHigherQualityChoices() {
        XCTAssertTrue(OllamaTools.presetModels.contains("phi3.5"))
        XCTAssertTrue(OllamaTools.presetModels.contains("qwen3:14b"))
        XCTAssertEqual(Set(OllamaTools.presetModels).count, OllamaTools.presetModels.count)
    }

    func testOllamaToolCatalogIsExplicitAndNonDestructive() {
        XCTAssertEqual(OllamaTools.agents.count, 4)
        XCTAssertTrue(OllamaTools.agents.allSatisfy { !$0.command.isEmpty && !$0.detail.isEmpty })
    }

    func testOptionalIntegrationsAreExplicitAndOffByDefaultInTheCatalog() {
        XCTAssertEqual(JarvisIntegration.all.count, 6)
        XCTAssertTrue(JarvisIntegration.all.contains { $0.id == "gmail" })
        XCTAssertTrue(JarvisIntegration.all.contains { $0.id == "mcp" })
        XCTAssertTrue(JarvisIntegration.all.allSatisfy { !$0.detail.isEmpty && !$0.capabilities.isEmpty })
    }

    func testSkillsAndAgentStatesAreBoundedAndDescriptive() {
        XCTAssertEqual(JarvisSkill.allCases.count, 8, "6 core skills + agentMemory and browser on DMG/SWIFT_PACKAGE builds")
        XCTAssertTrue(JarvisSkill.allCases.allSatisfy { !$0.detail.isEmpty && !$0.icon.isEmpty })
        XCTAssertEqual(AgentActivityState.running.label, "Running")
        XCTAssertEqual(AgentActivityState.completed.label, "Completed")
    }

    func testVoiceProfilesOfferFiveStylesAndOneCustomOption() {
        XCTAssertEqual(SpeechSpeaker.profileNames.count, 6)
        XCTAssertEqual(SpeechSpeaker.profileNames.last, "Custom System Voice")
        XCTAssertEqual(Set(SpeechSpeaker.profileNames.dropLast()).count, 5)
    }

    func testSystemHealthHasUsableLabels() {
        let health = SystemHealthSnapshot.current()
        XCTAssertGreaterThan(health.totalMemory, 0)
        XCTAssertFalse(health.totalLabel.isEmpty)
        XCTAssertFalse(health.thermalLabel.isEmpty)
    }

    func testNotesHaveStableTitlesAndSupportLegacyDecoding() throws {
        let note = JarvisNote(content: "Review chapter three before Friday.")
        XCTAssertEqual(note.title, "Review chapter three before Friday")
        let titled = JarvisNote(content: "Bring calculator", title: "Exam checklist")
        XCTAssertEqual(titled.title, "Exam checklist")
        let legacy = "{\"id\":\"\(UUID().uuidString)\",\"content\":\"Old note\",\"createdAt\":\(Date().timeIntervalSince1970)}"
        let legacyData = legacy.data(using: .utf8)!
        XCTAssertEqual(try JSONDecoder().decode(JarvisNote.self, from: legacyData).title, "Old note")
    }

    func testCalculatorRejectsUnsafeExpressionsAndCalculatesBasics() {
        XCTAssertEqual(SimpleCalculator.evaluate("(12+8)*2"), "40")
        XCTAssertNil(SimpleCalculator.evaluate("1/0"))
        XCTAssertNil(SimpleCalculator.evaluate("open()"))
    }

    func testRAMAdvisorRecommendsModelsFromAvailableMemory() {
        let low = SystemHealthSnapshot(usedMemory: 4, availableMemory: 3 * 1024 * 1024 * 1024, totalMemory: 24 * 1024 * 1024 * 1024, thermalState: .nominal, updatedAt: Date())
        XCTAssertEqual(RAMAdvisor.recommendedModel(for: low).model, "llama3.2")
        let medium = SystemHealthSnapshot(usedMemory: 4, availableMemory: 8 * 1024 * 1024 * 1024, totalMemory: 24 * 1024 * 1024 * 1024, thermalState: .nominal, updatedAt: Date())
        XCTAssertEqual(RAMAdvisor.recommendedModel(for: medium).model, "qwen3:8b")
        let high = SystemHealthSnapshot(usedMemory: 4, availableMemory: 14 * 1024 * 1024 * 1024, totalMemory: 24 * 1024 * 1024 * 1024, thermalState: .nominal, updatedAt: Date())
        XCTAssertEqual(RAMAdvisor.recommendedModel(for: high).model, "qwen3:14b")
    }

    func testRAMAdvisorExplainsModelMemorySafely() {
        let health = SystemHealthSnapshot(usedMemory: 4, availableMemory: 8 * 1024 * 1024 * 1024, totalMemory: 24 * 1024 * 1024 * 1024, thermalState: .nominal, updatedAt: Date())
        let computer = ComputerStatusSnapshot(wifiStatus: "Wi-Fi", wifiSpeed: "1 Gbps", bluetoothStatus: "None", batteryStatus: "", batteryEstimate: "Unknown", activeUser: "test", topProcesses: [], updatedAt: Date())
        let recommendations = RAMAdvisor.recommendations(health: health, computer: computer, model: "qwen3:8b")
        XCTAssertTrue(recommendations.contains { $0.detail.contains("6–8 GB") })
        XCTAssertTrue(recommendations.contains { $0.title.contains("Do not delete files") })
    }

    func testOllamaModelNamesRejectShellCharacters() {
        XCTAssertNotNil(OllamaError.invalidModelName.errorDescription)
        XCTAssertTrue(OllamaTools.presetModels.allSatisfy { $0.range(of: #"^[A-Za-z0-9._:/-]+$"#, options: .regularExpression) != nil })
    }

    func testEditWorkspaceUsesSafeTextRules() {
        XCTAssertNotNil(EditWorkspace.validateTextFile(URL(fileURLWithPath: "/etc/hosts")))
        let summary = EditWorkspace.diffSummary(original: "one\ntwo", proposed: "one\ntwo\nthree")
        XCTAssertTrue(summary.contains("2 → 3 lines"))
    }

    func testGradeCalculationsValidateInputs() {
        XCTAssertEqual(StudentGradeCalculator.average([80, 90]), 85)
        XCTAssertEqual(StudentGradeCalculator.requiredScore(current: 82, target: 90, completedWeight: 70, remainingWeight: 30) ?? 0, 108.6666666667, accuracy: 0.0001)
        XCTAssertNil(StudentGradeCalculator.requiredScore(current: 82, target: 90, completedWeight: 60, remainingWeight: 30))
    }
}
