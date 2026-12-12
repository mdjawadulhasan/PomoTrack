import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Keep running in the menu bar after the window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct PomoTrackApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = CounterStore()

    init() {
        PomodoroSettings.registerDefaults()
    }

    var body: some Scene {
        Window("PomoTrack", id: "main") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 780, minHeight: 540)
        }
        .defaultSize(width: 960, height: 660)

        MenuBarExtra {
            MenuBarContent().environmentObject(store)
        } label: {
            MenuBarLabel().environmentObject(store)
        }

        Settings {
            SettingsView()
        }
    }
}

struct MenuBarLabel: View {
    @EnvironmentObject var store: CounterStore

    var body: some View {
        if let c = store.activeCounter {
            Image(systemName: c.state == .running ? "timer" : "pause.circle")
            Text(Fmt.clock(c.remaining(at: store.now))).monospacedDigit()
        } else {
            Image(systemName: "timer")
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var store: CounterStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage(PomodoroSettings.focusKey) private var focusMinutes = PomodoroSettings.defaultFocus

    private var focus: Int { PomodoroSettings.clamp(focusMinutes, to: PomodoroSettings.focusRange) }

    var body: some View {
        if let c = store.activeCounter {
            Text("\(c.name): \(Fmt.clock(c.remaining(at: store.now)))")
            if c.state == .running {
                Button("Pause") { store.pause(c.id) }
            } else {
                Button("Resume") { store.start(c.id) }
            }
            Divider()
        }
        Button("Start \(focus) min Pomodoro") {
            let c = store.add(name: "Pomodoro", minutes: focus)
            store.start(c.id)
            store.focusRequest = c.id
        }
        Button("Open PomoTrack") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Settings...") {
            // Bring the app forward, or Settings can open behind the frontmost app.
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        Divider()
        Button("Quit PomoTrack") { NSApp.terminate(nil) }
    }
}
