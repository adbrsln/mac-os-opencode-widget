import SwiftUI

@main
struct OpenCodeTrackerApp: App {
    @State private var statsProvider = StatsProvider()

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            DetailView()
                .environment(statsProvider)
                .task {
                    statsProvider.startPolling()
                }
        } label: {
            MenuBarView()
                .environment(statsProvider)
        }
        .menuBarExtraStyle(.window)
    }
}
