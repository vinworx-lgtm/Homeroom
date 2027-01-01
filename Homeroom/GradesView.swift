import SwiftUI

struct CourseRow: View {
    let course: Course
    @AppStorage("stressFreeMode") private var stressFreeMode = false

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(course.parts.title).font(.headline)
                if !course.parts.code.isEmpty {
                    Text(course.parts.code).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(stressFreeMode ? "Hidden" : course.average.map { String(format: "%.2f", $0) } ?? "–")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 76, height: 40)
                .background(stressFreeMode ? Color.secondary : gradeColor(course.average),
                            in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct GradesView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            List {
                StatusSection()
                if !store.gradebook.periods.isEmpty {
                    Picker("Marking period", selection: Binding(
                        get: { store.periodChoice.isEmpty ? store.gradebook.period : store.periodChoice },
                        set: { store.periodChoice = $0; Task { await store.refresh() } }
                    )) {
                        ForEach(store.gradebook.periods) { Text($0.label).tag($0.value) }
                    }
                    .pickerStyle(.segmented)
                }
                NavigationLink { GPAView() } label: {
                    IconRow(icon: "chart.bar.fill", title: "Estimated GPA", subtitle: "Weighted and unweighted")
                }
                NavigationLink { GradeInsightsView() } label: {
                    IconRow(icon: "chart.xyaxis.line", title: "Grade Insights", subtitle: "Trends and grade-needed calculator")
                }
                ForEach(store.courses) { course in
                    NavigationLink { CourseView(name: course.name) } label: { CourseRow(course: course) }
                }
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .listRowBackground(Color.clear)
            .navigationTitle("Grades")
            .refreshable { await store.refresh() }
        }
    }
}

struct GPAView: View {
    @Environment(Store.self) private var store
    @AppStorage("advancedBonus") private var advanced = 0.5
    @AppStorage("apBonus") private var ap = 1.0
    @AppStorage("stressFreeMode") private var stressFreeMode = false

    var body: some View {
        @Bindable var store = store
        List {
            Section("This marking period (estimate)") {
                row("Weighted", estimatedGPA(store.courses) { course in
                    let level = store.levels[course.name] ?? 0
                    return level == 2 ? ap : level == 1 ? advanced : 0
                })
                row("Unweighted", estimatedGPA(store.courses) { _ in 0 })
            }
            Section("Class levels") {
                ForEach(store.courses) { course in
                    Picker(course.parts.title, selection: Binding(
                        get: { store.levels[course.name] ?? 0 },
                        set: { store.levels[course.name] = $0 }
                    )) {
                        Text("Regular").tag(0)
                        Text("Advanced").tag(1)
                        Text("AP").tag(2)
                    }
                }
            }
            Section("Extra points (check your district's handbook)") {
                Stepper("Advanced: +\(advanced.formatted())", value: $advanced, in: 0...2, step: 0.25)
                Stepper("AP: +\(ap.formatted())", value: $ap, in: 0...2, step: 0.25)
            }
        }
        .scrollContentBackground(.hidden)
        .background { DashboardBackground() }
        .listRowBackground(Color.clear)
        .navigationTitle("GPA")
    }

    private func row(_ title: String, _ value: Double?) -> some View {
        LabeledContent(title, value: stressFreeMode ? "Hidden" : value.map { String(format: "%.3f", $0) } ?? "–")
    }
}

struct CourseView: View {
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @AppStorage("stressFreeMode") private var stressFreeMode = false
    let name: String
    @State private var category = ""
    @State private var score = 90.0

    var body: some View {
        @Bindable var store = store
        if let course = store.courses.first(where: { $0.name == name }) {
            List {
                CourseRow(course: course)

                Section("Smart What-If Sync") {
                    if premium.isPremium {
                        if let next = store.todo.first(where: { $0.course == store.links[name] }) {
                            Label("Synced next: \(next.title)", systemImage: "arrow.triangle.2.circlepath")
                                .font(.subheadline)
                            if let due = next.due {
                                Text("Due \(due.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if !course.categories.isEmpty {
                            Picker("Category", selection: $category) {
                                ForEach(course.categories) { Text($0.name).tag($0.name) }
                            }
                            Stepper("Practice score: \(Int(score)) / 100",
                                    value: $score, in: 0...100, step: 5)
                            if let result = course.whatIf(category: category, score: score, outOf: 100) {
                                LabeledContent("Estimated average",
                                               value: stressFreeMode ? "Hidden" : String(format: "%.1f%%", result))
                            }
                        } else {
                            Text("Sync the gradebook to use category weights.")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        PremiumFeatureCard(
                            title: "Smart What-If Sync",
                            detail: "Use synced Canvas work and official grade weights"
                        )
                    }
                }
                .onAppear { if category.isEmpty { category = course.categories.first?.name ?? "" } }

                Section("From Canvas") {
                    Picker("Matching course", selection: $store.links[name]) {
                        Text("None").tag(String?.none)
                        ForEach(canvasNames, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    ForEach(store.todo.filter { $0.course == store.links[name] }) { TodoRow(item: $0) }
                }

                Section("Submission Status + Official Grade Matching") {
                    if premium.isPremium {
                        if store.links[name] == nil {
                            Text("Choose a matching Canvas course above to compare submission status.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array(course.assignments.enumerated()), id: \.offset) { _, assignment in
                            let match = matchingItem(for: assignment)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(assignment.name).font(.headline)
                                Text("Official grade: \(stressFreeMode ? "Hidden" : assignment.score.isEmpty ? "Not graded" : "\(assignment.score) / \(assignment.total)")")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Label(status(for: match), systemImage: statusIcon(for: match))
                                    .font(.caption)
                                    .foregroundStyle(match?.missing == true && !stressFreeMode ? Color.red : Color.secondary)
                            }
                            .padding(.vertical, 3)
                        }
                    } else {
                        PremiumFeatureCard(
                            title: "Submission and grade matching",
                            detail: "Compare Canvas submission status with official grades"
                        )
                    }
                }

                Section("Gradebook") {
                    ForEach(Array(course.assignments.enumerated()), id: \.offset) { _, assignment in
                        LabeledContent {
                            Text(stressFreeMode ? "Hidden" :
                                 assignment.score.isEmpty ? "–" : "\(assignment.score) / \(assignment.total)")
                        } label: {
                            Text(assignment.name)
                            Text("\(assignment.category) · \(assignment.due)")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .listRowBackground(Color.clear)
            .navigationTitle(course.parts.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var canvasNames: [String] {
        var names = Set(store.canvasData.items.map(\.course))
        if let linked = store.links[name] { names.insert(linked) }
        return names.sorted()
    }

    private func matchingItem(for assignment: Assignment) -> PlannerItem? {
        guard let linkedCourse = store.links[name] else { return nil }
        let expected = normalized(assignment.name)
        guard !expected.isEmpty else { return nil }
        return store.canvasData.items.first { item in
            guard item.course == linkedCourse else { return false }
            let title = normalized(item.title)
            return title == expected || title.contains(expected) || expected.contains(title)
        }
    }

    private func normalized(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private func status(for item: PlannerItem?) -> String {
        guard let item else { return "No matching Canvas assignment" }
        if item.submitted { return "Submitted in Canvas" }
        if item.missing { return "Missing in Canvas" }
        return "Not submitted"
    }

    private func statusIcon(for item: PlannerItem?) -> String {
        guard let item else { return "questionmark.circle" }
        if item.submitted { return "checkmark.circle.fill" }
        if item.missing { return "exclamationmark.circle.fill" }
        return "clock"
    }
}
