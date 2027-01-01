import SwiftUI

struct TodoRow: View {
    let item: PlannerItem
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @AppStorage("stressFreeMode") private var stressFreeMode = false
    @State private var web: WebTarget?

    var body: some View {
        HStack(spacing: 12) {
            Button { web = WebTarget(item.link) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.course).font(.caption).foregroundStyle(Color.secondary)
                    Text(item.title).foregroundStyle(Color.primary)
                    if let due = item.due {
                        Text(due.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(item.missing && !stressFreeMode ? Color.red : Color.secondary)
                    }
                }
                Spacer()
            }
            Button { Task { await store.setDone(item, !item.done) } } label: {
                Image(systemName: item.done ? "checkmark.square.fill" : "square").font(.title2)
            }
            .accessibilityLabel(item.done ? "Mark not done" : "Mark done")

            if premium.isPremium {
                Button {
                    do {
                        try AssignmentActivityManager.start(for: item)
                    } catch {
                        store.errors.append(error.localizedDescription)
                    }
                } label: {
                    Image(systemName: "livephoto")
                }
                .accessibilityLabel("Track assignment on the Lock Screen")
            }
        }
        .buttonStyle(.borderless)
        .sheet(item: $web) { WebSheet(url: $0.url) }
    }
}

struct TodoView: View {
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @AppStorage("stressFreeMode") private var stressFreeMode = false
    @State private var calendar = false
    @State private var day = Date.now

    var body: some View {
        NavigationStack {
            List {
                StatusSection()
                if !premium.isPremium {
                    PremiumFeatureCard(
                        title: "Live assignment status",
                        detail: "Put a submission countdown on your Lock Screen and Dynamic Island"
                    )
                }
                Picker("View", selection: $calendar) {
                    Text("List").tag(false)
                    Text("Calendar").tag(true)
                }
                .pickerStyle(.segmented)

                if calendar {
                    DatePicker("Day", selection: $day, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    let due = store.canvasData.items.filter {
                        $0.due.map { Calendar.current.isDate($0, inSameDayAs: day) } ?? false
                    }
                    Section("Due this day") {
                        if due.isEmpty { Text("Nothing due").foregroundStyle(.secondary) }
                        ForEach(due) { TodoRow(item: $0) }
                    }
                } else if stressFreeMode {
                    Section("Your work") {
                        if store.todo.isEmpty { Text("Nothing to show").foregroundStyle(.secondary) }
                        ForEach(store.todo) { TodoRow(item: $0) }
                    }
                } else {
                    let past = store.todo.filter { $0.missing || ($0.due ?? .distantFuture) < .now }
                    let next = store.todo.filter { !$0.missing && ($0.due ?? .distantFuture) >= .now }
                    if !past.isEmpty {
                        Section("Past due") { ForEach(past) { TodoRow(item: $0) } }
                    }
                    Section("Coming up") {
                        if next.isEmpty { Text("Nothing to show").foregroundStyle(.secondary) }
                        ForEach(next) { TodoRow(item: $0) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .listRowBackground(Color.clear)
            .navigationTitle("To-Do")
            .refreshable { await store.refresh() }
        }
    }
}
