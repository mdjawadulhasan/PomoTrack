import Foundation

enum CounterState: String, Codable {
    case idle, running, paused, finished
}

/// A timer counts down from a set length; a stopwatch counts up until the user stops it.
enum CounterKind: String, Codable, CaseIterable {
    case timer, stopwatch
}

struct AppUsage: Codable, Identifiable, Hashable {
    var id: String { bundleID }
    var bundleID: String
    var name: String
    var seconds: Double
}

struct PageUsage: Codable, Identifiable, Hashable {
    var id: String { url }
    var url: String
    var seconds: Double
}

struct SiteUsage: Codable, Identifiable, Hashable {
    var id: String { domain }
    var domain: String
    var seconds: Double
    var pages: [String: PageUsage]

    var sortedPages: [PageUsage] { pages.values.sorted { $0.seconds > $1.seconds } }
}

/// What the user was doing during one tick of a running counter.
struct ActivitySample {
    var appKey: String
    var appName: String
    var page: BrowserPage?
    var isPrivate: Bool
    var idle: Bool
}

/// Only the tab's URL is read. Page titles are never collected (they can hold email
/// subjects, document names or account details).
struct BrowserPage: Equatable, Sendable {
    var url: String

    static let maxURLLength = 2048

    /// Host without "www.", only for http(s) pages. Browser internal pages return nil.
    var domain: String? {
        guard let u = URL(string: url),
              let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = u.host?.lowercased() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// The URL without query string, fragment or embedded credentials. Those parts often
    /// carry reset links, login codes, session tokens or search text, so they are never stored.
    var sanitizedURL: String? {
        guard domain != nil, var c = URLComponents(string: url) else { return nil }
        c.query = nil
        c.fragment = nil
        c.user = nil
        c.password = nil
        return c.string.map { String($0.prefix(Self.maxURLLength)) }
    }
}

/// A countdown plus all usage data recorded while it ran. One counter == one JSON file.
struct Counter: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var duration: TimeInterval
    var createdAt = Date()
    var state: CounterState = .idle
    /// Remaining time while not running.
    var storedRemaining: TimeInterval
    /// Wall clock end time while running (keeps the countdown correct across sleep).
    var endDate: Date?
    var finishedAt: Date?

    /// Missing in files written before stopwatches existed: those are timers.
    var kind: CounterKind?
    /// Stopwatch only: time counted before the current run.
    var elapsedBeforeRun: TimeInterval?
    /// Stopwatch only: wall clock start of the current run (keeps the count right across sleep).
    var runStartedAt: Date?

    var apps: [String: AppUsage] = [:]
    var sites: [String: SiteUsage] = [:]
    var idleSeconds: Double = 0
    var privateBrowsingSeconds: Double = 0

    static let maxPagesPerSite = 300
    static let maxSites = 500
    static let overflowSiteKey = "(other sites)"
    static let minuteRange = 1...600
    static let durationRange = TimeInterval(minuteRange.lowerBound * 60)...TimeInterval(minuteRange.upperBound * 60)
    static let maxNameLength = 100

    /// Trimmed, length-capped name, or nil if empty.
    static func cleanName(_ name: String) -> String? {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : String(t.prefix(maxNameLength))
    }

    init(name: String, duration: TimeInterval) {
        self.name = name
        self.duration = duration
        self.storedRemaining = duration
    }

    /// A counter with no set length that runs until stopped.
    static func stopwatch(name: String) -> Counter {
        var c = Counter(name: name, duration: durationRange.lowerBound)
        c.kind = .stopwatch
        c.elapsedBeforeRun = 0
        return c
    }

    var isStopwatch: Bool { kind == .stopwatch }

