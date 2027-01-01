import Foundation

// MARK: Canvas

struct CanvasCourse: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var color: String?
    var link: String
    var unread: Int
}

struct PlannerItem: Codable, Identifiable, Hashable {
    var id: String
    var type: String
    var plannableId: String
    var overrideId: String?
    var title: String
    var course: String
    var due: Date?
    var submitted: Bool
    var done: Bool
    var missing: Bool
    var link: String?
}

struct Notice: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var course: String
    var date: Date?
    var link: String?
    var announcement: Bool
    var type: String? = nil
    var detail: String? = nil
}

struct Message: Codable, Identifiable, Hashable {
    var id: String
    var subject: String
    var preview: String
    var course: String
    var date: Date?
    var unread: Bool
}

struct GradeUpdate: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var course: String
    var assignment: String
    var previousScore: String
    var updatedScore: String
    var total: String
    var changedAt: Date = .now

    var percentage: Double? {
        let normalizedScore = updatedScore.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalizedScore.hasSuffix("%") {
            return Double(normalizedScore.dropLast().replacingOccurrences(of: ",", with: ""))
        }
        guard let score = Double(normalizedScore.replacingOccurrences(of: ",", with: "")),
              let totalPoints = Double(total.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")),
              totalPoints > 0 else { return nil }
        return score / totalPoints * 100
    }
}

struct CanvasData: Codable {
    var name = ""
    var courses: [CanvasCourse] = []
    var items: [PlannerItem] = []
    var activity: [Notice] = []
    var messages: [Message] = []
}

// MARK: Home Access Center

struct MarkingPeriod: Codable, Identifiable, Hashable {
    var value: String
    var label: String
    var id: String { value }
}

struct Assignment: Codable, Hashable {
    var name: String
    var category: String
    var due: String
    var score: String
    var total: String
}

struct Category: Codable, Hashable, Identifiable {
    var name: String
    var points: Double
    var max: Double
    var weight: Double
    var id: String { name }
}

struct Course: Codable, Identifiable, Hashable {
    var name: String
    var average: Double?
    var assignments: [Assignment]
    var categories: [Category]
    var id: String { name }

    /// "ABC123 - 2   Biology S1" -> ("Biology S1", "ABC123 - 2")
    var parts: (title: String, code: String) {
        guard let match = name.wholeMatch(of: #/(\S+\s*-\s*\d+)\s+(.+)/#) else { return (name, "") }
        return (String(match.2), String(match.1))
    }

    /// Applies the change from a hypothetical score to the district's own average.
    func whatIf(category: String, score: Double, outOf: Double) -> Double? {
        guard let average, outOf > 0 else { return nil }
        var changed = categories
        guard let i = changed.firstIndex(where: { $0.name == category }) else { return nil }
        changed[i].points += score
        changed[i].max += outOf
        guard let before = Self.weighted(categories), let after = Self.weighted(changed) else { return nil }
        return average + (after - before)
    }

    static func weighted(_ cats: [Category]) -> Double? {
        let used = cats.filter { $0.max > 0 && $0.weight > 0 }
        let totalWeight = used.reduce(0) { $0 + $1.weight }
        guard totalWeight > 0 else { return nil }
        return used.reduce(0) { $0 + $1.points / $1.max * $1.weight } / totalWeight * 100
    }
}

struct Gradebook: Codable {
    var periods: [MarkingPeriod] = []
    var period = ""
    var courses: [Course] = []
}

struct GradeSnapshot: Codable, Identifiable {
    var capturedAt: Date
    var period: String
    var averages: [String: Double]
    var id: Date { capturedAt }
}

// MARK: GPA and bell schedule

/// Estimate on a 4.0 scale. `bonus` is added for advanced classes that are passing.
func estimatedGPA(_ courses: [Course], bonus: (Course) -> Double) -> Double? {
    let points = courses.compactMap { course -> Double? in
        guard let average = course.average else { return nil }
        let base: Double
        switch average.rounded() {
        case 90...: base = 4
        case 80..<90: base = 3
        case 70..<80: base = 2
        default: return 0
        }
        return base + bonus(course)
    }
    return points.isEmpty ? nil : points.reduce(0, +) / Double(points.count)
}

struct BellPeriod: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var start: Int  // minutes after midnight
    var end: Int
}
