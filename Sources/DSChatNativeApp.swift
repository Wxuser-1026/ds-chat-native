import SwiftUI

@main
struct DSChatNativeApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var store: ChatStore

    init() {
        let settings = AppSettings()
        _settings = StateObject(wrappedValue: settings)
        _store = StateObject(wrappedValue: ChatStore(settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(store)
        }
    }
}
