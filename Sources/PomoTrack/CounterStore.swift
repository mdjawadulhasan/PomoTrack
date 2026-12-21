import AppKit
import UserNotifications

/// Owns all counters. Each counter (timer + its usage data) is one JSON file in
/// ~/Library/Application Support/PomoTrack/counters/<id>.json. Nothing leaves the Mac.
@MainActor
final class CounterStore: ObservableObject {
    @Published private(set) var counters: [Counter] = []
    @Published private(set) var now = Date()
    @Published var browserNotice: String?
    /// Set when a counter is created outside the main window (menu bar) so the window selects it.
    @Published var focusRequest: UUID?
    /// Set when deleting a counter's data fails, so the UI can tell the user.
    @Published var deleteError: String?
    /// Files in the data folder that are not a loadable counter (damaged, unknown or leftover).
    /// They may still hold usage data, so the UI offers to delete them.
    @Published private(set) var unreadableFiles: [URL] = []

    let directory: URL
    /// Actual file on disk for each counter (may differ from <id>.json if a file was renamed or edited).
    private var files: [UUID: URL] = [:]
    /// Extra files that decode to an already-loaded id; removed together with that counter.
    private var duplicateFiles: [UUID: [URL]] = [:]
    private var timer: Timer?
    private let sampler = ActivitySampler()
    private var lastTick = Date()
    private var ticksSinceSave = 0

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let appDir = base.appendingPathComponent("PomoTrack", isDirectory: true)
        directory = appDir.appendingPathComponent("counters", isDirectory: true)
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        // Owner-only access to the usage data.
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: appDir.path)
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        // Keep usage data out of Time Machine so deleting a counter really removes it.
        var backupExclusion = URLResourceValues()
        backupExclusion.isExcludedFromBackup = true
        var appDirURL = appDir
        try? appDirURL.setResourceValues(backupExclusion)

        load()

        sampler.onBrowserNotice = { [weak self] message in
            if self?.browserNotice != message { self?.browserNotice = message }
        }

        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveAll() }
        }

        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    // MARK: Queries

    func counter(_ id: UUID) -> Counter? { counters.first { $0.id == id } }
    var activeCounter: Counter? {
        counters.first { $0.state == .running } ?? counters.first { $0.state == .paused }
    }

    // MARK: Actions

    @discardableResult
    func add(name: String, minutes: Int) -> Counter {
        let c = Counter(name: Counter.cleanName(name) ?? "Pomodoro",
                        duration: TimeInterval(minutes * 60).clamped(to: Counter.durationRange))
        counters.insert(c, at: 0)
        save(c)
        return c
    }

    @discardableResult
    func addStopwatch(name: String) -> Counter {
        let c = Counter.stopwatch(name: Counter.cleanName(name) ?? "Stopwatch")
        counters.insert(c, at: 0)
        save(c)
        return c
    }

    func start(_ id: UUID) {
        // Only one counter runs at a time, since app/website tracking is global.
        for i in counters.indices where counters[i].state == .running && counters[i].id != id {
            pause(at: i)
        }
        guard let i = index(id), counters[i].state != .running else { return }
        if counters[i].isStopwatch {
            // A stopped stopwatch continues from where it was stopped.
            counters[i].state = .running
            counters[i].runStartedAt = Date()
            counters[i].finishedAt = nil
            lastTick = Date()
            save(counters[i])
            return
        }
        if counters[i].state == .finished { resetFields(at: i) }
        counters[i].state = .running
        counters[i].endDate = Date().addingTimeInterval(counters[i].storedRemaining)
        lastTick = Date()
        save(counters[i])
    }

    func pause(_ id: UUID) {
        guard let i = index(id), counters[i].state == .running else { return }
        pause(at: i)
    }

    /// Ends a stopwatch session. It can be continued later with start.
    func stop(_ id: UUID) {
        guard let i = index(id), counters[i].isStopwatch, counters[i].state != .finished else { return }
        stopStopwatch(at: i)
    }

    /// Timers only: a stopwatch's count stays tied to the usage recorded with it.
    func reset(_ id: UUID) {
        guard let i = index(id), !counters[i].isStopwatch else { return }
        resetFields(at: i)
        save(counters[i])
    }

    func rename(_ id: UUID, to name: String) {
        guard let i = index(id), let clean = Counter.cleanName(name) else { return }
        counters[i].name = clean
        save(counters[i])
    }

    /// Deletes the counter and all usage data recorded for it. Returns false (and sets
    /// `deleteError`) if the file could not be removed; the counter then stays visible.
    @discardableResult
    func delete(_ id: UUID) -> Bool {
        guard removeFiles([fileURL(id)] + (duplicateFiles[id] ?? [])) else { return false }
        counters.removeAll { $0.id == id }
        files[id] = nil
        duplicateFiles[id] = nil
        removeNotifications([id.uuidString])
        return true
    }

    /// Deletes several counters. Stops at the first failure (see `delete`).
    /// Returns the ids that were deleted.
    @discardableResult
    func delete(_ ids: Set<UUID>) -> Set<UUID> {
        var done: Set<UUID> = []
        for id in ids {
            guard delete(id) else { break }
            done.insert(id)
        }
        return done
    }

    func deleteUnreadableFiles() {
        saveAll() // reload() rereads from disk, so flush unsaved tracking first
        removeFiles(unreadableFiles)
        reload()
    }

    /// Wipes every file in the data folder, readable or not.
    func deleteAllData() {
        let all = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        removeFiles(all)
        removeNotifications(nil)
        reload()
    }

    /// Single place that deletes data files. Stops at the first failure and reports it.
    @discardableResult
    private func removeFiles(_ urls: [URL]) -> Bool {
        for url in urls {
            do {
                if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.removeItem(at: url)
                }
            } catch {
                deleteError = "Could not delete \(url.lastPathComponent): \(error.localizedDescription)"
                return false
            }
        }
        return true
    }

    /// Removes the given notifications, or all of this app's when ids is nil.
    private func removeNotifications(_ ids: [String]?) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let nc = UNUserNotificationCenter.current()
        if let ids {
            nc.removeDeliveredNotifications(withIdentifiers: ids)
            nc.removePendingNotificationRequests(withIdentifiers: ids)
        } else {
            nc.removeAllDeliveredNotifications()
            nc.removeAllPendingNotificationRequests()
        }
    }

    // MARK: Ticking

    private func tick() {
        let t = Date()
        // Cap so time spent asleep is never attributed to an app.
        let dt = min(max(t.timeIntervalSince(lastTick), 0), 5)
        lastTick = t
        now = t

        guard let i = counters.firstIndex(where: { $0.state == .running }) else { return }
        counters[i].record(sampler.sample(), seconds: dt)

        if counters[i].isStopwatch {
            // Fmt.secondsRange caps every stored time, so stop there rather than show a frozen clock.
            if counters[i].elapsed(at: t) >= Fmt.secondsRange.upperBound {
                stopStopwatch(at: i)
                return
            }
        } else if counters[i].remaining(at: t) <= 0 {
            finish(at: i)
            return
        }
        ticksSinceSave += 1
        if ticksSinceSave >= 10 {
            ticksSinceSave = 0
            save(counters[i])
        }
    }

    private func finish(at i: Int) {
        counters[i].state = .finished
        counters[i].storedRemaining = 0
        counters[i].endDate = nil
        counters[i].finishedAt = Date()
        save(counters[i])
        NSSound(named: "Glass")?.play()
        notifyFinished(counters[i])
    }

    private func stopStopwatch(at i: Int) {
        let t = Date()
        counters[i].elapsedBeforeRun = counters[i].elapsed(at: t)
        counters[i].runStartedAt = nil
        counters[i].state = .finished
        counters[i].finishedAt = t
        save(counters[i])
    }

    private func pause(at i: Int) {
        if counters[i].isStopwatch {
            counters[i].elapsedBeforeRun = counters[i].elapsed(at: Date())
            counters[i].runStartedAt = nil
            counters[i].state = .paused
            save(counters[i])
            return
        }
        counters[i].storedRemaining = counters[i].remaining(at: Date())
        counters[i].state = .paused
        counters[i].endDate = nil
        save(counters[i])
    }

    private func resetFields(at i: Int) {
        counters[i].state = .idle
        counters[i].storedRemaining = counters[i].duration
        counters[i].endDate = nil
        counters[i].finishedAt = nil
    }

    private func notifyFinished(_ c: Counter) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(c.name) finished"
        content.body = "\(Fmt.duration(c.duration)) done. Time for a break."
        content.sound = .default
        let req = UNNotificationRequest(identifier: c.id.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    // MARK: Persistence

    private func index(_ id: UUID) -> Int? { counters.firstIndex { $0.id == id } }
    private func fileURL(_ id: UUID) -> URL {
        files[id] ?? directory.appendingPathComponent("\(id.uuidString).json")
    }

    /// Rebuilds in-memory state from what is actually on disk.
    private func reload() {
        files = [:]
        duplicateFiles = [:]
        load()
    }

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var loaded: [Counter] = []
        var unreadable: [URL] = []
        for url in urls {
            // Tighten every data file, including ones written before per-file permissions existed.
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            guard url.pathExtension == "json",
                  let data = try? Data(contentsOf: url),
                  var c = try? decoder.decode(Counter.self, from: data) else {
                unreadable.append(url)
                continue
            }
            c.sanitize()
            if files[c.id] != nil {
                duplicateFiles[c.id, default: []].append(url)
                continue
            }
            files[c.id] = url
            loaded.append(c)
        }
        counters = loaded.sorted { $0.createdAt > $1.createdAt }
        unreadableFiles = unreadable

        // A counter that was running when the app quit: finish it if its time passed.
        for i in counters.indices where counters[i].state == .running && !counters[i].isStopwatch {
            if counters[i].remaining(at: Date()) <= 0 {
                counters[i].state = .finished
                counters[i].storedRemaining = 0
                counters[i].endDate = nil
                counters[i].finishedAt = counters[i].finishedAt ?? Date()
                save(counters[i])
            }
        }
    }

    private func save(_ c: Counter) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(c) else { return }
        let url = fileURL(c.id)
        do {
            try data.write(to: url, options: .atomic)
            files[c.id] = url
            // Owner read/write only, in addition to the 0700 folder.
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            // Best effort: the next periodic save will retry.
        }
    }

    func saveAll() { counters.forEach(save) }
}
