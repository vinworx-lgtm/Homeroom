import ActivityKit
import AppIntents
import SwiftUI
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

struct AssignmentLiveAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var course: String
        var dueAt: Date?
        var submitted: Bool
    }

    var assignmentID: String
}

private struct SharedWidgetSnapshot: Codable {
    var assignmentID: String
    var title: String
    var course: String
    var dueAt: Date?
    var average: Double?
}

private struct HomeroomEntry: TimelineEntry {
    let date: Date
    let isPremium: Bool
    let isQueued: Bool
    let snapshot: SharedWidgetSnapshot?
}

private struct HomeroomProvider: TimelineProvider {
    private let groupID = "group.com.example.homeroom"

    func placeholder(in context: Context) -> HomeroomEntry {
        HomeroomEntry(date: .now, isPremium: true, isQueued: false,
                      snapshot: SharedWidgetSnapshot(assignmentID: "sample", title: "Biology homework",
                                                     course: "Biology", dueAt: .now.addingTimeInterval(3600),
                                                     average: 91.5))
    }

    func getSnapshot(in context: Context, completion: @escaping (HomeroomEntry) -> Void) {
        completion(readEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeroomEntry>) -> Void) {
        let entry = readEntry()
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(30 * 60))))
    }

    private func readEntry() -> HomeroomEntry {
        let defaults = UserDefaults(suiteName: groupID)
        let snapshot = defaults?.data(forKey: "widgetSnapshot")
            .flatMap { try? JSONDecoder().decode(SharedWidgetSnapshot.self, from: $0) }
        let queuedIDs = defaults?.stringArray(forKey: "pendingCompletionIDs") ?? []
        return HomeroomEntry(date: .now, isPremium: defaults?.bool(forKey: "premiumEnabled") ?? false,
                             isQueued: snapshot.map { queuedIDs.contains($0.assignmentID) } ?? false,
                             snapshot: snapshot)
    }
}

private struct HomeroomWidgetView: View {
    let entry: HomeroomEntry

    var body: some View {
        Group {
            if !entry.isPremium {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Homeroom Premium", systemImage: "sparkles").font(.headline)
                    Text("Unlock your live school dashboard.")
                        .font(.caption)
                    Text("Open Homeroom to learn more")
                        .font(.caption2.bold())
                }
                .widgetURL(URL(string: "homeroom://premium"))
            } else if let snapshot = entry.snapshot {
                VStack(alignment: .leading, spacing: 8) {
                    Text("UP NEXT").font(.caption.bold()).foregroundStyle(.secondary)
                    Text(snapshot.title).font(.headline).lineLimit(2)
                    Text(snapshot.course).font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if let dueAt = snapshot.dueAt {
                        Text("Due \(dueAt, style: .relative)").font(.caption)
                    }
                    if let average = snapshot.average {
                        Text("Grade average \(average, format: .number.precision(.fractionLength(1)))%")
                            .font(.caption2)
                    }
                    if !snapshot.assignmentID.isEmpty {
                        if entry.isQueued {
                            Label("Queued to sync", systemImage: "checkmark.circle.fill")
                                .font(.caption2)
                        } else {
                            Button(intent: MarkPlannerItemDoneIntent(assignmentID: snapshot.assignmentID)) {
                                Label("Mark done", systemImage: "checkmark.circle")
                                    .font(.caption2)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .widgetURL(URL(string: "homeroom://"))
            } else {
                Text("Sign in to sync your school data.")
                    .font(.caption)
                    .widgetURL(URL(string: "homeroom://"))
            }
        }
        .padding()
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct HomeroomWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HomeroomWidgets", provider: HomeroomProvider()) { entry in
            HomeroomWidgetView(entry: entry)
        }
        .configurationDisplayName("Homeroom")
        .description("See your next assignment and current grade average.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct AssignmentLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AssignmentLiveAttributes.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                Text(context.attributes.assignmentID.isEmpty ? "Assignment" : context.state.course)
                    .font(.caption).foregroundStyle(.secondary)
                Text(context.state.title).font(.headline).lineLimit(2)
                Label(context.state.submitted ? "Submitted" : "Not submitted",
                      systemImage: context.state.submitted ? "checkmark.circle.fill" : "clock")
                    .font(.caption)
                if let dueAt = context.state.dueAt {
                    Text("Due \(dueAt, style: .relative)").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.08))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.submitted ? "checkmark.circle.fill" : "book.closed")
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.submitted ? "Submitted" : "Due \(context.state.dueAt?.formatted(date: .abbreviated, time: .shortened) ?? "soon")")
                        .font(.caption)
                }
            } compactLeading: {
                Image(systemName: context.state.submitted ? "checkmark.circle.fill" : "book.closed")
            } compactTrailing: {
                Text(context.state.dueAt.map { $0.formatted(.relative(presentation: .numeric)) } ?? "School")
                    .font(.caption2)
            } minimal: {
                Image(systemName: context.state.submitted ? "checkmark.circle.fill" : "book.closed")
            }
        }
    }
}

@main
struct HomeroomWidgetsBundle: WidgetBundle {
    var body: some Widget {
        HomeroomWidgets()
        AssignmentLiveActivityWidget()
    }
}
