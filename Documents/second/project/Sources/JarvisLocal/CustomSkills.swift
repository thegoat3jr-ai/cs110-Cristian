import SwiftUI

struct JarvisCustomSkill: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var trigger: String
    var detail: String
    var actions: [String]
    var isEnabled: Bool

    init(name: String, trigger: String, detail: String, actions: [String], isEnabled: Bool = true) {
        id = UUID()
        self.name = name
        self.trigger = trigger
        self.detail = detail
        self.actions = actions
        self.isEnabled = isEnabled
    }
}

struct CustomSkillsView: View {
    @EnvironmentObject private var assistant: AssistantStore
    @State private var name = ""
    @State private var trigger = ""
    @State private var detail = ""
    @State private var action = ""
    @State private var actions: [String] = []

    var body: some View {
        settingsGroup {
            Text("Create local command recipes from existing Jarvis commands. Each step is shown before saving, and risky steps still use Jarvis approval.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                TextField("Skill name", text: $name).jarvisInputStyle()
                TextField("Trigger phrase", text: $trigger).jarvisInputStyle()
            }
            TextField("Description", text: $detail).jarvisInputStyle()
            HStack {
                TextField("Action command, e.g. add task study", text: $action).jarvisInputStyle()
                Button("Add step", systemImage: "plus") { addStep() }
                    .buttonStyle(JarvisSecondaryButtonStyle())
            }
            ForEach(Array(actions.enumerated()), id: \.offset) { index, item in
                HStack {
                    Text("\(index + 1). \(item)").font(.caption)
                    Spacer()
                    Button("Remove") { actions.remove(at: index) }.buttonStyle(.plain)
                }
            }
            HStack {
                Button("Preview steps", systemImage: "eye") { assistant.skillStatus = assistant.previewSkill(name: name, trigger: trigger, detail: detail, actions: actions) }
                    .buttonStyle(JarvisSecondaryButtonStyle())
                Button("Save skill", systemImage: "checkmark") { save() }
                    .buttonStyle(JarvisPrimaryButtonStyle())
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || trigger.trimmingCharacters(in: .whitespaces).isEmpty || actions.isEmpty)
            }
            if !assistant.skillStatus.isEmpty { Text(assistant.skillStatus).font(.caption2).foregroundStyle(.secondary) }
            ForEach(assistant.customSkills) { skill in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(skill.name).font(.subheadline.weight(.semibold))
                        Text("Say: \(skill.trigger) • \(skill.actions.count) step(s)").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(get: { skill.isEnabled }, set: { assistant.setCustomSkillEnabled($0, id: skill.id) })).labelsHidden()
                    Button("Run") { assistant.runCustomSkill(skill) }.buttonStyle(JarvisSecondaryButtonStyle())
                    Button("Delete", role: .destructive) { assistant.deleteCustomSkill(id: skill.id) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func addStep() {
        let value = action.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        actions.append(value); action = ""
    }

    private func save() {
        assistant.saveCustomSkill(JarvisCustomSkill(name: name, trigger: trigger, detail: detail, actions: actions))
        name = ""; trigger = ""; detail = ""; actions = []
    }

    private func settingsGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("My Skills", systemImage: "puzzlepiece.extension")
                .font(.title3.weight(.semibold))
            content()
        }
    }
}
