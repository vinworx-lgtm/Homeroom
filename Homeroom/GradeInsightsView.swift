import Charts
import SwiftUI

struct GradeInsightsView: View {
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @State private var selectedCourse = ""
    @State private var targetAverage = 90.0
    @State private var category = ""
    @State private var outOf = 100.0

    private var course: Course? {
        store.courses.first(where: { $0.name == selectedCourse }) ?? store.courses.first
    }

    private var selectedCategory: String {
        if course?.categories.contains(where: { $0.name == category }) == true { return category }
        return course?.categories.first?.name ?? ""
    }

    var body: some View {
        Group {
            if premium.isPremium {
                insights
            } else {
                List {
                    PremiumFeatureCard(
                        title: "Unlock Grade Insights",
                        detail: "See visual trends and calculate the score you need"
                    )
                }
                .scrollContentBackground(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .background { DashboardBackground() }
        .navigationTitle("Grade Insights")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if selectedCourse.isEmpty { selectedCourse = store.courses.first?.name ?? "" }
        }
    }

    private var insights: some View {
        List {
            Section("Visual Grade Trends") {
                if store.gradeSnapshots.filter({ $0.averages[selectedCourse] != nil }).count < 2 {
                    ContentUnavailableView(
                        "Not enough grade history yet",
                        systemImage: "chart.xyaxis.line",
                        description: Text("Homeroom records a point when your synced grades change. Keep syncing to build your trend.")
                    )
                } else {
                    Chart {
                        ForEach(store.gradeSnapshots) { snapshot in
                            if let average = snapshot.averages[selectedCourse] {
                                LineMark(
                                    x: .value("Sync date", snapshot.capturedAt),
                                    y: .value("Average", average)
                                )
                                .interpolationMethod(.catmullRom)
                                PointMark(
                                    x: .value("Sync date", snapshot.capturedAt),
                                    y: .value("Average", average)
                                )
                            }
                        }
                    }
                    .chartYScale(domain: 0...100)
                    .frame(height: 220)
                    Picker("Class", selection: $selectedCourse) {
                        ForEach(store.courses) { course in
                            Text(course.parts.title).tag(course.name)
                        }
                    }
                }
            }

            Section {
                if let course, !course.categories.isEmpty {
                    Picker("Class", selection: $selectedCourse) {
                        ForEach(store.courses) { course in Text(course.parts.title).tag(course.name) }
                    }
                    Picker("Category", selection: $category) {
                        ForEach(course.categories) { Text($0.name).tag($0.name) }
                    }
                    Slider(value: $targetAverage, in: 50...100, step: 1) {
                        Text("Target average")
                    }
                    LabeledContent("Target average", value: "\(Int(targetAverage))%")
                    Stepper("Assignment is worth \(Int(outOf)) points",
                            value: $outOf, in: 1...500, step: 5)
                    if let needed = course.gradeNeeded(
                        category: selectedCategory,
                        targetAverage: targetAverage,
                        outOf: outOf
                    ) {
                        LabeledContent("Score needed", value: "\(needed.formatted(.number.precision(.fractionLength(1)))) / \(Int(outOf))")
                        if needed > outOf {
                            Text("This target would need more than the assignment’s available points.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("This class does not have enough category data for this calculation.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Sync a gradebook with categories to calculate a needed score.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Grade Needed")
            } footer: {
                Text("This is an estimate based on the school’s current category weights. Check your official gradebook for final results.")
            }
        }
        .scrollContentBackground(.hidden)
        .listRowBackground(Color.clear)
    }
}

extension Course {
    func gradeNeeded(category: String, targetAverage: Double, outOf: Double) -> Double? {
        guard outOf > 0,
              let currentAverage = average,
              let selected = categories.first(where: { $0.name == category }),
              selected.weight > 0,
              selected.max + outOf > 0 else { return nil }

        let used = categories.filter { $0.max > 0 && $0.weight > 0 }
        let totalWeight = used.reduce(0) { $0 + $1.weight }
        guard totalWeight > 0,
              let currentWeighted = Self.weighted(categories) else { return nil }
        let otherWeightedPoints = used
            .filter { $0.name != selected.name }
            .reduce(0) { $0 + $1.points / $1.max * $1.weight }
        let desiredWeighted = targetAverage - currentAverage + currentWeighted
        let neededCategoryPercent = (desiredWeighted * totalWeight - otherWeightedPoints) / selected.weight
        let score = neededCategoryPercent / 100 * (selected.max + outOf) - selected.points
        return max(0, score)
    }
}
