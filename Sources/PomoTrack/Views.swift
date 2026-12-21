import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var store: CounterStore
    @Environment(\.openWindow) private var openWindow
    /// Several rows can be selected (Cmd or Shift click) to delete them together.
    @State private var selection: Set<UUID> = []
    @State private var showingNew = false
    @State private var confirmDeleteAll = false
    /// Counters waiting for the user to confirm deletion.
    @State private var pendingDelete: Set<UUID> = []
    @AppStorage(PomodoroSettings.focusKey) private var focusMinutes = PomodoroSettings.defaultFocus

    private var focus: Int { PomodoroSettings.clamp(focusMinutes, to: PomodoroSettings.focusRange) }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(store.counters) { c in
                    CounterRow(counter: c, now: store.now).tag(c.id)
                }
            }
            // Right click a row, or a selection of rows, to delete it.
            .contextMenu(forSelectionType: UUID.self) { ids in
                if !ids.isEmpty {
                    Button(ids.count == 1 ? "Delete..." : "Delete \(ids.count) Counters...", role: .destructive) {
                        pendingDelete = ids
                    }
                }
            }
            // Delete key, or Edit > Delete, removes the selected rows.
            .onDeleteCommand { if !selection.isEmpty { pendingDelete = selection } }
            .navigationSplitViewColumnWidth(min: 230, ideal: 270)
            .safeAreaInset(edge: .bottom) { dataControls }
            .overlay {
                if store.counters.isEmpty {
                    ContentUnavailableView("No counters yet", systemImage: "timer",
                                           description: Text("Press + to create a \(focus) minute Pomodoro."))
                }
            }
            .toolbar {
                ToolbarItem {
                    Button { showingNew = true } label: { Label("New Counter", systemImage: "plus") }
                        .keyboardShortcut("n")
                }
                ToolbarItem {
                    Button { openWindow(id: SettingsView.windowID) } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .help("Settings (Cmd + ,)")
                }
            }
        } detail: {
            if selection.count == 1, let id = selection.first, store.counter(id) != nil {
                CounterDetailView(counterID: id) { deletedID in
                    selection.remove(deletedID)
                    if selection.isEmpty, let first = store.counters.first?.id { selection = [first] }
                }
            } else if selection.count > 1 {
                ContentUnavailableView {
                    Label("\(selection.count) counters selected", systemImage: "checklist")
                } description: {
                    Text("Press Delete, or right click, to delete them.")
                } actions: {
                    Button("Delete \(selection.count) Counters...", role: .destructive) { pendingDelete = selection }
                }
            } else {
                ContentUnavailableView {
                    Label("Pick or create a counter", systemImage: "timer")
                } actions: {
                    Button("New \(focus) min Pomodoro") {
                        selection = [store.add(name: "Pomodoro", minutes: focus).id]
                    }
                    Button("New Stopwatch") {
                        selection = [store.addStopwatch(name: "Stopwatch").id]
                    }
                }
            }
        }
        .confirmationDialog("Delete all usage data?", isPresented: $confirmDeleteAll) {
            Button("Delete All Counters and Data", role: .destructive) {
                store.deleteAllData()
                selection = []
            }
        } message: {
            Text("This permanently deletes every counter and every file in the PomoTrack data folder.")
        }
        .confirmationDialog(deleteTitle, isPresented: Binding(
            get: { !pendingDelete.isEmpty },
            set: { if !$0 { pendingDelete = [] } })
        ) {
            Button(pendingDelete.count == 1 ? "Delete Counter and Usage Data" : "Delete \(pendingDelete.count) Counters and Usage Data",
                   role: .destructive) {
                let deleted = store.delete(pendingDelete)
                selection.subtract(deleted)
                pendingDelete = []
            }
        } message: {
            Text("This permanently deletes the app and website usage recorded for \(pendingDelete.count == 1 ? "it" : "them").")
        }
        .alert("Delete failed", isPresented: Binding(
            get: { store.deleteError != nil },
            set: { if !$0 { store.deleteError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.deleteError ?? "")
        }
        .sheet(isPresented: $showingNew) {
            NewCounterSheet(defaultMinutes: focus) { name, kind, minutes in
                let c = kind == .stopwatch ? store.addStopwatch(name: name) : store.add(name: name, minutes: minutes)
                selection = [c.id]
            }
        }
        .onAppear {
            if selection.isEmpty, let id = store.activeCounter?.id ?? store.counters.first?.id { selection = [id] }
        }
        .onChange(of: store.focusRequest) { _, id in
            if let id { selection = [id]; store.focusRequest = nil }
        }
    }

    private var deleteTitle: String {
        if pendingDelete.count == 1, let id = pendingDelete.first, let c = store.counter(id) {
            return "Delete \"\(c.name)\"?"
        }
        return "Delete \(pendingDelete.count) counters?"
    }
}

