import Foundation
import Testing
@testable import PomoTrack

@Suite("Stopwatch")
struct StopwatchTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func newStopwatchStartsAtZero() {
        let c = Counter.stopwatch(name: "Work")
        #expect(c.isStopwatch)
        #expect(c.state == .idle)
        #expect(c.elapsed(at: t0) == 0)
        #expect(c.clockText(at: t0) == "00:00")
        #expect(c.progress(at: t0) == 0)
    }

    @Test func runningStopwatchCountsUp() {
        var c = Counter.stopwatch(name: "Work")
        c.elapsedBeforeRun = 120
        c.state = .running
        c.runStartedAt = t0
        let later = t0.addingTimeInterval(65.7)
        #expect(abs(c.elapsed(at: later) - 185.7) < 0.001)
        // Rounds down: a stopwatch never shows time not yet counted.
        #expect(c.clockText(at: later) == "03:05")
        #expect(c.progress(at: later) == 1)
    }

    @Test func pausedStopwatchIgnoresWallClock() {
        var c = Counter.stopwatch(name: "Work")
        c.elapsedBeforeRun = 300
        c.state = .paused
        #expect(c.elapsed(at: t0.addingTimeInterval(9999)) == 300)
    }

    @Test func sanitizeRepairsDamagedStopwatch() {
        var c = Counter.stopwatch(name: "  ")
        c.state = .running
        c.runStartedAt = nil
        c.elapsedBeforeRun = -50
        c.sanitize(now: t0)
        #expect(c.name == "Stopwatch")
        #expect(c.state == .paused)
        #expect(c.elapsedBeforeRun == 0)

        var future = Counter.stopwatch(name: "Work")
        future.state = .running
        future.runStartedAt = t0.addingTimeInterval(3600)
        future.sanitize(now: t0)
        #expect(future.runStartedAt == t0)
        #expect(future.elapsed(at: t0) == 0)
    }

    @Test func timerIsUnchanged() {
        var c = Counter(name: "Pomodoro", duration: 25 * 60)
        #expect(!c.isStopwatch)
        #expect(c.clockText(at: t0) == "25:00")
        c.state = .running
        c.endDate = t0.addingTimeInterval(0.2)
        // A countdown rounds up, so it shows 00:01 until it really ends.
        #expect(c.clockText(at: t0) == "00:01")
    }

    /// Files written before stopwatches existed have no kind and must still load as timers.
    @Test func oldTimerFileStillDecodes() throws {
        let old = Counter(name: "Pomodoro", duration: 1500)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var json = try #require(JSONSerialization.jsonObject(with: encoder.encode(old)) as? [String: Any])
        json["kind"] = nil
        json["elapsedBeforeRun"] = nil
        json["runStartedAt"] = nil
        let data = try JSONSerialization.data(withJSONObject: json)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let c = try decoder.decode(Counter.self, from: data)
        #expect(c.kind == nil)
        #expect(!c.isStopwatch)
        #expect(c.duration == 1500)
    }

    @Test func stopwatchRoundTrips() throws {
        var c = Counter.stopwatch(name: "Work")
        c.elapsedBeforeRun = 42
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let back = try decoder.decode(Counter.self, from: encoder.encode(c))
        #expect(back.isStopwatch)
        #expect(back.elapsedBeforeRun == 42)
    }

    @Test func stopwatchRecordsUsage() {
        var c = Counter.stopwatch(name: "Work")
        c.record(ActivitySample(appKey: "com.apple.Safari", appName: "Safari",
                                page: BrowserPage(url: "https://example.com/a?token=x"),
                                isPrivate: false, idle: false), seconds: 3)
        #expect(c.apps["com.apple.Safari"]?.seconds == 3)
        #expect(c.sites["example.com"]?.pages["https://example.com/a"]?.seconds == 3)
    }
}
