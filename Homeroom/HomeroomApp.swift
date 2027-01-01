import SwiftUI

@main
struct HomeroomApp: App {
    @State private var store = Store()
    @State private var premium = PremiumStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(premium)
        }
    }
}