extension ContentView {
    private var dataControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !store.unreadableFiles.isEmpty {
                Label("\(store.unreadableFiles.count) data file(s) could not be read and may still hold usage data.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                Button("Delete Unreadable Files", role: .destructive) { store.deleteUnreadableFiles() }
            }
            Button("Delete All Data...", role: .destructive) { confirmDeleteAll = true }
                .buttonStyle(.link)
                .font(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }
}

struct CounterRow: View {
    let counter: Counter
    let now: Date

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(counter.name).font(.headline).lineLimit(1)
                HStack(spacing: 4) {
                    if counter.isStopwatch { Image(systemName: "stopwatch") }
                    Text("\(counter.isStopwatch ? "Stopwatch" : Fmt.duration(counter.duration)) · \(counter.createdAt.formatted(date: .abbreviated, time: .shortened))")
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            switch counter.state {
            case .running:
                Text(counter.clockText(at: now)).monospacedDigit().foregroundStyle(.tint)
            case .paused:
                Text(counter.clockText(at: now)).monospacedDigit().foregroundStyle(.orange)
            case .finished:
                if counter.isStopwatch {
                    Text(counter.clockText(at: now)).monospacedDigit().foregroundStyle(.secondary)
                }
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .idle:
                EmptyView()
            }
        }
        .padding(.vertical, 2)
    }
}

