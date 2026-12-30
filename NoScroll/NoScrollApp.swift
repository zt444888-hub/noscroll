import SwiftUI

@main
struct NoScrollApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var store = StoreManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
