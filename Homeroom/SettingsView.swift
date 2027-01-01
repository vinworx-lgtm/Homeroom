import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(PremiumStore.self) private var premium
    @AppStorage("appearance") private var appearance = Appearance.dark
    @AppStorage("accent") private var accent = Accent.purple
    @AppStorage("nickname") private var nickname = ""
    @AppStorage("stressFreeMode") private var stressFreeMode = false
    @AppStorage("premiumFaceIDEnabled") private var faceIDEnabled = false
    @State private var login: WebTarget?
    @State private var showingPaywall = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section("Look") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Color theme", selection: $accent) {
                        ForEach(Accent.allCases) { theme in
                            Text(theme.isPremium ? "\(theme.rawValue) ✦" : theme.rawValue).tag(theme)
                        }
                    }
                    .onChange(of: accent) { old, new in
                        if new.isPremium && !premium.isPremium {
                            accent = old
                            showingPaywall = true
                        }
                    }
                    TextField("Name to greet you by", text: $nickname)
                }
                premiumSection
                Section("Canvas") {
                    address("yourschool.instructure.com", text: $store.canvasAddress)
                    TextField("Username", text: $store.canvasUsername)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $store.canvasPassword)
                        .textContentType(.password)
                    Button("Sign in to Canvas") {
                        login = WebTarget(store.canvasURL?.absoluteString,
                                          username: store.canvasUsername, password: store.canvasPassword)
                    }
                    .disabled(store.canvasURL == nil)
                }
                Section("Home Access Center") {
                    address("Paste your HAC login page address", text: $store.hacAddress)
                    TextField("Username", text: $store.hacUsername)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $store.hacPassword)
                        .textContentType(.password)
                    Button("Sign in to HAC") {
                        login = WebTarget(store.hacURL?.absoluteString,
                                          username: store.hacUsername, password: store.hacPassword)
                    }
                    .disabled(store.hacURL == nil)
                }
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .listRowBackground(Color.clear)
            .navigationTitle("Settings")
            .sheet(item: $login, onDismiss: { Task { await store.refresh() } }) {
                WebSheet(url: $0.url, username: $0.username, password: $0.password)
            }
            .sheet(isPresented: $showingPaywall) { PremiumPaywallView() }
        }
    }

    @ViewBuilder
    private var premiumSection: some View {
        if premium.isPremium {
            Section("Homeroom Premium") {
                Toggle("Stress-Free Mode", isOn: $stressFreeMode)
                Toggle("Lock with Face ID", isOn: $faceIDEnabled)
                Text("Premium is active. Your Canvas sign-in session stays on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Manage Premium") { showingPaywall = true }
            }
        } else {
            Section("Homeroom Premium") {
                PremiumFeatureCard(
                    title: "Unlock Premium features",
                    detail: "Grade trends, custom themes, Face ID, widgets, and more"
                )
                Button("View purchase options") { showingPaywall = true }
            }
        }
    }

    private func address(_ prompt: String, text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}
