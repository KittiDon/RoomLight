import Cocoa
import ServiceManagement
import WebKit

// MARK: - Google Home bridge
//
// There's no public API for flipping a Google Home light from a Mac, but
// home.google.com has had device tiles since late 2025. We keep that page
// signed in inside a hidden web view and tap the tile for the user.

/// Without a Safari version token Google treats WKWebView as an embedded
/// browser and refuses to sign in.
let safariToken = "Version/18.6 Safari/605.1.15"

let homeURL = URL(string: "https://home.google.com/")!
let signInURL = URL(string: "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fhome.google.com%2F")!

/// The tile's title as Google Home shows it ("Bedroom Light ⚡"); matched as a prefix.
let deviceName = "Bedroom Light"

/// Runs inside home.google.com. `action` is "read" or "toggle"; returns
/// "on", "off", "offline", "missing" (no tile) or "nochange" (tap ignored).
///
/// Lights in a room group only exist in the DOM once the group is expanded.
/// The tile doubles as a brightness slider, so it ignores a bare click() and
/// only toggles on a real pointer press/release.
let tileScript = """
const sleep = ms => new Promise(r => setTimeout(r, ms));
const find = () => [...document.querySelectorAll("button.on-off-tile")]
    .find(b => (b.querySelector(".title")?.innerText || "").trim().startsWith(name));
const state = () => {
    const tile = find();
    if (!tile) return "missing";
    const sub = (tile.querySelector(".subtitle")?.innerText || "").trim();
    if (sub.startsWith("Offline")) return "offline";
    return tile.title === "Turn off" ? "on" : "off";
};

for (let i = 0; !find() && i < 40; i++) {
    document.querySelectorAll('[aria-label="Expand device group"]').forEach(e => e.click());
    await sleep(250);
}
const before = state();
if (action !== "toggle" || before === "missing" || before === "offline") return before;

const tile = find();
const r = tile.getBoundingClientRect();
const x = r.left + r.width / 2, y = r.top + r.height / 2;
const o = { bubbles: true, cancelable: true, composed: true, view: window, clientX: x, clientY: y,
            screenX: x, screenY: y, button: 0, pointerId: 1, pointerType: "mouse", isPrimary: true };
tile.dispatchEvent(new PointerEvent("pointerdown", { ...o, buttons: 1 }));
tile.dispatchEvent(new MouseEvent("mousedown", { ...o, buttons: 1 }));
tile.dispatchEvent(new PointerEvent("pointerup", { ...o, buttons: 0 }));
tile.dispatchEvent(new MouseEvent("mouseup", { ...o, buttons: 0 }));
tile.dispatchEvent(new MouseEvent("click", { ...o, buttons: 0 }));

for (let i = 0; i < 24; i++) {
    await sleep(250);
    const now = state();
    if (now !== before) return now;
}
return "nochange";
"""

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var webView: WKWebView!
    private var window: NSWindow!

    private var isBusy = false
    private var openedForSignIn = false
    private var afterLoad: (() -> Void)?
    private var refreshTimer: Timer?
    private var busyWatchdog: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--enable-login") {
            do {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
                print("[login] status: \(SMAppService.mainApp.status == .enabled ? "enabled" : "\(SMAppService.mainApp.status.rawValue)")")
            } catch {
                print("[login] register failed: \(error.localizedDescription)")
            }
            NSApp.terminate(nil)
            return
        }

        installEditMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        setIcon(.off, tip: "Connecting to Google Home…")

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()   // keeps the Google sign-in across launches
        config.applicationNameForUserAgent = safariToken
        // The page lives in a window that is almost never on screen, and by
        // default WebKit throttles or suspends such pages. A half-asleep page
        // ignores the tap, which is why it used to take several clicks.
        if #available(macOS 14.0, *) {
            config.preferences.inactiveSchedulingPolicy = .none
        }
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 760), configuration: config)
        webView.navigationDelegate = self

        window = NSWindow(contentRect: webView.frame,
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.title = "RoomLight · Google Home"
        window.contentView = webView
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        webView.load(URLRequest(url: homeURL))

        // Someone may flip the light from their phone or the wall switch, so
        // keep the icon honest. Reading the tile is a cheap DOM lookup.
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        // After sleep the page's connection is usually stale.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(systemDidWake),
                                                          name: NSWorkspace.didWakeNotification, object: nil)

        if ProcessInfo.processInfo.environment["ROOMLIGHT_DEBUG"] == "1" { startDebugConsole() }
    }

    /// An accessory app has no menu bar of its own, so without this Cmd-V
    /// (pasting a password) does nothing in the sign-in page.
    private func installEditMenu() {
        let main = NSMenu()
        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        NSApp.mainMenu = main
    }

    @objc private func systemDidWake() {
        webView.load(URLRequest(url: homeURL))
    }

    // MARK: Menu bar interaction

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else {
            toggle()
        }
    }

    private func showMenu() {
        let menu = NSMenu()

        let toggleItem = NSMenuItem(title: "Toggle \(deviceName)", action: #selector(toggleFromMenu), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let showItem = NSMenuItem(title: "Show Google Home…", action: #selector(showWindow), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)

        let reloadItem = NSMenuItem(title: "Reconnect", action: #selector(reconnect), keyEquivalent: "")
        reloadItem.target = self
        menu.addItem(reloadItem)

        menu.addItem(.separator())

        let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit RoomLight", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil   // restore plain click-to-toggle behaviour
    }

    @objc private func toggleFromMenu() { toggle() }

    @objc private func showWindow() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func reconnect() {
        setIcon(.off, tip: "Connecting to Google Home…")
        webView.load(URLRequest(url: homeURL))
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)   // keep the page alive; it is the connection to the light
        return false
    }

    @objc private func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func setIcon(_ style: BulbIcon.Style, tip: String) {
        guard let button = statusItem.button else { return }
        button.image = BulbIcon.image(style)
        button.title = ""
        button.toolTip = tip
    }

    private func show(_ state: String) {
        switch state {
        case "on":
            setIcon(.on, tip: "\(deviceName) is on — click to turn off")
        case "off":
            setIcon(.off, tip: "\(deviceName) is off — click to turn on")
        case "offline":
            setIcon(.unavailable, tip: "\(deviceName) is offline — check the wall switch or Wi-Fi")
        case "signin":
            setIcon(.unavailable, tip: "Sign in to Google Home — click to open")
        default:
            setIcon(.unavailable, tip: "Can't reach the \(deviceName) tile — right-click › Reconnect")
        }
    }

    // MARK: Page state

    private var needsSignIn: Bool {
        guard let url = webView.url, let host = url.host else { return false }
        return host != "home.google.com" || url.path.hasPrefix("/welcome")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let url = webView.url else { return }
        if url.host == "home.google.com" && url.path.hasPrefix("/welcome") {
            // Signed out: the marketing page. Go straight to the sign-in form.
            show("signin")
            webView.load(URLRequest(url: signInURL))
            return
        }
        if needsSignIn {
            show("signin")
            if !window.isVisible { openedForSignIn = true; showWindow() }
            return
        }
        if openedForSignIn {
            openedForSignIn = false
            window.orderOut(nil)
        }
        if let next = afterLoad {
            afterLoad = nil
            next()
        } else {
            refresh()
        }
    }

    /// A reload that fails (Wi-Fi blip, right after wake) never reaches
    /// didFinish, so without these a pending retry would leave the app
    /// "busy" and ignoring every click.
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadFailed(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loadFailed(error)
    }

    private func loadFailed(_ error: Error) {
        // A new load replacing the current one reports as cancelled; that's fine.
        if (error as NSError).code == NSURLErrorCancelled { return }
        afterLoad = nil
        finishToggle("missing")
    }

    // MARK: Toggling

    private func runTile(_ action: String, completion: @escaping (String) -> Void) {
        webView.callAsyncJavaScript(tileScript, arguments: ["name": deviceName, "action": action],
                                    in: nil, in: .defaultClient) { result in
            switch result {
            case .success(let value): completion(value as? String ?? "missing")
            case .failure:            completion("missing")
            }
        }
    }

    private func refresh() {
        guard !isBusy, !needsSignIn, !webView.isLoading else { return }
        runTile("read") { [weak self] state in
            guard let self, !self.isBusy else { return }
            self.show(state)
        }
    }

    private func toggle(retried: Bool = false) {
        guard !isBusy || retried else { return }
        if needsSignIn { show("signin"); showWindow(); return }
        isBusy = true
        statusItem.button?.appearsDisabled = true
        if !retried {
            // Last line of defence: never stay stuck ignoring clicks.
            let watchdog = DispatchWorkItem { [weak self] in
                guard let self, self.isBusy else { return }
                self.afterLoad = nil
                self.finishToggle("missing")
            }
            busyWatchdog?.cancel()
            busyWatchdog = watchdog
            DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: watchdog)
        }
        runTile("toggle") { [weak self] state in
            guard let self, self.isBusy else { return }
            if (state == "missing" || state == "nochange") && !retried {
                // Page went stale (sleep, expired session, layout change):
                // reload once and try again before giving up.
                self.afterLoad = { [weak self] in self?.toggle(retried: true) }
                self.webView.load(URLRequest(url: homeURL))
                return
            }
            self.finishToggle(state)
        }
    }

    private func finishToggle(_ state: String) {
        guard isBusy else { return }
        busyWatchdog?.cancel()
        busyWatchdog = nil
        isBusy = false
        statusItem.button?.appearsDisabled = false
        if state != "on" && state != "off" { NSSound.beep() }
        show(state)
    }

    // MARK: Debug console
    //
    // ROOMLIGHT_DEBUG=1 reads lines from stdin: "!toggle" and "!state" drive
    // the app itself, anything else runs as a JavaScript function body in the
    // Google Home page and its return value is printed.

    private func startDebugConsole() {
        Thread.detachNewThread { [weak self] in
            while let line = readLine() {
                DispatchQueue.main.async { self?.debugCommand(line) }
            }
        }
    }

    private func debugCommand(_ line: String) {
        switch line {
        case "!toggle":
            toggle()
            waitUntilIdle { print("<< toggled; icon: \(self.statusItem.button?.toolTip ?? "")"); fflush(stdout) }
        case "!state":
            runTile("read") { state in print("<< state: \(state)"); fflush(stdout) }
        default:
            webView.callAsyncJavaScript(line, arguments: [:], in: nil, in: .page) { result in
                switch result {
                case .success(let value): print("<< \(value)")
                case .failure(let error): print("!! \(error)")
                }
                fflush(stdout)
            }
        }
    }

    private func waitUntilIdle(_ done: @escaping () -> Void) {
        if isBusy {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.waitUntilIdle(done) }
        } else {
            done()
        }
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