struct NewCounterSheet: View {
    var onCreate: (String, CounterKind, Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var kind: CounterKind = .timer
    @State private var name = "Pomodoro"
    @State private var minutes: Int

    init(defaultMinutes: Int, onCreate: @escaping (String, CounterKind, Int) -> Void) {
        self.onCreate = onCreate
        _minutes = State(initialValue: defaultMinutes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Counter").font(.title2.bold())
            Picker("Type", selection: $kind) {
                Text("Timer").tag(CounterKind.timer)
                Text("Stopwatch").tag(CounterKind.stopwatch)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: kind) { _, k in
                // Swap the suggested name unless the user typed their own.
                if name == "Pomodoro" || name == "Stopwatch" { name = k == .stopwatch ? "Stopwatch" : "Pomodoro" }
            }
            TextField("Name", text: $name).textFieldStyle(.roundedBorder)
            if kind == .timer {
                HStack {
                    Text("Minutes")
                    TextField("", value: $minutes, format: .number)
                        .frame(width: 70).textFieldStyle(.roundedBorder)
                    Stepper("", value: $minutes, in: Counter.minuteRange).labelsHidden()
                }
                HStack {
                    ForEach([5, 15, 25, 50, 90], id: \.self) { m in
                        Button("\(m)m") { minutes = m }
                            .buttonStyle(.bordered)
                            .tint(minutes == m ? .accentColor : nil)
                    }
                }
            } else {
                Text("Counts up from zero. Start, pause and stop it whenever you like. App and website usage is tracked while it runs.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create") {
                    onCreate(name, kind, PomodoroSettings.clamp(minutes, to: Counter.minuteRange))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 400)
    }
}

struct CounterDetailView: View {
    @EnvironmentObject var store: CounterStore
    let counterID: UUID
    var onDelete: (UUID) -> Void
    @State private var confirmDelete = false

    var body: some View {
        if let c = store.counter(counterID) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(c)
                    timerSection(c)
                    if let notice = store.browserNotice { noticeBanner(notice) }
                    summary(c)
                    appsSection(c)
                    sitesSection(c)
                    footer
                }
                .padding(24)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .confirmationDialog("Delete \"\(c.name)\"?", isPresented: $confirmDelete) {
                Button("Delete Counter and Usage Data", role: .destructive) {
                    if store.delete(c.id) { onDelete(c.id) }
                }
            } message: {
                Text("This permanently deletes the counter and all app and website usage recorded for it.")
            }
        }
    }

    private func header(_ c: Counter) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Name", text: Binding(get: { c.name }, set: { store.rename(c.id, to: $0) }))
                    .font(.largeTitle.bold())
                    .textFieldStyle(.plain)
                Text("Created \(c.createdAt.formatted(date: .long, time: .shortened))\(c.finishedAt.map { " · \(c.isStopwatch ? "Stopped" : "Finished") \($0.formatted(date: .omitted, time: .shortened))" } ?? "")")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func timerSection(_ c: Counter) -> some View {
        HStack(spacing: 32) {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 14)
                Circle()
                    .trim(from: 0, to: c.progress(at: store.now))
                    .stroke(c.state == .finished ? Color.green : Color.accentColor,
                            style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: c.progress(at: store.now))
                VStack(spacing: 4) {
                    Text(c.clockText(at: store.now))
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text(c.isStopwatch && c.state == .finished ? "Stopped" : c.state.label)
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .frame(width: 220, height: 220)

            if c.isStopwatch { stopwatchControls(c) } else { timerControls(c) }
        }
    }

    private func stopwatchControls(_ c: Counter) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch c.state {
            case .running:
                Button { store.pause(c.id) } label: { Label("Pause", systemImage: "pause.fill").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            case .paused:
                Button { store.start(c.id) } label: { Label("Resume", systemImage: "play.fill").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            case .idle:
                Button { store.start(c.id) } label: { Label("Start", systemImage: "play.fill").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            case .finished:
                Button { store.start(c.id) } label: { Label("Continue", systemImage: "play.fill").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            }
            Button { store.stop(c.id) } label: { Label("Stop", systemImage: "stop.fill").frame(width: 120) }
                .controlSize(.large)
                .disabled(c.state == .idle || c.state == .finished)
            Text("Usage is tracked only while this stopwatch is running.\nStop ends the session; Continue picks it up again.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func timerControls(_ c: Counter) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch c.state {
            case .running:
                Button { store.pause(c.id) } label: { Label("Pause", systemImage: "pause.fill").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            case .paused:
                Button { store.start(c.id) } label: { Label("Resume", systemImage: "play.fill").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            case .idle:
                Button { store.start(c.id) } label: { Label("Start", systemImage: "play.fill").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            case .finished:
                Button { store.start(c.id) } label: { Label("Restart", systemImage: "arrow.clockwise").frame(width: 120) }
                    .controlSize(.large).buttonStyle(.borderedProminent)
            }
            Button { store.reset(c.id) } label: { Label("Reset Timer", systemImage: "gobackward").frame(width: 120) }
                .controlSize(.large)
                .disabled(c.state == .idle)
            Text("Usage is tracked only while this counter is running.\nReset keeps the recorded usage.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func noticeBanner(_ text: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).font(.callout)
            Spacer()
            Button("Open Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        .padding(12)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private func summary(_ c: Counter) -> some View {
        HStack(spacing: 12) {
            StatTile(title: "Active time", value: Fmt.duration(c.activeSeconds))
            StatTile(title: "Idle / away", value: Fmt.duration(c.idleSeconds))
            StatTile(title: "Apps", value: "\(c.apps.count)")
            StatTile(title: "Websites", value: "\(c.sites.count)")
        }
    }

    private func appsSection(_ c: Counter) -> some View {
        GroupBox {
            let apps = c.sortedApps
            let maxSec = apps.first?.seconds ?? 1
            if apps.isEmpty {
                Text("No app usage recorded yet. Start the counter.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(6)
            } else {
                VStack(spacing: 10) {
                    ForEach(apps) { a in
                        UsageBarRow(icon: AppIcon.image(for: a.bundleID), title: a.name,
                                    seconds: a.seconds, fraction: a.seconds / maxSec)
                    }
                }
                .padding(6)
            }
        } label: {
            Label("Apps used", systemImage: "square.grid.2x2").font(.headline)
        }
    }

    private func sitesSection(_ c: Counter) -> some View {
        GroupBox {
            let sites = c.sortedSites
            let maxSec = sites.first?.seconds ?? 1
            VStack(alignment: .leading, spacing: 10) {
                if sites.isEmpty {
                    Text("No websites recorded yet. Supported: Safari, Chrome, Brave, Edge, Vivaldi, Arc, Chromium.")
                        .foregroundStyle(.secondary)
                }
                ForEach(sites) { s in
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(s.sortedPages) { p in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(p.url).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                                    Spacer()
                                    Text(Fmt.duration(p.seconds)).monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.leading, 28)
                        .padding(.vertical, 4)
                    } label: {
                        UsageBarRow(icon: nil, title: s.domain, seconds: s.seconds, fraction: s.seconds / maxSec)
                    }
                }
                if c.privateBrowsingSeconds > 0 {
                    Text("Chrome-family incognito windows: \(Fmt.duration(c.privateBrowsingSeconds)) (URLs not recorded)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Only addresses are saved, without query strings, fragments or page titles. Safari and Arc private windows cannot be detected, so their pages are recorded like normal ones.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        } label: {
            Label("Websites visited", systemImage: "globe").font(.headline)
        }
    }

    private var footer: some View {
        HStack {
            Image(systemName: "lock.fill")
            Text("Stored only on this Mac, excluded from Time Machine: ~/Library/Application Support/PomoTrack")
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([store.directory]) }
                .buttonStyle(.link)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

struct StatTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct UsageBarRow: View {
    let icon: NSImage?
    let title: String
    let seconds: Double
    let fraction: Double

    var body: some View {
        HStack(spacing: 10) {
            if let icon {
                Image(nsImage: icon).resizable().frame(width: 20, height: 20)
            } else {
                Image(systemName: "globe").frame(width: 20, height: 20).foregroundStyle(.secondary)
            }
            Text(title).lineLimit(1).frame(width: 190, alignment: .leading)
            ProgressView(value: min(max(fraction, 0), 1))
            Text(Fmt.duration(seconds)).monospacedDigit().frame(width: 80, alignment: .trailing)
        }
    }
}

enum AppIcon {
    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor static func image(for bundleID: String) -> NSImage? {
        if let img = cache[bundleID] { return img }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = img
        return img
    }
}

extension CounterState {
    var label: String {
        switch self {
        case .idle: return "Ready"
        case .running: return "Focusing"
        case .paused: return "Paused"
        case .finished: return "Done"
        }
    }
}
