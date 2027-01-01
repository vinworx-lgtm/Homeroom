import AppIntents
import Foundation
import WidgetKit

struct MarkPlannerItemDoneIntent: AppIntent {
    static var title: LocalizedStringResource = "Mark assignment done"
    static var description = IntentDescription("Queue this Canvas assignment as done in Homeroom.")

    @Parameter(title: "Assignment ID") var assignmentID: String

    init() {}

    init(assignmentID: String) {
        self.assignmentID = assignmentID
    }

    func perform() async throws -> some IntentResult {
        guard !assignmentID.isEmpty,
              let defaults = UserDefaults(suiteName: "group.com.example.homeroom") else {
            return .result()
        }
        var pending = defaults.stringArray(forKey: "pendingCompletionIDs") ?? []
        if !pending.contains(assignmentID) { pending.append(assignmentID) }
        defaults.set(pending, forKey: "pendingCompletionIDs")
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
