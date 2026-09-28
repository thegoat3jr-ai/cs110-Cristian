import Foundation

struct StudentAssignment: Codable, Identifiable {
    let id: UUID
    let course: String
    let title: String
    let dueDate: Date?
    var isComplete: Bool

    init(course: String, title: String, dueDate: Date? = nil) {
        id = UUID()
        self.course = course
        self.title = title
        self.dueDate = dueDate
        isComplete = false
    }
}

struct StudentCourse: Codable, Identifiable {
    let id: UUID
    let name: String
    var currentGrade: Double?
    var targetGrade: Double?

    init(name: String, currentGrade: Double? = nil, targetGrade: Double? = nil) {
        id = UUID()
        self.name = name
        self.currentGrade = currentGrade
        self.targetGrade = targetGrade
    }
}

struct StudentData: Codable {
    var assignments: [StudentAssignment] = []
    var courses: [StudentCourse] = []
}

final class LocalStudentStore {
    private let key = "jarvis.local.student.v1"
    private(set) var data: StudentData

    init() {
        if let stored = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(StudentData.self, from: stored) {
            data = decoded
        } else {
            data = StudentData()
        }
    }

    func save() {
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        UserDefaults.standard.set(encoded, forKey: key)
    }

    func addAssignment(course: String, title: String, dueDate: Date? = nil) {
        data.assignments.append(StudentAssignment(course: course, title: title, dueDate: dueDate))
        data.assignments = Array(data.assignments.suffix(200))
        save()
    }

    func addCourse(_ name: String) {
        guard !data.courses.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return }
        data.courses.append(StudentCourse(name: name))
        save()
    }

    func clear() {
        data = StudentData()
        UserDefaults.standard.removeObject(forKey: key)
    }

    func replace(_ newData: StudentData) {
        data = newData
        save()
    }
}

struct StudentGradeCalculator {
    static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty, values.allSatisfy({ $0 >= 0 && $0 <= 100 }) else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    static func requiredScore(current: Double, target: Double, completedWeight: Double, remainingWeight: Double) -> Double? {
        guard current >= 0, current <= 100, target >= 0, target <= 100,
              completedWeight >= 0, remainingWeight > 0,
              abs(completedWeight + remainingWeight - 100) < 0.01 else { return nil }
        return (target - current * completedWeight / 100) * 100 / remainingWeight
    }
}
