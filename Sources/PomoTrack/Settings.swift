import SwiftUI

/// Where settings are read from: UserDefaults in the app, a plain dictionary in tests.
protocol SettingsSource {
    func object(forKey key: String) -> Any?
}

extension UserDefaults: SettingsSource {}

/// User-adjustable Pomodoro lengths. Stored in UserDefaults (the app's preferences file),
/// apart from the timer files, and never hold usage data. Changes apply to new timers only.
enum PomodoroSettings {
    static let focusKey = "focusMinutes"
    static let breakKey = "breakMinutes"
    static let autoStartBreakKey = "autoStartBreak"

    static let defaultFocus = 25
    static let defaultBreak = 5
    static let defaultAutoStartBreak = true
    static let focusRange = Counter.minuteRange
    static let breakRange = 1...60

    /// Focus length in minutes. Missing or damaged values (e.g. from `defaults write`)
    /// fall back to the default or are clamped into range.
    static func focusMinutes(_ d: any SettingsSource = UserDefaults.standard) -> Int {
        minutes(d, focusKey, fallback: defaultFocus, in: focusRange)
    }

    static func breakMinutes(_ d: any SettingsSource = UserDefaults.standard) -> Int {
        minutes(d, breakKey, fallback: defaultBreak, in: breakRange)
    }

    static func autoStartBreak(_ d: any SettingsSource = UserDefaults.standard) -> Bool {
        d.object(forKey: autoStartBreakKey) as? Bool ?? defaultAutoStartBreak
    }

    /// Call once at launch so @AppStorage and code reading UserDefaults agree on defaults.
    static func registerDefaults(_ d: UserDefaults = .standard) {
        d.register(defaults: [
            focusKey: defaultFocus,
            breakKey: defaultBreak,
            autoStartBreakKey: defaultAutoStartBreak,
        ])
    }

    static func clamp(_ m: Int, to r: ClosedRange<Int>) -> Int {
        min(max(m, r.lowerBound), r.upperBound)
    }

    /// Reads with object(forKey:), not integer(forKey:), which returns 0 for a missing key.
    private static func minutes(_ d: any SettingsSource, _ key: String, fallback: Int, in r: ClosedRange<Int>) -> Int {
        guard let m = d.object(forKey: key) as? Int else { return fallback }
        return clamp(m, to: r)
    }
}

/// PomoTrack > Settings (Cmd + ,), the menu bar menu, or the gear in the main window.
struct SettingsView: View {
    static let windowID = "settings"

    @AppStorage(PomodoroSettings.focusKey) private var focusMinutes = PomodoroSettings.defaultFocus
    @AppStorage(PomodoroSettings.breakKey) private var breakMinutes = PomodoroSettings.defaultBreak
    @AppStorage(PomodoroSettings.autoStartBreakKey) private var autoStartBreak = PomodoroSettings.defaultAutoStartBreak

    private var isDefault: Bool {
        focusMinutes == PomodoroSettings.defaultFocus
            && breakMinutes == PomodoroSettings.defaultBreak
            && autoStartBreak == PomodoroSettings.defaultAutoStartBreak
    }

    var body: some View {
        Form {
            Section {
                MinutesField(title: "Focus", minutes: $focusMinutes, range: PomodoroSettings.focusRange)
                MinutesField(title: "Break", minutes: $breakMinutes, range: PomodoroSettings.breakRange)
                Toggle("Start breaks automatically", isOn: $autoStartBreak)
            } header: {
                Text("Pomodoro")
            } footer: {
                Text("Changes apply to new timers. Timers you already made keep their length.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Restore Defaults") {
                    focusMinutes = PomodoroSettings.defaultFocus
                    breakMinutes = PomodoroSettings.defaultBreak
                    autoStartBreak = PomodoroSettings.defaultAutoStartBreak
                }
                .disabled(isDefault)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A minutes value with a number field and up/down buttons, kept inside `range`.
private struct MinutesField: View {
    let title: String
    @Binding var minutes: Int
    let range: ClosedRange<Int>

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: $minutes, format: .number)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 60)
                Stepper(title, value: $minutes, in: range).labelsHidden()
                Text("min").foregroundStyle(.secondary)
            }
        }
        // A typed number can be outside the range; damaged stored values are fixed on open.
        .onAppear(perform: clampIfNeeded)
        .onChange(of: minutes) { _, _ in clampIfNeeded() }
    }

    private func clampIfNeeded() {
        let c = PomodoroSettings.clamp(minutes, to: range)
        if c != minutes { minutes = c }
    }
}
