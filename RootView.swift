import LocalAuthentication
import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance") private var appearance = Appearance.dark
    @AppStorage("accent") private var accent = Accent.purple
    @AppStorage("didCompleteLogin") private var didCompleteLogin = false
    @AppStorage("premiumFaceIDEnabled") private var faceIDEnabled = false
    @AppStorage("stressFreeMode") private var stressFreeMode = false
    @AppStorage("openPremiumPaywall") private var openPremiumPaywall = false
    @State private var isUnlocked = false

    private var requiresLock: Bool { premium.isPremium && faceIDEnabled }

    var body: some View {
        Group {
            if requiresLock && !isUnlocked {
                FaceIDLockView { Task { await unlock() } }
            } else if didCompleteLogin {
                dashboard
            } else {
                LoginView { didCompleteLogin = true }
            }
        }
        .preferredColorScheme(
            appearance == .dark ? .dark : appearance == .light ? .light : nil
        )
        .onAppear {
            appearance.apply()
            if accent.isPremium && !premium.isPremium { accent = .green }
            if !premium.isLoading && !premium.isPremium {
                stressFreeMode = false
                faceIDEnabled = false
            }
        }
        .onChange(of: appearance) { _, new in new.apply() }
        .onChange(of: premium.isLoading) { _, loading in
            if !loading && !premium.isPremium {
                stressFreeMode = false
                faceIDEnabled = false
            }
        }
        .onChange(of: premium.isPremium) { _, enabled in
            if !enabled {
                if accent.isPremium { accent = .green }
                stressFreeMode = false
                faceIDEnabled = false
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { isUnlocked = false }
        }
        .task(id: "\(scenePhase)-\(requiresLock)") {
            if scenePhase == .active && requiresLock { await unlock() }
        }
        .task(id: didCompleteLogin) {
            if didCompleteLogin { await store.refresh() }
        }
        .sheet(isPresented: $openPremiumPaywall) { PremiumPaywallView() }
        .onOpenURL { url in
            if url.host() == "premium" { openPremiumPaywall = true }
        }
    }

    private func unlock() async {
        guard requiresLock else { isUnlocked = true; return }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isUnlocked = true
            return
        }
        do {
            isUnlocked = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock Homeroom Premium"
            )
        } catch {
            isUnlocked = false
        }
    }

    private var dashboard: some View {
        TabView {
            HomeView().tabItem { Label("Home", systemImage: "house.fill") }
            TodoView().tabItem { Label("To-Do", systemImage: "checklist") }
                .badge(stressFreeMode ? 0 : store.todo.filter(\.missing).count)
            GradesView().tabItem { Label("Grades", systemImage: "chart.bar.fill") }
            InboxView().tabItem { Label("Inbox", systemImage: "bell.fill") }
                .badge(store.canvasData.messages.filter(\.unread).count)
            SettingsView().tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .tint(accent.color)
    }
}

private struct FaceIDLockView: View {
    let unlock: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "faceid").font(.system(size: 58)).foregroundStyle(.tint)
            Text("Homeroom is locked").font(.title2.bold())
            Button("Unlock with Face ID", action: unlock).buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
