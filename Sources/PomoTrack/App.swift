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
        Button("Start 25 min Pomodoro") {
            let c = store.add(name: "Pomodoro", minutes: 25)
            store.start(c.id)
            store.focusRequest = c.id
        }
        Button("Open PomoTrack") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Quit PomoTrack") { NSApp.terminate(nil) }
    }
}
