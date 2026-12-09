import SwiftUI

@main
struct DiskCleanApp: App {
    @StateObject private var state = AppState()

    init() {
        if Headless.active { NSApplication.shared.setActivationPolicy(.prohibited) }
    }

    var body: some Scene {
        WindowGroup("DiskClean", id: "main") {
            MainWindow().environmentObject(state)
        }
        .defaultSize(width: 900, height: 600)

        MenuBarExtra {
            CompactPanel().environmentObject(state)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "internaldrive")
                Text(state.menuTitle)
            }
        }
        .menuBarExtraStyle(.window)
    }
}
