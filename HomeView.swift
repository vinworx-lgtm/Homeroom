import Charts
import SwiftUI

struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @AppStorage("nickname") private var nickname = ""
    @State private var web: WebTarget?
    @State private var showingPaywall = false
    @State private var showingBellSchedule = false
    @State private var showingGrades = false

    private var overallAverage: Double? {
        let values = store.courses.compactMap(\.average)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private var trendPoints: [DashboardTrendPoint] {
        store.gradeSnapshots.compactMap { snapshot in
            let values = Array(snapshot.averages.values)
            guard !values.isEmpty else { return nil }
            let average = values.reduce(0, +) / Double(values.count)
            return DashboardTrendPoint(date: snapshot.capturedAt, average: average)
        }
        .sorted { $0.date < $1.date }
    }

    private var feedEntries: [DashboardFeedEntry] {
        let assignmentEntries = store.todo
            .compactMap { item -> (PlannerItem, Date)? in
                guard let due = item.due else { return nil }
                return (item, due)
            }
            .sorted { lhs, rhs in
                let lhsOverdue = lhs.1 < .now
                let rhsOverdue = rhs.1 < .now
                if lhsOverdue != rhsOverdue { return lhsOverdue }
                return lhsOverdue ? lhs.1 > rhs.1 : lhs.1 < rhs.1
            }
            .prefix(5)
            .map { item, due in
                let urgency: AssignmentUrgency
                if due < .now {
                    urgency = .overdue
                } else if Calendar.current.isDateInToday(due) {
                    urgency = .today
                } else {
                    urgency = .upcoming
                }
                return DashboardFeedEntry(
                    id: "assignment-\(item.id)",
                    kind: .assignment,
                    title: "Assignment Due",
                    subject: item.title,
                    course: item.course,
                    detail: item.missing ? "Canvas marks this assignment missing." : "",
                    date: due,
                    urgency: urgency,
                    link: item.link
                )
            }

        let gradeEntries = store.gradeUpdates.prefix(5).map { update in
            let courseName = store.courses.first(where: { $0.name == update.course })?.parts.title ?? update.course
            let scoreChange = "\(update.previousScore) → \(update.updatedScore)"
            let percentage = update.percentage.map { " · \($0.formatted(.number.precision(.fractionLength(1))))%" } ?? ""
            let total = update.total.isEmpty ? "" : " / \(update.total)"
            return DashboardFeedEntry(
                id: "grade-\(update.id.uuidString)",
                kind: .grade,
                title: "Grade Updated",
                subject: update.assignment,
                course: courseName,
                detail: "\(scoreChange)\(total)\(percentage)",
                date: update.changedAt,
                urgency: nil,
                link: nil
            )
        }

        let noticeEntries = store.canvasData.activity.map { notice in
            let normalizedType = (notice.type ?? "").lowercased()
            let icon = notice.announcement
                ? "megaphone.fill"
                : (normalizedType.contains("file") || normalizedType.contains("material")
                   ? "doc.text.fill"
                   : "bubble.left.and.bubble.right.fill")
            return DashboardFeedEntry(
                id: "notice-\(notice.id)",
                kind: .courseUpdate,
                title: notice.announcement ? "Course Announcement" : "Course Update",
                subject: notice.title,
                course: notice.course.isEmpty ? (notice.type ?? "Canvas") : notice.course,
                detail: notice.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                date: notice.date,
                urgency: nil,
                link: notice.link,
                icon: icon
            )
        }

        let calendarEntries = store.canvasData.items
            .filter { $0.type == "calendar_event" }
            .compactMap { event -> DashboardFeedEntry? in
                guard let date = event.due else { return nil }
                return DashboardFeedEntry(
                    id: "event-\(event.id)",
                    kind: .courseUpdate,
                    title: "Upcoming Academic Event",
                    subject: event.title,
                    course: event.course.isEmpty ? "Canvas Calendar" : event.course,
                    detail: "",
                    date: date,
                    urgency: nil,
                    link: event.link,
                    icon: "calendar",
                    isUpcomingEvent: true
                )
            }

        let courseEntries = (noticeEntries + calendarEntries)
            .sorted { lhs, rhs in
                if lhs.isUpcomingEvent != rhs.isUpcomingEvent { return lhs.isUpcomingEvent }
                if lhs.isUpcomingEvent {
                    return (lhs.date ?? .distantFuture) < (rhs.date ?? .distantFuture)
                }
                return (lhs.date ?? .distantPast) > (rhs.date ?? .distantPast)
            }
            .prefix(5)

        return assignmentEntries + gradeEntries + courseEntries
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    DashboardHeader(
                        greeting: greeting,
                        markingPeriod: store.gradebook.period,
                        onRefresh: { Task { await store.refresh() } }
                    )

                    if store.isRefreshing || !store.errors.isEmpty {
                        DashboardSyncStatus(isRefreshing: store.isRefreshing, error: store.errors.first)
                    } else if let updated = store.updated {
                        Text("SYNCED \(updated.formatted(date: .omitted, time: .shortened))")
                            .font(.caption2.weight(.semibold))
                            .tracking(1)
                            .foregroundStyle(.secondary)
                    }

                    DashboardGradeHero(
                        average: overallAverage,
                        courseCount: store.courses.count,
                        trendPoints: trendPoints,
                        isPremium: premium.isPremium
                    )

                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 12) {
                            NextAssignmentPanel(item: store.todo.first)
                            DaySummaryPanel(
                                assignments: store.todo.count,
                                unread: store.canvasData.messages.filter(\.unread).count
                            )
                        }
                        VStack(spacing: 12) {
                            NextAssignmentPanel(item: store.todo.first)
                            DaySummaryPanel(
                                assignments: store.todo.count,
                                unread: store.canvasData.messages.filter(\.unread).count
                            )
                        }
                    }

                    DashboardFeedPreview(entries: feedEntries) { entry in
                        if entry.kind == .grade {
                            showingGrades = true
                        } else if let link = entry.link, let target = WebTarget(link) {
                            web = target
                        } else if let canvasURL = store.canvasURL {
                            web = WebTarget(canvasURL.absoluteString)
                        }
                    }

                    DashboardCourseCarousel(courses: store.canvasData.courses) { link in
                        web = WebTarget(link)
                    }

                    DashboardSchoolLinks(hacURL: store.hacURL) { path in
                        guard let hacURL = store.hacURL else { return }
                        web = WebTarget(hacURL.absoluteString + path)
                    } onBellSchedule: {
                        showingBellSchedule = true
                    }

                    PremiumDashboardBanner(isPremium: premium.isPremium) {
                        showingPaywall = true
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 120)
            }
            .background { DashboardBackground() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showingBellSchedule) { BellView() }
            .navigationDestination(isPresented: $showingGrades) { GradesView() }
            .refreshable { await store.refresh() }
            .sheet(item: $web) { WebSheet(url: $0.url) }
            .sheet(isPresented: $showingPaywall) { PremiumPaywallView() }
        }
    }

    private var greeting: String {
        let name = nickname.isEmpty ? store.canvasData.name : nickname
        return name.isEmpty ? "Welcome back" : "Hi, \(name)"
    }
}