    /// Repairs impossible values from a damaged or edited file, so it can never crash the app.
    mutating func sanitize(now: Date = Date()) {
        name = Self.cleanName(name) ?? (isStopwatch ? "Stopwatch" : "Pomodoro")
        duration = duration.clamped(to: Self.durationRange)
        storedRemaining = storedRemaining.clamped(to: 0...duration)
        if isStopwatch {
            endDate = nil
            elapsedBeforeRun = (elapsedBeforeRun ?? 0).clamped(to: Fmt.secondsRange)
            if let s = runStartedAt, s > now { runStartedAt = now }
            if state != .running { runStartedAt = nil }
            if state == .running, runStartedAt == nil { state = .paused }
        } else {
            elapsedBeforeRun = nil
            runStartedAt = nil
            if let end = endDate, !(end.timeIntervalSince(now) <= duration) {
                endDate = now.addingTimeInterval(duration)
            }
            if state == .running, endDate == nil { state = .paused }
        }
        idleSeconds = idleSeconds.clamped(to: Fmt.secondsRange)
        privateBrowsingSeconds = privateBrowsingSeconds.clamped(to: Fmt.secondsRange)
        for k in apps.keys { apps[k]!.seconds = apps[k]!.seconds.clamped(to: Fmt.secondsRange) }
        for k in sites.keys {
            sites[k]!.seconds = sites[k]!.seconds.clamped(to: Fmt.secondsRange)
            for u in sites[k]!.pages.keys {
                sites[k]!.pages[u]!.seconds = sites[k]!.pages[u]!.seconds.clamped(to: Fmt.secondsRange)
            }
        }
    }

    func remaining(at now: Date) -> TimeInterval {
        if state == .running, let end = endDate { return max(0, end.timeIntervalSince(now)) }
        return storedRemaining
    }

    /// Stopwatch: time counted so far, including the current run.
    func elapsed(at now: Date) -> TimeInterval {
        var e = elapsedBeforeRun ?? 0
        if state == .running, let s = runStartedAt { e += max(0, now.timeIntervalSince(s)) }
        return e.clamped(to: Fmt.secondsRange)
    }

    /// What the clock shows: time left for a timer, time counted for a stopwatch.
    func clockText(at now: Date) -> String {
        isStopwatch ? Fmt.clock(elapsed(at: now), roundUp: false) : Fmt.clock(remaining(at: now))
    }

    /// Ring fill. A stopwatch has no end, so its ring is empty until started, then full.
    func progress(at now: Date) -> Double {
        if isStopwatch { return state == .idle ? 0 : 1 }
        guard duration > 0 else { return 1 }
        return 1 - remaining(at: now) / duration
    }

    var sortedApps: [AppUsage] { apps.values.sorted { $0.seconds > $1.seconds } }
    var sortedSites: [SiteUsage] { sites.values.sorted { $0.seconds > $1.seconds } }
    var activeSeconds: Double { apps.values.reduce(0) { $0 + $1.seconds } }

    mutating func record(_ s: ActivitySample, seconds dt: Double) {
        guard dt > 0 else { return }
        if s.idle {
            idleSeconds += dt
            return
        }
        apps[s.appKey, default: AppUsage(bundleID: s.appKey, name: s.appName, seconds: 0)].seconds += dt

        if s.isPrivate {
            privateBrowsingSeconds += dt
            return
        }
        guard let page = s.page, var domain = page.domain, let url = page.sanitizedURL else { return }
        // Bound file size: once the site cap is hit, new domains are only counted in aggregate.
        let overflow = sites[domain] == nil && sites.count >= Self.maxSites
        if overflow { domain = Self.overflowSiteKey }
        var site = sites[domain] ?? SiteUsage(domain: domain, seconds: 0, pages: [:])
        site.seconds += dt
        if !overflow {
            if site.pages[url] != nil {
                site.pages[url]!.seconds += dt
            } else if site.pages.count < Self.maxPagesPerSite {
                site.pages[url] = PageUsage(url: url, seconds: dt)
            }
        }
        sites[domain] = site
    }
}

extension Double {
    /// Clamps into range; NaN and infinity become the lower bound.
    func clamped(to r: ClosedRange<Double>) -> Double {
        isFinite ? Swift.min(Swift.max(self, r.lowerBound), r.upperBound) : r.lowerBound
    }
}

enum Fmt {
    /// Any time value shown or stored is kept in this range (about 115 days max).
    static let secondsRange: ClosedRange<Double> = 0...10_000_000

    /// Clock, e.g. 25:00 or 1:05:00. A countdown rounds up (shows 00:01 until it ends);
    /// a stopwatch rounds down (shows 00:00 for its first second).
    static func clock(_ t: TimeInterval, roundUp: Bool = true) -> String {
        let s = Int(t.clamped(to: secondsRange).rounded(roundUp ? .up : .down))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    /// Human duration, e.g. 42s, 4m 12s, 1h 05m.
    static func duration(_ t: Double) -> String {
        let s = Int(t.clamped(to: secondsRange).rounded())
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return String(format: "%dh %02dm", s / 3600, (s % 3600) / 60)
    }
}
