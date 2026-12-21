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

        // A plain Window, not the Settings scene: openSettings fails silently when called
        // from a MenuBarExtra menu (the window is created but never shown), while
        // openWindow works there, as "Open PomoTrack" shows.
        Window("Settings", id: SettingsView.windowID) {
            SettingsView()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .commands {
            // Keeps PomoTrack > Settings... and Cmd + , pointing at this window.
            CommandGroup(replacing: .appSettings) {
                OpenSettingsButton().keyboardShortcut(",")
            }
        }
    }
}

/// Opens the Settings window and brings the app forward, so it never opens behind
/// the frontmost app (the menu bar menu can be used while another app is in front).
struct OpenSettingsButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Settings...") {
            openWindow(id: SettingsView.windowID)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

struct MenuBarLabel: View {
    @EnvironmentObject var store: CounterStore

    var body: some View {
        if let c = store.activeCounter {
            Image(systemName: c.state != .running ? "pause.circle" : c.isStopwatch ? "stopwatch" : "timer")
            Text(c.clockText(at: store.now)).monospacedDigit()
        } else {
            Image(systemName: "timer")
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var store: CounterStore
    @Environment(\.openWindow) private var openWindow
    @AppStorage(PomodoroSettings.focusKey) private var focusMinutes = PomodoroSettings.defaultFocus

    private var focus: Int { PomodoroSettings.clamp(focusMinutes, to: PomodoroSettings.focusRange) }

    var body: some View {
        if let c = store.activeCounter {
            Text("\(c.name): \(c.clockText(at: store.now))")
            if c.state == .running {
                Button("Pause") { store.pause(c.id) }
            } else {
                Button("Resume") { store.start(c.id) }
            }
            if c.isStopwatch {
                Button("Stop") { store.stop(c.id) }
            }
            Divider()
        }
        Button("Start \(focus) min Pomodoro") {
            let c = store.add(name: "Pomodoro", minutes: focus)
            store.start(c.id)
            store.focusRequest = c.id
        }
        Button("Start Stopwatch") {
            let c = store.addStopwatch(name: "Stopwatch")
            store.start(c.id)
            store.focusRequest = c.id
        }
        Button("Open PomoTrack") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        OpenSettingsButton()
        Divider()
        Button("Quit PomoTrack") { NSApp.terminate(nil) }
    }
}
