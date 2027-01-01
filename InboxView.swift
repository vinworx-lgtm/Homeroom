import SwiftUI

struct InboxView: View {
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @State private var messages = false
    @State private var showAll = false
    @State private var showPaywall = false
    @State private var web: WebTarget?

    var body: some View {
        NavigationStack {
            List {
                StatusSection()
                if showAll && premium.isPremium {
                    unifiedFeed
                } else if showAll {
                    PremiumFeatureCard(
                        title: "Unified Action Feed",
                        detail: "Combine assignments, Canvas notices, and messages"
                    )
                } else {
                    Picker("Show", selection: $messages) {
                        Text("Notifications").tag(false)
                        Text("Messages").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if messages {
                        if store.canvasData.messages.isEmpty {
                            Text("No messages").foregroundStyle(.secondary)
                        }
                        ForEach(store.canvasData.messages) { message in
                            Button { web = url("conversations") } label: {
                                row(message.unread ? "envelope.badge" : "envelope", message.course,
                                    message.subject, message.preview, message.date)
                            }
                        }
                    } else {
                        ForEach(store.canvasData.activity) { notice in
                            Button { web = WebTarget(notice.link) } label: {
                                row(notice.announcement ? "megaphone" : "doc.text", notice.course,
                                    notice.title, "", notice.date)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .listRowBackground(Color.clear)
            .navigationTitle(showAll ? "Action Feed" : "Inbox")
            .toolbar {
                ToolbarItemGroup {
                    Button {
                        if premium.isPremium {
                            showAll.toggle()
                        } else {
                            showPaywall = true
                        }
                    } label: {
                        Image(systemName: showAll ? "tray.full.fill" : "rectangle.stack.badge.sparkles")
                    }
                    .accessibilityLabel(premium.isPremium ? "Toggle unified action feed" : "Unlock unified action feed")
                    Button { web = url("conversations") } label: { Image(systemName: "square.and.pencil") }
                        .accessibilityLabel("Write a message")
                        .disabled(store.canvasURL == nil)
                }
            }
            .refreshable { await store.refresh() }
            .sheet(item: $web) { WebSheet(url: $0.url) }
            .sheet(isPresented: $showPaywall) { PremiumPaywallView() }
        }
    }

    @ViewBuilder
    private var unifiedFeed: some View {
        Section("Assignments") {
            if store.todo.isEmpty { Text("Nothing due").foregroundStyle(.secondary) }
            ForEach(Array(store.todo.prefix(6))) { TodoRow(item: $0) }
        }
        Section("Notifications") {
            if store.canvasData.activity.isEmpty { Text("No notifications").foregroundStyle(.secondary) }
            ForEach(Array(store.canvasData.activity.prefix(6))) { notice in
                Button { web = WebTarget(notice.link) } label: {
                    row(notice.announcement ? "megaphone" : "doc.text", notice.course,
                        notice.title, "", notice.date)
                }
            }
        }
        Section("Messages") {
            if store.canvasData.messages.isEmpty { Text("No messages").foregroundStyle(.secondary) }
            ForEach(Array(store.canvasData.messages.prefix(6))) { message in
                Button { web = url("conversations") } label: {
                    row(message.unread ? "envelope.badge" : "envelope", message.course,
                        message.subject, message.preview, message.date)
                }
            }
        }
    }

    private func url(_ path: String) -> WebTarget? {
        WebTarget(store.canvasURL.map { $0.absoluteString + path })
    }

    private func row(_ icon: String, _ course: String, _ title: String, _ preview: String, _ date: Date?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
            VStack(alignment: .leading, spacing: 3) {
                Text(course).font(.caption).foregroundStyle(Color.secondary)
                Text(title).font(.headline).foregroundStyle(Color.primary)
                if !preview.isEmpty { Text(preview).lineLimit(2).foregroundStyle(Color.secondary) }
                if let date {
                    Text(date.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption).foregroundStyle(Color.secondary)
                }
            }
        }
    }
}
