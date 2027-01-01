import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class Store {
    var canvasData = CanvasData()
    var gradebook = Gradebook()
    var errors: [String] = []
    var isRefreshing = false
    var updated: Date?
    var gradeSnapshots: [GradeSnapshot] = Store.savedGradeSnapshots()
    var gradeUpdates: [GradeUpdate] = Store.savedGradeUpdates()
    /// Marking period picked by the user; empty means the current one.
    var periodChoice = ""

    var canvasAddress: String = UserDefaults.standard.string(forKey: "canvas")
        ?? "https://iad.login.instructure.com/discovery/8249ddf1-a710-45d2-8fef-562cf1442df1?target_domain=https%3A%2F%2Ffisd.instructure.com" {
        didSet { UserDefaults.standard.set(canvasAddress, forKey: "canvas") }
    }
    var hacAddress: String = UserDefaults.standard.string(forKey: "hac")
        ?? "https://hac.friscoisd.org/HomeAccess/Account/LogOn?ReturnUrl=%2fHomeAccess%2fHome%2fWeekView" {
        didSet { UserDefaults.standard.set(hacAddress, forKey: "hac") }
    }
    var canvasUsername: String = CredentialVault.load(for: "canvas")?.username ?? "" {
        didSet { persistCredentials(for: "canvas", username: canvasUsername, password: canvasPassword) }
    }
    var canvasPassword: String = CredentialVault.load(for: "canvas")?.password ?? "" {
        didSet { persistCredentials(for: "canvas", username: canvasUsername, password: canvasPassword) }
    }
    var hacUsername: String = CredentialVault.load(for: "hac")?.username ?? "" {
        didSet { persistCredentials(for: "hac", username: hacUsername, password: hacPassword) }
    }
    var hacPassword: String = CredentialVault.load(for: "hac")?.password ?? "" {
        didSet { persistCredentials(for: "hac", username: hacUsername, password: hacPassword) }
    }
    /// HAC class name -> Canvas course name.
    var links: [String: String] = UserDefaults.standard.dictionary(forKey: "links") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(links, forKey: "links") }
    }
    /// HAC class name -> 0 regular, 1 advanced, 2 AP.
    var levels: [String: Int] = UserDefaults.standard.dictionary(forKey: "levels") as? [String: Int] ?? [:] {
        didSet { UserDefaults.standard.set(levels, forKey: "levels") }
    }
    var bells: [BellPeriod] = Store.savedBells() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(bells), forKey: "bells") }
    }

    private var refreshAgain = false
    private let canvas = Portal()
    private let hac = Portal()

    private struct Cache: Codable { var canvas: CanvasData; var gradebook: Gradebook; var updated: Date? }
    private let cacheURL = URL.documentsDirectory.appending(path: "cache.json")

    init() {
        guard let data = try? Data(contentsOf: cacheURL),
              let cache = try? JSONDecoder().decode(Cache.self, from: data) else { return }
        canvasData = cache.canvas
        gradebook = cache.gradebook
        updated = cache.updated
    }

    private func persistCredentials(for portal: String, username: String, password: String) {
        do {
            if username.isEmpty && password.isEmpty {
                try CredentialVault.delete(for: portal)
            } else {
                try CredentialVault.save(PortalCredentials(username: username, password: password), for: portal)
            }
        } catch {
            errors.append(error.localizedDescription)
        }
    }

    private static func savedGradeSnapshots() -> [GradeSnapshot] {
        guard let data = UserDefaults.standard.data(forKey: "gradeSnapshots") else { return [] }
        return (try? JSONDecoder().decode([GradeSnapshot].self, from: data)) ?? []
    }

    private static func savedGradeUpdates() -> [GradeUpdate] {
        guard let data = UserDefaults.standard.data(forKey: "gradeUpdates") else { return [] }
        return (try? JSONDecoder().decode([GradeUpdate].self, from: data)) ?? []
    }

    private func recordGradeUpdates(from old: Gradebook, to new: Gradebook) {
        guard !old.courses.isEmpty, !old.period.isEmpty, old.period == new.period else { return }
        var changes: [GradeUpdate] = []

        for newCourse in new.courses {
            guard let oldCourse = old.courses.first(where: { $0.name == newCourse.name }) else { continue }
            for newAssignment in newCourse.assignments {
                let assignmentName = newAssignment.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let newScore = newAssignment.score.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !assignmentName.isEmpty, !newScore.isEmpty,
                      let oldAssignment = oldCourse.assignments.first(where: {
                          $0.name == newAssignment.name && $0.category == newAssignment.category
                      }) else { continue }

                let oldScore = oldAssignment.score.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !oldScore.isEmpty, !Self.scoresMatch(oldScore, newScore) else { continue }
                changes.append(
                    GradeUpdate(
                        course: newCourse.name,
                        assignment: assignmentName,
                        previousScore: oldScore,
                        updatedScore: newScore,
                        total: newAssignment.total
                    )
                )
            }
        }

        guard !changes.isEmpty else { return }
        gradeUpdates.insert(contentsOf: changes, at: 0)
        if gradeUpdates.count > 100 { gradeUpdates.removeLast(gradeUpdates.count - 100) }
        if let data = try? JSONEncoder().encode(gradeUpdates) {
            UserDefaults.standard.set(data, forKey: "gradeUpdates")
        }
    }

    private static func scoresMatch(_ lhs: String, _ rhs: String) -> Bool {
        let first = lhs.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let second = rhs.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let firstNumber = Double(first), let secondNumber = Double(second) {
            return firstNumber == secondNumber
        }
        return first.caseInsensitiveCompare(second) == .orderedSame
    }

    private func recordGradeSnapshot() {
        let averages = Dictionary(
            uniqueKeysWithValues: gradebook.courses.compactMap { course in
                course.average.map { (course.name, $0) }
            }
        )
        guard !averages.isEmpty else { return }
        if let latest = gradeSnapshots.last,
           latest.period == gradebook.period,
           latest.averages == averages,
           Date.now.timeIntervalSince(latest.capturedAt) < 3_600 {
            return
        }
        gradeSnapshots.append(GradeSnapshot(capturedAt: .now, period: gradebook.period, averages: averages))
        if gradeSnapshots.count > 365 { gradeSnapshots.removeFirst(gradeSnapshots.count - 365) }
        if let data = try? JSONEncoder().encode(gradeSnapshots) {
            UserDefaults.standard.set(data, forKey: "gradeSnapshots")
        }
    }

    private static func savedBells() -> [BellPeriod] {
        guard let data = UserDefaults.standard.data(forKey: "bells") else { return [] }
        return (try? JSONDecoder().decode([BellPeriod].self, from: data)) ?? []
    }

    var courses: [Course] { gradebook.courses }

    var todo: [PlannerItem] {
        canvasData.items.filter { $0.type != "calendar_event" && !$0.submitted && !$0.done }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    var canvasLoginURL: URL? {
        Self.parse(canvasAddress)
    }

    var hacLoginURL: URL? {
        Self.parse(hacAddress)
    }

    var canvasURL: URL? {
        guard let address = canvasLoginURL else { return nil }
        if let components = URLComponents(url: address, resolvingAgainstBaseURL: false),
           let targetDomain = components.queryItems?.first(where: { $0.name == "target_domain" })?.value,
           let targetURL = URL(string: targetDomain),
           targetURL.scheme == "https",
           let targetHost = targetURL.host {
            return URL(string: "https://\(targetHost)/")
        }
        guard let host = address.host() else { return nil }
        return URL(string: "https://\(host)/")
    }

    var hacURL: URL? {
        guard let parts = hacLoginURL, let host = parts.host() else { return nil }
        let folder = parts.pathComponents.dropFirst().first ?? "HomeAccess"
        return URL(string: "https://\(host)/\(folder)/")
    }

    private static func parse(_ text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        return URL(string: t.contains("://") ? t : "https://" + t)
    }

    func refresh() async {
        guard !isRefreshing else { refreshAgain = true; return }
        isRefreshing = true
        repeat {
            refreshAgain = false
            errors = []
            async let a: Void = loadCanvas()
            async let b: Void = loadHAC()
            _ = await (a, b)
            await AssignmentActivityManager.refresh(items: canvasData.items)
            await processWidgetCompletionRequests()
        } while refreshAgain
        let sources = [canvasURL, hacURL].compactMap { $0 }.count
        if errors.count < sources { updated = .now }
        save()
        updateWidgetSnapshot()
        isRefreshing = false
    }

    func setDone(_ item: PlannerItem, _ done: Bool) async -> Bool {
        guard let url = canvasURL else { return false }
        do {
            _ = try await canvas.run(
                on: url,
                name: "Canvas",
                script: completeScript,
                arguments: [
                    "type": item.type, "plannableId": item.plannableId,
                    "overrideId": item.overrideId ?? "", "done": done
                ],
                username: canvasUsername,
                password: canvasPassword
            )
            await refresh()
            return true
        } catch {
            errors = [error.localizedDescription]
            return false
        }
    }

    private func processWidgetCompletionRequests() async {
        guard let defaults = UserDefaults(suiteName: "group.com.example.homeroom") else { return }
        var pending = defaults.stringArray(forKey: "pendingCompletionIDs") ?? []
        guard !pending.isEmpty else { return }

        for id in pending {
            guard let item = canvasData.items.first(where: { $0.id == id }) else { continue }
            let completed: Bool
            if item.done {
                completed = true
            } else {
                completed = await setDone(item, true)
            }
            if completed { pending.removeAll { $0 == id } }
        }
        defaults.set(pending, forKey: "pendingCompletionIDs")
    }

    private struct WidgetSnapshot: Codable {
        var assignmentID: String
        var title: String
        var course: String
        var dueAt: Date?
        var average: Double?
    }

    private func updateWidgetSnapshot() {
        let next = todo.first
        let snapshot = WidgetSnapshot(
            assignmentID: next?.id ?? "",
            title: next?.title ?? "No upcoming assignments",
            course: next?.course ?? "Canvas",
            dueAt: next?.due,
            average: gradebook.courses.first(where: { $0.average != nil })?.average
        )
        guard let data = try? JSONEncoder().encode(snapshot),
              let defaults = UserDefaults(suiteName: "group.com.example.homeroom") else { return }
        defaults.set(data, forKey: "widgetSnapshot")
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func save() {
        let cache = Cache(canvas: canvasData, gradebook: gradebook, updated: updated)
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheURL, options: [.atomic, .completeFileProtection])
        }
    }

    private func loadCanvas() async {
        guard let url = canvasURL else { return }
        do {
            let start = Date.now.addingTimeInterval(-30 * 86_400).formatted(.iso8601)
            let json = try await canvas.run(
                on: url,
                name: "Canvas",
                script: canvasScript,
                arguments: ["start": start],
                username: canvasUsername,
                password: canvasPassword
            )
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            canvasData = try decoder.decode(CanvasData.self, from: Data(json.utf8))
        } catch {
            errors.append(error.localizedDescription)
        }
    }

    private func loadHAC() async {
        guard let url = hacURL else { return }
        do {
            let json = try await hac.run(
                on: url,
                name: "Home Access Center",
                script: hacScript,
                arguments: ["root": url.absoluteString, "period": periodChoice],
                username: hacUsername,
                password: hacPassword
            )
            let refreshedGradebook = try JSONDecoder().decode(Gradebook.self, from: Data(json.utf8))
            recordGradeUpdates(from: gradebook, to: refreshedGradebook)
            gradebook = refreshedGradebook
            recordGradeSnapshot()
        } catch {
            errors.append(error.localizedDescription)
        }
    }
}
