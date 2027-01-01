import SwiftUI

enum Appearance: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: String { rawValue }

    /// Applied to the window so sheets follow it too.
    @MainActor func apply() {
        let style: UIUserInterfaceStyle = self == .light ? .light : self == .dark ? .dark : .unspecified
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

enum Accent: String, CaseIterable, Identifiable {
    case green = "Green", blue = "Blue", purple = "Purple", orange = "Orange"
    case rose = "Rose", ocean = "Ocean", midnight = "Midnight", gold = "Gold"

    var id: String { rawValue }
    var isPremium: Bool { [.rose, .ocean, .midnight, .gold].contains(self) }

    var color: Color {
        switch self {
        case .green: return .green
        case .blue: return .blue
        case .purple: return .purple
        case .orange: return .orange
        case .rose: return .pink
        case .ocean: return .teal
        case .midnight: return .indigo
        case .gold: return .yellow
        }
    }
}

struct DashboardBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color.black,
                       Color(red: 0.012, green: 0.008, blue: 0.024),
                       Color.black]
                    : [Color(red: 0.91, green: 0.93, blue: 1.0),
                       Color(red: 0.96, green: 0.94, blue: 1.0),
                       Color(red: 0.9, green: 0.93, blue: 0.99)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if colorScheme != .dark {
                Circle()
                    .fill(Color.purple.opacity(0.13))
                    .frame(width: 330, height: 330)
                    .blur(radius: 100)
                    .offset(x: 160, y: -330)
                Circle()
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: 300, height: 300)
                    .blur(radius: 100)
                    .offset(x: -180, y: 120)
                Circle()
                    .fill(Color.pink.opacity(0.06))
                    .frame(width: 260, height: 260)
                    .blur(radius: 105)
                    .offset(x: 180, y: 430)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct DashboardPanel<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                colorScheme == .dark ? Color(red: 0.035, green: 0.035, blue: 0.04) : Color.white.opacity(0.38),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.5),
                        lineWidth: 1
                    )
            }
            .shadow(color: colorScheme == .dark ? .clear : Color.purple.opacity(0.06), radius: 20, y: 10)
    }
}

struct DashboardSectionHeading: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(.primary)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            }
        }
    }
}

extension Color {
    /// "#2D6DA8" from Canvas; falls back to gray.
    init(hex: String?) {
        guard let hex, hex.count == 7, let v = Int(hex.dropFirst(), radix: 16) else { self = .gray; return }
        self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

func gradeColor(_ average: Double?) -> Color {
    guard let a = average else { return .gray }
    return a >= 90 ? .green : a >= 80 ? .blue : a >= 70 ? .orange : .red
}

struct WebTarget: Identifiable {
    let url: URL
    let username: String
    let password: String
    var id: URL { url }

    init?(_ text: String?, username: String = "", password: String = "") {
        guard let text, let url = URL(string: text) else { return nil }
        self.url = url
        self.username = username
        self.password = password
    }
}

/// A page shown inside the app, already signed in.
struct WebSheet: View {
    let url: URL
    var username = ""
    var password = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WebView(url: url, username: username, password: password)
                .navigationTitle(url.host() ?? "")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct StatusSection: View {
    @Environment(Store.self) private var store

    var body: some View {
        Section {
            ForEach(store.errors, id: \.self) { Label($0, systemImage: "exclamationmark.triangle") }
            if store.isRefreshing {
                ProgressView("Updating…")
            } else if let updated = store.updated {
                Text("Updated \(updated.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

struct IconRow: View {
    let icon: String
    let title: String
    let subtitle: String
    @AppStorage("accent") private var accent = Accent.purple

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(accent.color, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading) {
                Text(title).font(.headline).foregroundStyle(Color.primary)
                Text(subtitle).font(.caption).foregroundStyle(Color.secondary)
            }
        }
    }
}