private struct DashboardSyncStatus: View {
    let isRefreshing: Bool
    let error: String?

    var body: some View {
        DashboardPanel {
            HStack(spacing: 10) {
                if isRefreshing {
                    ProgressView()
                    Text("Syncing Canvas and grades…")
                        .font(.subheadline)
                } else {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error ?? "Some school data could not sync.")
                        .font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct DashboardHeader: View {
    let greeting: String
    let markingPeriod: String
    let onRefresh: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Label("HOMEROOM", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .tracking(2)
                    .foregroundStyle(.tint)
                Text(greeting)
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(markingPeriod.isEmpty ? "Track. Plan. Achieve." : markingPeriod)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(width: 46, height: 46)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.15)))
            }
            .accessibilityLabel("Sync school data")
        }
    }
}

private struct DashboardTrendPoint: Identifiable {
    let date: Date
    let average: Double
    var id: Date { date }
}

private struct DashboardGradeHero: View {
    let average: Double?
    let courseCount: Int
    let trendPoints: [DashboardTrendPoint]
    let isPremium: Bool

    var body: some View {
        DashboardPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("OVERALL GRADE")
                            .font(.caption.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(.secondary)
                        Text(average.map { String(format: "%.1f%%", $0) } ?? "—")
                            .font(.system(size: 42, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                        Text(courseCount == 1 ? "Across 1 class" : "Across \(courseCount) classes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chart.xyaxis.line")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 44, height: 44)
                        .background(.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                }

                if trendPoints.count > 1 {
                    Chart(trendPoints.suffix(8)) { point in
                        AreaMark(
                            x: .value("Sync date", point.date),
                            y: .value("Grade", point.average)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.purple.opacity(0.38), Color.blue.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Sync date", point.date),
                            y: .value("Grade", point.average)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(Color.purple)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        PointMark(
                            x: .value("Sync date", point.date),
                            y: .value("Grade", point.average)
                        )
                        .foregroundStyle(Color.white)
                        .symbolSize(24)
                    }
                    .chartYScale(domain: 0...100)
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .frame(height: 78)
                    .accessibilityLabel("Visual grade trend")
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .foregroundStyle(.tint)
                        Text(isPremium
                             ? "Keep syncing to build your grade trend."
                             : "Premium unlocks visual grade trends.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 44)
                }

                NavigationLink {
                    GradeInsightsView()
                } label: {
                    HStack {
                        Text("Grade trend")
                        Spacer()
                        Text(isPremium ? "View insights" : "Premium")
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct NextAssignmentPanel: View {
    let item: PlannerItem?

    var body: some View {
        DashboardPanel {
            VStack(alignment: .leading, spacing: 12) {
                Label("NEXT DUE", systemImage: "calendar")
                    .font(.caption.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(.tint)
                if let item {
                    Text(item.title)
                        .font(.headline)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(item.course)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let due = item.due {
                        Text(due.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(due < .now && item.missing ? .orange : .secondary)
                    }
                } else {
                    Text("Nothing due")
                        .font(.headline)
                    Text("Your next assignment will show here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        }
    }
}

private struct DaySummaryPanel: View {
    let assignments: Int
    let unread: Int

    var body: some View {
        DashboardPanel {
            VStack(alignment: .leading, spacing: 12) {
                Label("YOUR DAY", systemImage: "sun.max")
                    .font(.caption.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(.tint)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(assignments)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("to do")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider().overlay(.white.opacity(0.1))
                Label("\(unread) unread", systemImage: "bell.badge")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        }
    }
}

private enum DashboardFeedKind {
    case assignment
    case grade
    case courseUpdate

    var tint: Color {
        switch self {
        case .assignment: .red
        case .grade: .green
        case .courseUpdate: .purple
        }
    }

    var icon: String {
        switch self {
        case .assignment: "calendar.badge.exclamationmark"
        case .grade: "checkmark.circle.fill"
        case .courseUpdate: "megaphone.fill"
        }
    }
}

private enum AssignmentUrgency {
    case overdue
    case today
    case upcoming

    var title: String {
        switch self {
        case .overdue: "OVERDUE"
        case .today: "DUE TODAY"
        case .upcoming: "UPCOMING"
        }
    }

    var tint: Color {
        switch self {
        case .overdue, .today: .red
        case .upcoming: .orange
        }
    }
}

private struct DashboardFeedEntry: Identifiable {
    let id: String
    let kind: DashboardFeedKind
    let title: String
    let subject: String
    let course: String
    let detail: String
    let date: Date?
    let urgency: AssignmentUrgency?
    let link: String?
    var icon: String? = nil
    var isUpcomingEvent = false
}

private struct DashboardFeedPreview: View {
    let entries: [DashboardFeedEntry]
    let onOpen: (DashboardFeedEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Unified Action Feed")
            if entries.isEmpty {
                DashboardPanel {
                    Label("Canvas assignments, grade changes, and course updates will appear here.", systemImage: "tray")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(entries) { entry in
                        DashboardFeedRow(entry: entry) {
                            onOpen(entry)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: entries.map(\.id))
            }
        }
    }
}

private struct DashboardFeedRow: View {
    let entry: DashboardFeedEntry
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DashboardPanel {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: entry.icon ?? entry.kind.icon)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(entry.kind.tint)
                        .frame(width: 40, height: 40)
                        .background(entry.kind.tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(entry.title)
                                .font(.caption.weight(.bold))
                                .tracking(0.4)
                                .foregroundStyle(entry.kind.tint)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if let urgency = entry.urgency {
                                Text(urgency.title)
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .tracking(0.5)
                                    .foregroundStyle(urgency.tint)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(urgency.tint.opacity(0.13), in: Capsule())
                            }
                        }

                        Text(entry.subject)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(entry.course)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        if !entry.detail.isEmpty {
                            Text(entry.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }

                        HStack(spacing: 5) {
                            Image(systemName: entry.kind == .assignment ? "clock" : "clock.arrow.circlepath")
                                .font(.caption2)
                            if let date = entry.date {
                                Text(entry.kind == .assignment
                                     ? "Due \(date.formatted(date: .abbreviated, time: .shortened))"
                                     : date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2.weight(.medium))
                            } else {
                                Text("Date unavailable")
                                    .font(.caption2.weight(.medium))
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                    }
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this item in Canvas or Grades.")
    }
}

private struct DashboardCourseCarousel: View {
    let courses: [CanvasCourse]
    let onOpen: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Your Classes")
            if courses.isEmpty {
                DashboardPanel {
                    Label("Sign in to Canvas to see your classes.", systemImage: "books.vertical")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(courses) { course in
                            Button { onOpen(course.link) } label: {
                                VStack(alignment: .leading, spacing: 14) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(Color(hex: course.color))
                                        .frame(width: 34, height: 4)
                                    Text(course.name)
                                        .font(.headline)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                    Label("\(course.unread)", systemImage: "bell")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(15)
                                .frame(width: 165, height: 132, alignment: .leading)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 20)
                                        .strokeBorder(.white.opacity(0.12))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

private struct DashboardSchoolLinks: View {
    let hacURL: URL?
    let onOpen: (String) -> Void
    let onBellSchedule: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "School Tools")
            DashboardPanel {
                VStack(spacing: 4) {
                    Button(action: onBellSchedule) {
                        IconRow(icon: "bell.fill", title: "Bell Schedule", subtitle: "Track your periods")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    tool("calendar", "Attendance", "View your absences", "Content/Attendance/MonthlyView.aspx")
                    tool("list.bullet.rectangle", "Class Schedule", "View your classes", "Content/Student/Classes.aspx")
                    tool("doc.text", "Progress Report", "Interim progress", "Content/Student/InterimProgress.aspx")
                    tool("graduationcap", "Report Card", "Official grades", "Content/Student/ReportCards.aspx")
                }
            }
        }
    }

    @ViewBuilder
    private func tool(_ icon: String, _ title: String, _ subtitle: String, _ path: String) -> some View {
        if hacURL != nil {
            Button { onOpen(path) } label: {
                IconRow(icon: icon, title: title, subtitle: subtitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct PremiumDashboardBanner: View {
    let isPremium: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                Image(systemName: isPremium ? "checkmark.seal.fill" : "sparkles")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 15))
                VStack(alignment: .leading, spacing: 4) {
                    Text(isPremium ? "Premium is on" : "Make your school day easier")
                        .font(.headline)
                    Text(isPremium
                         ? "Grade insights, widgets, and more are ready."
                         : "Explore grade trends, custom themes, and live updates.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.78))
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.42, green: 0.22, blue: 0.9),
                             Color(red: 0.16, green: 0.36, blue: 0.86),
                             Color(red: 0.12, green: 0.19, blue: 0.5)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.22))
            }
            .shadow(color: .purple.opacity(0.25), radius: 22, y: 10)
        }
        .buttonStyle(.plain)
    }
}

struct BellView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var start = Date.now
    @State private var end = Date.now.addingTimeInterval(3000)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = minutes(context.date)
            List {
                Section("Today") {
                    ForEach(store.bells) { bell in
                        LabeledContent {
                            if now >= bell.start && now < bell.end {
                                Text("\(bell.end - now) min left").bold()
                            }
                        } label: {
                            Text(bell.name)
                            Text("\(clock(bell.start)) – \(clock(bell.end))")
                        }
                    }
                    .onDelete { store.bells.remove(atOffsets: $0) }
                }
                Section("Add a period") {
                    TextField("Name", text: $name)
                    DatePicker("Starts", selection: $start, displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: $end, displayedComponents: .hourAndMinute)
                    Button("Add") {
                        let new = BellPeriod(name: name, start: minutes(start), end: minutes(end))
                        store.bells = (store.bells + [new]).sorted { $0.start < $1.start }
                        name = ""
                    }
                    .disabled(name.isEmpty || minutes(end) <= minutes(start))
                }
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .listRowBackground(Color.clear)
        }
        .navigationTitle("Bell Schedule")
    }

    private func minutes(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private func clock(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}
