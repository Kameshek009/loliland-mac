import Cocoa
import WebKit

// ── Config ───────────────────────────────────────────────────────────────────
let PORT: UInt16 = 12450
let LAUNCHER_URL = "http://127.0.0.1:12450/ru/launcher?host=http://127.0.0.1:12450"
let LOG_PATH = "/tmp/ll-native.log"

// launcher.jar bundled inside the .app (for self-contained / fresh-Mac installs).
func bundledLauncherJar() -> String? {
    if let r = Bundle.main.resourcePath {
        let p = "\(r)/launcher.jar"
        if FileManager.default.fileExists(atPath: p) { return p }
    }
    return nil
}

// Returns a writable working dir that contains launcher.jar. Prefers an existing
// install (keeps the user's login + downloaded game), otherwise bootstraps a
// clean dir from the bundled launcher.jar — no Wine path required on fresh Macs.
func resolveWorkDir() -> String? {
    let fm = FileManager.default
    let home = NSHomeDirectory()
    let user = NSUserName()

    let legacy = "\(home)/.wine/drive_c/users/\(user)/AppData/Roaming/.loliland"
    if fm.fileExists(atPath: "\(legacy)/launcher.jar") { return legacy }

    let clean = "\(home)/Library/Application Support/LoliLand/launcher"
    if fm.fileExists(atPath: "\(clean)/launcher.jar") { return clean }

    guard let src = bundledLauncherJar() else { return nil }
    do {
        try fm.createDirectory(atPath: clean, withIntermediateDirectories: true)
        try fm.copyItem(atPath: src, toPath: "\(clean)/launcher.jar")
        return clean
    } catch {
        return nil
    }
}

// llhide agent that moves the launcher's empty window off-screen.
// Prefer the copy bundled in the .app; fall back to the dev build location.
func agentJarPath() -> String? {
    if let r = Bundle.main.resourcePath {
        let bundled = "\(r)/llhide-agent.jar"
        if FileManager.default.fileExists(atPath: bundled) { return bundled }
    }
    let dev = "\(NSHomeDirectory())/loliland-launcher/llhide-agent.jar"
    return FileManager.default.fileExists(atPath: dev) ? dev : nil
}

func javaPath() -> String {
    // Prefer the JRE bundled inside the .app (self-contained, works on any M1).
    if let r = Bundle.main.resourcePath {
        let bundled = "\(r)/jre/bin/java"
        if FileManager.default.isExecutableFile(atPath: bundled) { return bundled }
    }
    let liberica = "/Library/Java/JavaVirtualMachines/liberica-jdk-17-full.jdk/Contents/Home/bin/java"
    if FileManager.default.isExecutableFile(atPath: liberica) { return liberica }
    // Fallback: ask java_home for any 17
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/libexec/java_home")
    p.arguments = ["-v", "17"]
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = Pipe()
    try? p.run()
    p.waitUntilExit()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    if let s = String(data: data, encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
        let jp = "\(s)/bin/java"
        if FileManager.default.isExecutableFile(atPath: jp) { return jp }
    }
    return "/usr/bin/java"
}

// TCP connect probe — true if something is listening on 127.0.0.1:PORT.
func portIsOpen(_ port: UInt16) -> Bool {
    let sock = socket(AF_INET, SOCK_STREAM, 0)
    if sock < 0 { return false }
    defer { close(sock) }
    var addr = sockaddr_in()
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = port.bigEndian
    inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr)
    let r = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    return r == 0
}

