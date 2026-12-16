import AppKit

// Only external Teams meeting links are sent to Rusty Teams. Everything
// else is forwarded unchanged to the browser selected by the user.
func isMeeting(_ url: URL) -> Bool {
    guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
          c.scheme == "https", c.user == nil, c.password == nil, c.port == nil,
          ["teams.microsoft.com", "teams.cloud.microsoft", "teams.live.com"].contains(c.host ?? ""),
          !url.absoluteString.contains("\\") else { return false }
    let path = c.percentEncodedPath.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
    if path.count >= 2 && path[0] == "meet" {
        let id = path[1]
        return !id.isEmpty && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
        }
    }
    if path.count >= 3 && path[0] == "l" && path[1] == "meetup-join",
       let thread = path[2].removingPercentEncoding, thread.hasPrefix("19:"),
       let context = c.queryItems?.first(where: { $0.name == "context" })?.value,
       let data = context.data(using: .utf8),
       let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       let tenant = object["Tid"] as? String, !tenant.isEmpty,
       let organizer = object["Oid"] as? String, !organizer.isEmpty {
        return true
    }
    return false
}

final class Router: NSObject, NSApplicationDelegate {
    let rusty = "org.rusty-teams.teams"
    let browserKey = "fallbackBrowserPath"
    let workspace = NSWorkspace.shared
    var browser: URL? {
        guard let path = UserDefaults.standard.string(forKey: browserKey) else { return nil }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path),
              let id = Bundle(url: url)?.bundleIdentifier,
              id != Bundle.main.bundleIdentifier, id != rusty else { return nil }
        return url
    }

    func chooseBrowser() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "Choose your normal web browser"
        panel.message = "Only Teams meeting URLs will be routed to Rusty Teams. All other links go to this browser."
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedFileTypes = ["app"]
        guard panel.runModal() == .OK, let url = panel.url,
              let id = Bundle(url: url)?.bundleIdentifier,
              id != Bundle.main.bundleIdentifier, id != rusty else { return false }
        UserDefaults.standard.set(url.path, forKey: browserKey)
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if browser == nil { _ = chooseBrowser() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        _ = chooseBrowser()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if browser == nil && !chooseBrowser() { return }
        for url in urls {
            if isMeeting(url), let app = workspace.urlForApplication(withBundleIdentifier: rusty) {
                workspace.open([url], withApplicationAt: app, configuration: .init()) { _, error in
                    if error != nil { DispatchQueue.main.async { self.forward(url) } }
                }
            } else {
                forward(url)
            }
        }
    }

    func forward(_ url: URL) {
        guard let app = browser else { return }
        workspace.open([url], withApplicationAt: app, configuration: .init()) { _, error in
            if error != nil {
                DispatchQueue.main.async {
                    let alert = NSAlert()
                    alert.messageText = "Could not open the selected browser"
                    alert.informativeText = "Reopen Rusty Teams Link Router and select an installed browser."
                    alert.runModal()
                }
            }
        }
    }
}

if CommandLine.arguments.contains("--self-test") {
    let cases: [(String, Bool)] = [
        ("https://teams.microsoft.com/meet/123?p=abc", true),
        ("https://teams.cloud.microsoft/meet/123?p=abc", true),
        ("https://teams.microsoft.com/l/meetup-join/19%3ameeting_demo%40thread.v2/0?context=%7B%22Tid%22%3A%22tenant%22%2C%22Oid%22%3A%22organizer%22%7D", true),
        ("https://teams.microsoft.com/l/meetup-join/19%3ameeting_demo%40thread.v2/0", false),
        ("https://teams.microsoft.com.evil.test/meet/123", false),
        ("https://evil@teams.microsoft.com/meet/123", false),
        ("https://teams.microsoft.com/l/chat/0/0", false),
        ("http://teams.microsoft.com/meet/123", false),
        ("https://example.com/meet/123", false),
    ]
    for (raw, expected) in cases {
        precondition(isMeeting(URL(string: raw)!) == expected, "routing test failed")
    }
    print("Meeting link router tests passed")
} else {
    let app = NSApplication.shared
    let delegate = Router()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
