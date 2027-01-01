import SwiftUI

private enum LoginPortal: String, CaseIterable, Identifiable {
    case canvas
    case hac

    var id: String { rawValue }
}

struct LoginView: View {
    @Environment(Store.self) private var store
    let onContinue: () -> Void

    @State private var portal: LoginPortal = .canvas
    @State private var login: WebTarget?

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "graduationcap.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(.tint)
                        Text("Welcome to Homeroom")
                            .font(.largeTitle.bold())
                        Text("Sign in to your school portal to sync your classes and assignments.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 12)
                    .listRowBackground(Color.clear)
                }

                Section("School portal") {
                    Picker("Portal", selection: $portal) {
                        Text("Canvas").tag(LoginPortal.canvas)
                        Text("Home Access Center").tag(LoginPortal.hac)
                    }
                    .pickerStyle(.segmented)

                    TextField(
                        portal == .canvas ? "Canvas school address" : "HAC login page address",
                        text: addressBinding
                    )
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    TextField("Username", text: usernameBinding)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("Password", text: passwordBinding)
                        .textContentType(.password)

                    Button(portal == .canvas ? "Sign in to Canvas" : "Sign in to Home Access Center") {
                        login = WebTarget(activeURL?.absoluteString,
                                          username: activeUsername,
                                          password: activePassword)
                    }
                    .disabled(activeURL == nil || activeUsername.isEmpty || activePassword.isEmpty)
                }

                Section {
                    Button("Continue to Homeroom", action: onContinue)
                        .frame(maxWidth: .infinity)
                } footer: {
                    Text("You can add or change either portal later in Settings.")
                }
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .listRowBackground(Color.clear)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $login, onDismiss: { Task { await store.refresh() } }) {
                WebSheet(url: $0.url, username: $0.username, password: $0.password)
            }
        }
    }

    private var addressBinding: Binding<String> {
        Binding(
            get: { portal == .canvas ? store.canvasAddress : store.hacAddress },
            set: { if portal == .canvas { store.canvasAddress = $0 } else { store.hacAddress = $0 } }
        )
    }

    private var usernameBinding: Binding<String> {
        Binding(
            get: { portal == .canvas ? store.canvasUsername : store.hacUsername },
            set: { if portal == .canvas { store.canvasUsername = $0 } else { store.hacUsername = $0 } }
        )
    }

    private var passwordBinding: Binding<String> {
        Binding(
            get: { portal == .canvas ? store.canvasPassword : store.hacPassword },
            set: { if portal == .canvas { store.canvasPassword = $0 } else { store.hacPassword = $0 } }
        )
    }

    private var activeUsername: String {
        portal == .canvas ? store.canvasUsername : store.hacUsername
    }

    private var activePassword: String {
        portal == .canvas ? store.canvasPassword : store.hacPassword
    }

    private var activeURL: URL? {
        portal == .canvas ? store.canvasLoginURL : store.hacLoginURL
    }
}
