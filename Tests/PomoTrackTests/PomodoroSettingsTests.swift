import Foundation
import Testing
@testable import PomoTrack

/// In-memory settings, so tests never read or write the real preferences on disk.
private struct FakeSettings: SettingsSource {
    var values: [String: Any] = [:]
    func object(forKey key: String) -> Any? { values[key] }
}

@Suite("Pomodoro settings")
struct PomodoroSettingsTests {
    @Test func missingValuesUseDefaults() {
        let d = FakeSettings()
        #expect(PomodoroSettings.focusMinutes(d) == 25)
        #expect(PomodoroSettings.breakMinutes(d) == 5)
        #expect(PomodoroSettings.autoStartBreak(d) == true)
    }

    /// Registered defaults live only in memory, so a real UserDefaults is safe here.
    @Test func registeredDefaultsMatch() {
        let d = UserDefaults(suiteName: "PomoTrackTests.registered")!
        PomodoroSettings.registerDefaults(d)
        #expect(PomodoroSettings.focusMinutes(d) == 25)
        #expect(PomodoroSettings.breakMinutes(d) == 5)
        #expect(PomodoroSettings.autoStartBreak(d) == true)
    }

    @Test func savedValuesAreRead() {
        let d = FakeSettings(values: [
            PomodoroSettings.focusKey: 50,
            PomodoroSettings.breakKey: 10,
            PomodoroSettings.autoStartBreakKey: false,
        ])
        #expect(PomodoroSettings.focusMinutes(d) == 50)
        #expect(PomodoroSettings.breakMinutes(d) == 10)
        #expect(PomodoroSettings.autoStartBreak(d) == false)
    }

    @Test(arguments: [(0, 1), (-3, 1), (1, 1), (600, 600), (9999, 600)])
    func focusIsClamped(stored: Int, expected: Int) {
        let d = FakeSettings(values: [PomodoroSettings.focusKey: stored])
        #expect(PomodoroSettings.focusMinutes(d) == expected)
    }

    @Test(arguments: [(0, 1), (-3, 1), (60, 60), (61, 60), (9999, 60)])
    func breakIsClamped(stored: Int, expected: Int) {
        let d = FakeSettings(values: [PomodoroSettings.breakKey: stored])
        #expect(PomodoroSettings.breakMinutes(d) == expected)
    }

    /// e.g. `defaults write local.pomotrack.app focusMinutes -string abc`
    @Test func wrongTypeFallsBackToDefault() {
        let d = FakeSettings(values: [
            PomodoroSettings.focusKey: "abc",
            PomodoroSettings.autoStartBreakKey: "yes please",
        ])
        #expect(PomodoroSettings.focusMinutes(d) == 25)
        #expect(PomodoroSettings.autoStartBreak(d) == true)
    }

    @Test func focusRangeMatchesNewTimerLimits() {
        #expect(PomodoroSettings.focusRange == Counter.minuteRange)
    }
}