// ── App ──────────────────────────────────────────────────────────────────────
class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    var statusLabel: NSTextField!
    var spinner: NSProgressIndicator!
    var backend: Process?
    var didLoadOnce = false
    var quitting = false
    var failed = false

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildWindow()
        ensureBackendThenLoad()
        NSApp.activate(ignoringOtherApps: true)
    }

    func buildWindow() {
        let rect = NSRect(x: 0, y: 0, width: 1100, height: 680)
        window = NSWindow(contentRect: rect,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "LoliLand"
        window.center()
        window.minSize = NSSize(width: 900, height: 560)

        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        webView = WKWebView(frame: rect, configuration: cfg)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isHidden = true
        window.contentView?.addSubview(webView)

        // Loading overlay
        spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .regular
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.startAnimation(nil)

        statusLabel = NSTextField(labelWithString: "Запуск LoliLand…")
        statusLabel.font = NSFont.systemFont(ofSize: 14)
        statusLabel.alignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        if let cv = window.contentView {
            cv.addSubview(spinner)
            cv.addSubview(statusLabel)
            NSLayoutConstraint.activate([
                spinner.centerXAnchor.constraint(equalTo: cv.centerXAnchor),
                spinner.centerYAnchor.constraint(equalTo: cv.centerYAnchor),
                statusLabel.centerXAnchor.constraint(equalTo: cv.centerXAnchor),
                statusLabel.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 14),
            ])
        }

        window.makeKeyAndOrderFront(nil)
    }

    func ensureBackendThenLoad() {
        if portIsOpen(PORT) {
            // Backend already running (e.g. from a prior run) — just load.
            waitForPortThenLoad()
            return
        }
        let java = javaPath()
        guard let dir = resolveWorkDir() else {
            fail("launcher.jar не найден и не удалось развернуть из бандла.")
            return
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: java)
        var jvmArgs: [String] = []
        // Hide the launcher's own (empty/black) Swing+CEF window: keep it created
        // — the launcher aborts otherwise — but move it off-screen via our agent,
        // and drop its Dock icon. The web UI lives in this app's window instead.
        if let agent = agentJarPath() {
            jvmArgs.append("-javaagent:\(agent)")
        }
        jvmArgs.append("-Dapple.awt.UIElement=true")
        proc.arguments = jvmArgs + ["-jar", "launcher.jar"]
        proc.currentDirectoryURL = URL(fileURLWithPath: dir)
        if let logFH = FileHandle(forWritingAtPath: LOG_PATH) {
            logFH.truncateFile(atOffset: 0)
            proc.standardOutput = logFH
            proc.standardError = logFH
        } else {
            FileManager.default.createFile(atPath: LOG_PATH, contents: nil)
            if let fh = FileHandle(forWritingAtPath: LOG_PATH) {
                proc.standardOutput = fh
                proc.standardError = fh
            }
        }
        proc.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.backendDidExit() }
        }
        do {
            try proc.run()
            backend = proc
        } catch {
            fail("Не удалось запустить Java:\n\(error.localizedDescription)")
            return
        }
        waitForPortThenLoad()
    }

    func waitForPortThenLoad(attempt: Int = 0) {
        if portIsOpen(PORT) {
            statusLabel.stringValue = "Загрузка интерфейса…"
            let url = URL(string: LAUNCHER_URL)!
            webView.load(URLRequest(url: url))
            return
        }
        if attempt >= 60 { // ~30s
            fail("Бэкенд не поднялся на :\(PORT) за 30 c.\nЛог: \(LOG_PATH)")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.waitForPortThenLoad(attempt: attempt + 1)
        }
    }

    func backendDidExit() {
        if quitting { return }
        if didLoadOnce {
            // Launcher closed itself after pressing Play — game is launching. Quit cleanly.
            quitting = true
            NSApp.terminate(nil)
        } else {
            fail("Бэкенд завершился до загрузки интерфейса.\nЛог: \(LOG_PATH)")
        }
    }

    func fail(_ msg: String) {
        if quitting || failed { return }
        failed = true
        spinner?.stopAnimation(nil)
        spinner?.isHidden = true
        statusLabel?.stringValue = msg
        let a = NSAlert()
        a.messageText = "LoliLand"
        a.informativeText = msg
        a.alertStyle = .warning
        a.addButton(withTitle: "OK")
        a.runModal()
    }

    // MARK: WKNavigationDelegate
    func webView(_ wv: WKWebView, didFinish nav: WKNavigation!) {
        if !didLoadOnce {
            didLoadOnce = true
            spinner.stopAnimation(nil)
            spinner.isHidden = true
            statusLabel.isHidden = true
            webView.isHidden = false
        }
    }

    func webView(_ wv: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // Only a real click on a link to an external host goes to the browser;
        // programmatic loads / iframes to other hosts stay in the web view.
        if action.navigationType == .linkActivated,
           let url = action.request.url, let host = url.host,
           host != "127.0.0.1", host != "localhost" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // MARK: WKUIDelegate — handle target=_blank / window.open
    func webView(_ wv: WKWebView, createWebViewWith cfg: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { NSWorkspace.shared.open(url) }
        return nil
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ note: Notification) {
        // Don't leave the launcher backend running if the user just closes the
        // window. (When the game launches, the backend has already exited itself,
        // and the game is a detached process we never touch.)
        if let b = backend, b.isRunning { b.terminate() }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
