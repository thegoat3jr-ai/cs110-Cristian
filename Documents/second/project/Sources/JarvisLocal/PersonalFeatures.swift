import Foundation

struct MoodEntry: Codable, Identifiable {
    let id: UUID
    let mood: String
    let note: String
    let createdAt: Date

    init(mood: String, note: String = "") {
        id = UUID()
        self.mood = mood
        self.note = note
        createdAt = Date()
    }
}

struct JournalEntry: Codable, Identifiable {
    let id: UUID
    let text: String
    let createdAt: Date

    init(text: String) {
        id = UUID()
        self.text = text
        createdAt = Date()
    }
}

struct HabitEntry: Codable, Identifiable {
    let id: UUID
    var name: String
    var completedToday: Bool
    var createdAt: Date

    init(name: String) {
        id = UUID()
        self.name = name
        completedToday = false
        createdAt = Date()
    }
}

struct PersonalData: Codable {
    var moods: [MoodEntry] = []
    var journal: [JournalEntry] = []
    var habits: [HabitEntry] = []
    var shopping: [String] = []
}

final class LocalPersonalStore {
    private let key = "jarvis.local.personal.v1"
    private(set) var data: PersonalData

    init() {
        if let stored = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(PersonalData.self, from: stored) {
            data = decoded
        } else {
            data = PersonalData()
        }
    }

    func save() {
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        UserDefaults.standard.set(encoded, forKey: key)
    }

    func addMood(_ mood: String, note: String = "") {
        data.moods.insert(MoodEntry(mood: mood, note: note), at: 0)
        data.moods = Array(data.moods.prefix(100))
        save()
    }

    func addJournal(_ text: String) {
        data.journal.insert(JournalEntry(text: text), at: 0)
        data.journal = Array(data.journal.prefix(100))
        save()
    }

    func addHabit(_ name: String) {
        guard !data.habits.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return }
        data.habits.append(HabitEntry(name: name))
        data.habits = Array(data.habits.prefix(50))
        save()
    }

    func completeHabit(_ name: String) -> Bool {
        guard let index = data.habits.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return false }
        data.habits[index].completedToday = true
        save()
        return true
    }

    func addShoppingItem(_ item: String) {
        guard !data.shopping.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) else { return }
        data.shopping.append(item)
        data.shopping = Array(data.shopping.prefix(100))
        save()
    }

    func removeShoppingItem(_ item: String) -> Bool {
        let before = data.shopping.count
        data.shopping.removeAll { $0.caseInsensitiveCompare(item) == .orderedSame }
        if data.shopping.count != before {
            save()
            return true
        }
        return false
    }

    func clear() {
        data = PersonalData()
        UserDefaults.standard.removeObject(forKey: key)
    }

    func replace(_ newData: PersonalData) {
        data = newData
        save()
    }
}

struct SimpleCalculator {
    static func evaluate(_ expression: String) -> String? {
        let input = expression.replacingOccurrences(of: " ", with: "")
        guard !input.isEmpty, input.count <= 100 else { return nil }
        var values: [Double] = []
        var operators: [Character] = []
        var number = ""

        func precedence(_ op: Character) -> Int { (op == "+" || op == "-") ? 1 : 2 }
        func apply() -> Bool {
            guard values.count >= 2, let op = operators.popLast() else { return false }
            let right = values.removeLast()
            let left = values.removeLast()
            switch op {
            case "+": values.append(left + right)
            case "-": values.append(left - right)
            case "*": values.append(left * right)
            case "/":
                guard right != 0 else { return false }
                values.append(left / right)
            default: return false
            }
            return true
        }

        for character in input {
            if character.isNumber || character == "." {
                number.append(character)
            } else if character == "(" {
                guard number.isEmpty else { return nil }
                operators.append(character)
            } else if character == ")" {
                if !number.isEmpty {
                    guard let value = Double(number) else { return nil }
                    values.append(value)
                    number = ""
                }
                while let top = operators.last, top != "(" {
                    guard apply() else { return nil }
                }
                guard operators.popLast() == "(" else { return nil }
            } else if "+-*/".contains(character) {
                if !number.isEmpty {
                    guard let value = Double(number) else { return nil }
                    values.append(value)
                    number = ""
                }
                while let top = operators.last, top != "(", precedence(top) >= precedence(character) {
                    guard apply() else { return nil }
                }
                operators.append(character)
            } else {
                return nil
            }
        }
        if !number.isEmpty {
            guard let value = Double(number) else { return nil }
            values.append(value)
        }
        while !operators.isEmpty {
            guard operators.last != "(", apply() else { return nil }
        }
        guard values.count == 1, values[0].isFinite else { return nil }
        return String(format: "%.10g", values[0])
    }
}

struct UnitConverter {
    static func convert(_ text: String) -> String? {
        let parts = text.lowercased().split { $0 == " " || $0 == "=" }
        guard parts.count == 3, let value = Double(parts[0]) else { return nil }
        let from = String(parts[1])
        let to = String(parts[2])
        let factors: [String: Double] = [
            "m": 1, "meter": 1, "meters": 1,
            "km": 1_000, "kilometer": 1_000, "kilometers": 1_000,
            "ft": 0.3048, "foot": 0.3048, "feet": 0.3048,
            "mi": 1_609.344, "mile": 1_609.344, "miles": 1_609.344,
            "kg": 1, "kilogram": 1, "kilograms": 1,
            "g": 0.001, "gram": 0.001, "grams": 0.001,
            "lb": 0.45359237, "pound": 0.45359237, "pounds": 0.45359237
        ]
        guard let source = factors[from], let destination = factors[to] else { return nil }
        let result = value * source / destination
        return String(format: "%.6g %@ = %.6g %@", value, from, result, to)
    }
}
