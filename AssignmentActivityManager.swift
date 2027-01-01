import ActivityKit
import Foundation

@MainActor
enum AssignmentActivityManager {
    static func start(for item: PlannerItem) throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        for activity in Activity<AssignmentLiveAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }

        let attributes = AssignmentLiveAttributes(assignmentID: item.id)
        let state = AssignmentLiveAttributes.ContentState(
            title: item.title,
            course: item.course,
            dueAt: item.due,
            submitted: item.submitted
        )
        let content = ActivityContent(state: state, staleDate: item.due)
        _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
    }

    static func endAll() async {
        for activity in Activity<AssignmentLiveAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func refresh(items: [PlannerItem]) async {
        let itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        for activity in Activity<AssignmentLiveAttributes>.activities {
            guard let item = itemsByID[activity.attributes.assignmentID] else { continue }
            let state = AssignmentLiveAttributes.ContentState(
                title: item.title,
                course: item.course,
                dueAt: item.due,
                submitted: item.submitted
            )
            await activity.update(ActivityContent(state: state, staleDate: item.due))
            if item.submitted {
                await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(60)))
            }
        }
    }
}
