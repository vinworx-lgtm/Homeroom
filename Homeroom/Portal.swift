import SwiftUI
import WebKit

enum PortalError: LocalizedError {
    case signedOut(String)
    case page(String)
    var errorDescription: String? {
        switch self {
        case .signedOut(let name): return "Sign in to \(name) in Settings."
        case .page(let message): return message
        }
    }
}

/// A hidden web view that reuses the cookies from the sign-in screen,
/// then runs JavaScript on the school's own site.
@MainActor
final class Portal: NSObject, WKNavigationDelegate {
    private let web: WKWebView
    private var waiting: CheckedContinuation<Void, Error>?
    private var busy = false

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.navigationDelegate = self
    }

    func run(
        on url: URL,
        name: String,
        script: String,
        arguments: [String: Any] = [:],
        username: String = "",
        password: String = ""
    ) async throws -> String {
        // One page load at a time.
        while busy { try await Task.sleep(for: .milliseconds(100)) }
        busy = true
        defer { busy = false }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            waiting = c
            web.load(URLRequest(url: url, timeoutInterval: 30))
        }

        guard web.url?.host() == url.host() else { throw PortalError.signedOut(name) }
        if try await hasVisiblePasswordField() {
            guard !username.isEmpty, !password.isEmpty else { throw PortalError.signedOut(name) }
            try await signInIfNeeded(username: username, password: password, host: url.host(), name: name)
        }

        let result: Any?
        do {
            result = try await web.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: .defaultClient)
        } catch let error as NSError {
            guard let message = error.userInfo["WKJavaScriptExceptionMessage"] as? String else { throw error }
            throw PortalError.page("\(name): \(message)")
        }
        guard let text = result as? String, text != "SIGNED_OUT" else { throw PortalError.signedOut(name) }
        return text
    }

    private func hasVisiblePasswordField() async throws -> Bool {
        let result = try await web.callAsyncJavaScript(
            """
            [...document.querySelectorAll('input[type="password"]')]
                .some(field => field.offsetParent !== null)
            """,
            arguments: [:],
            in: nil,
            contentWorld: .defaultClient
        )
        return result as? Bool ?? false
    }

    private func signInIfNeeded(username: String, password: String, host: String?, name: String) async throws {
        guard web.url?.host() == host else { throw PortalError.signedOut(name) }

        let result = try await web.callAsyncJavaScript(
            """
            const passwordField = [...document.querySelectorAll('input[type="password"]')]
                .find(field => field.offsetParent !== null);
            const usernameField = [...document.querySelectorAll(
                'input[autocomplete="username"], input[type="text"], input[type="email"], input[type="tel"]'
            )].find(field => field.offsetParent !== null);
            if (!passwordField || !usernameField || !passwordField.form) return false;

            const setValue = (field, value) => {
                const setter = Object.getOwnPropertyDescriptor(
                    HTMLInputElement.prototype, 'value').set;
                setter.call(field, value);
                field.dispatchEvent(new Event('input', { bubbles: true }));
                field.dispatchEvent(new Event('change', { bubbles: true }));
            };
            const form = passwordField.form;
            setValue(usernameField, username);
            setValue(passwordField, password);
            setTimeout(() => {
                const submit = [...form.querySelectorAll(
                    'button[type="submit"], input[type="submit"]'
                )].find(button => button.offsetParent !== null);
                if (submit) submit.click();
                else form.requestSubmit();
            }, 0);
            return true;
            """,
            arguments: ["username": username, "password": password],
            in: nil,
            contentWorld: .defaultClient
        )

        guard result as? Bool == true else { throw PortalError.signedOut(name) }
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(250))
            guard web.url?.host() == host else { throw PortalError.signedOut(name) }
            guard let stillSigningIn = try? await hasVisiblePasswordField() else { continue }
            if !stillSigningIn { return }
        }
        throw PortalError.signedOut(name)
    }

    private func finish(_ error: Error?) {
        // A page that redirects mid-load reports "cancelled"; wait for the next page.
        if (error as? URLError)?.code == .cancelled { return }
        if let error { waiting?.resume(throwing: error) } else { waiting?.resume() }
        waiting = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(nil) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(error) }
}

/// Visible browser that shares the app's sign-in.
struct WebView: UIViewRepresentable {
    let url: URL
    let username: String
    let password: String

    func makeCoordinator() -> Coordinator {
        var loginHosts = Set<String>()
        if let host = url.host() { loginHosts.insert(host) }
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let targetDomain = components.queryItems?.first(where: { $0.name == "target_domain" })?.value,
           let targetHost = URL(string: targetDomain)?.host {
            loginHosts.insert(targetHost)
        }
        return Coordinator(loginHosts: loginHosts, username: username, password: password)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: config)
        web.uiDelegate = context.coordinator
        web.navigationDelegate = context.coordinator
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKUIDelegate, WKNavigationDelegate {
        private let loginHosts: Set<String>
        private let username: String
        private let password: String
        private var attemptedAutoSignIn = false

        init(loginHosts: Set<String>, username: String, password: String) {
            self.loginHosts = loginHosts
            self.username = username
            self.password = password
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !attemptedAutoSignIn,
                  !username.isEmpty,
                  !password.isEmpty,
                  loginHosts.contains(webView.url?.host() ?? "") else { return }
            attemptedAutoSignIn = true
            Task { @MainActor in
                _ = try? await webView.callAsyncJavaScript(
                    """
                    const passwordField = [...document.querySelectorAll('input[type="password"]')]
                        .find(field => field.offsetParent !== null);
                    if (!passwordField) return false;
                    const usernameField =
                        document.querySelector('input[autocomplete="username"]') ??
                        [...document.querySelectorAll('input:not([type="password"])')]
                            .find(field => ['text', 'email', 'tel'].includes(field.type) &&
                                           field.offsetParent !== null);
                    if (!usernameField) return false;
                    const setValue = (field, value) => {
                        const setter = Object.getOwnPropertyDescriptor(
                            HTMLInputElement.prototype, 'value').set;
                        setter.call(field, value);
                        field.dispatchEvent(new Event('input', { bubbles: true }));
                        field.dispatchEvent(new Event('change', { bubbles: true }));
                    };
                    setValue(usernameField, username);
                    setValue(passwordField, password);
                    const form = passwordField.form;
                    if (!form) return false;
                    setTimeout(() => {
                        const submit = [...form.querySelectorAll(
                            'button[type="submit"], input[type="submit"]'
                        )].find(button => button.offsetParent !== null);
                        if (submit) submit.click();
                        else form.requestSubmit();
                    }, 0);
                    return true;
                    """,
                    arguments: ["username": username, "password": password],
                    in: nil,
                    contentWorld: .defaultClient
                )
            }
        }

        // School sign-in buttons often open a new window; keep them in this one.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            webView.load(navigationAction.request)
            return nil
        }
    }
}
