import AppKit
import CoreGraphics

/// Reads the active tab of supported browsers via AppleScript, on a background queue
/// (the first call may block while macOS shows the Automation permission prompt).
final class BrowserProbe: @unchecked Sendable {
    enum Result: Sendable {
        case page(BrowserPage)
        case privateWindow
        case none
        case denied(String)
    }

    static let safari: Set<String> = ["com.apple.Safari", "com.apple.SafariTechnologyPreview"]
    static let chromium: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary",
        "com.brave.Browser", "com.microsoft.edgemac", "com.vivaldi.Vivaldi",
        "org.chromium.Chromium", "company.thebrowser.Browser",
    ]

    static func isSupported(_ bundleID: String) -> Bool {
        safari.contains(bundleID) || chromium.contains(bundleID)
    }

    private let queue = DispatchQueue(label: "local.pomotrack.browserprobe")
    private var scripts: [String: NSAppleScript] = [:] // only touched on `queue`

    func fetch(bundleID: String, appName: String, completion: @escaping @MainActor (Result) -> Void) {
        queue.async {
            let result = self.run(bundleID: bundleID, appName: appName)
            Task { @MainActor in completion(result) }
        }
    }

    private func run(bundleID: String, appName: String) -> Result {
        guard let script = script(for: bundleID) else { return .none }
        var error: NSDictionary?
        let output = script.executeAndReturnError(&error)
        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int ?? 0
            if code == -1743 {
                return .denied("PomoTrack is not allowed to read \(appName) tabs, so websites are not being recorded. Enable it in System Settings > Privacy & Security > Automation.")
            }
            return .none
        }
        let url = output.stringValue ?? ""
        if url == "__PRIVATE__" { return .privateWindow }
        return url.isEmpty ? .none : .page(BrowserPage(url: url))
    }

    private func script(for bundleID: String) -> NSAppleScript? {
        if let s = scripts[bundleID] { return s }
        let source: String
        if Self.safari.contains(bundleID) {
            source = """
            tell application id "\(bundleID)"
                if (count of windows) is 0 then return ""
                return URL of current tab of front window
            end tell
            """
        } else if Self.chromium.contains(bundleID) {
            source = """
            tell application id "\(bundleID)"
                if (count of windows) is 0 then return ""
                set w to front window
                try
                    if (mode of w) is "incognito" then return "__PRIVATE__"
                end try
                return URL of active tab of w
            end tell
            """
        } else {
            return nil
        }
        guard let s = NSAppleScript(source: source) else { return nil }
        scripts[bundleID] = s
        return s
    }
}

/// Samples the frontmost app, active browser tab and idle state once per tick.
@MainActor
final class ActivitySampler {
    /// No keyboard/mouse input for this long counts as idle (away from the Mac).
    static let idleThreshold: TimeInterval = 120
    static let probeInterval: TimeInterval = 2

    var onBrowserNotice: ((String?) -> Void)?

    private let probe = BrowserProbe()
    private var currentBundle: String?
    private var page: BrowserPage?
    private var isPrivate = false
    private var lastProbe = Date.distantPast
    private var probeInFlight = false

    func sample() -> ActivitySample {
        let anyInput = CGEventType(rawValue: ~0)!
        let idleFor = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)

        let app = NSWorkspace.shared.frontmostApplication
        let bundle = app?.bundleIdentifier ?? "unknown"
        let name = app?.localizedName ?? bundle

        if bundle != currentBundle {
            currentBundle = bundle
            page = nil
            isPrivate = false
            lastProbe = .distantPast
        }

        if BrowserProbe.isSupported(bundle), !probeInFlight,
           Date().timeIntervalSince(lastProbe) >= Self.probeInterval {
            lastProbe = Date()
            probeInFlight = true
            probe.fetch(bundleID: bundle, appName: name) { [weak self] result in
                guard let self else { return }
                self.probeInFlight = false
                guard self.currentBundle == bundle else { return }
                switch result {
                case .page(let p):
                    self.page = p
                    self.isPrivate = false
                    self.onBrowserNotice?(nil)
                case .privateWindow:
                    self.page = nil
                    self.isPrivate = true
                case .none:
                    self.page = nil
                    self.isPrivate = false
                case .denied(let message):
                    self.page = nil
                    self.isPrivate = false
                    self.onBrowserNotice?(message)
                }
            }
        }

        return ActivitySample(appKey: bundle, appName: name, page: page,
                              isPrivate: isPrivate, idle: idleFor >= Self.idleThreshold)
    }
}
