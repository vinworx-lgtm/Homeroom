import ActivityKit
import Foundation

struct AssignmentLiveAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var course: String
        var dueAt: Date?
        var submitted: Bool
    }

    var assignmentID: String
}
