// Song Snippet.app: a standalone Mac app. It serves the bundled game on
// http://127.0.0.1:8765/ (the Spotify redirect URI) with a built-in server and shows it
// in its own window. Spotify login happens in the user's normal browser (Google/Apple
// sign-in won't run inside an embedded web view); the redirect comes back to this server,
// which hands the code to the app window to finish logging in.
import AppKit
import Network
import WebKit

let port: UInt16 = 8765
let gameURL = URL(string: "http://127.0.0.1:\(port)/")!
let appUserAgent = "SongSnippetApp/1.0"

func isListening() -> Bool {
  let fd = socket(AF_INET, SOCK_STREAM, 0)
  guard fd >= 0 else { return false }
  defer { close(fd) }
  var addr = sockaddr_in()
  addr.sin_family = sa_family_t(AF_INET)
  addr.sin_port = port.bigEndian
  addr.sin_addr.s_addr = inet_addr("127.0.0.1")
  return withUnsafePointer(to: &addr) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 }
  }
}

// Minimal static file server for the bundled web folder, loopback only.
final class StaticServer {
  let root: URL
  let listener: NWListener
  let queue = DispatchQueue(label: "songsnippet.server")
  static let types = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8",
                      "json": "application/json", "webmanifest": "application/manifest+json",
                      "png": "image/png", "css": "text/css; charset=utf-8", "svg": "image/svg+xml"]
  static let loggedInPage = """
    <!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
    <title>Song Snippet</title>
    <body style="font:20px -apple-system,sans-serif;background:#141019;color:#f4eef8;display:grid;place-items:center;height:90vh;text-align:center">
    <div><div style="font-size:56px">✓</div><h1>You're logged in</h1><p>Go back to the Song Snippet app. You can close this tab.</p></div>
    """

  init(root: URL, port: UInt16) throws {
    self.root = root.standardizedFileURL
    let params = NWParameters.tcp
    params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
    params.allowLocalEndpointReuse = true
    listener = try NWListener(using: params)
    listener.newConnectionHandler = { [weak self] c in self?.handle(c) }
    listener.start(queue: queue)
  }

  var onFail: ((NWError) -> Void)? {
    didSet { listener.stateUpdateHandler = { [weak self] st in if case .failed(let e) = st { DispatchQueue.main.async { self?.onFail?(e) } } } }
  }

  // Called with the query string ("code=…&state=…") when Spotify's login redirect
  // arrives from the user's browser rather than from the app's own window.
  var onAuth: ((String) -> Void)?

  func stop() { listener.cancel() }

  func handle(_ c: NWConnection) {
    c.start(queue: queue)
    var buf = Data()
    func read() {
      c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, done, err in
        if let data { buf.append(data) }
        if buf.range(of: Data("\r\n\r\n".utf8)) != nil { return self.respond(c, buf) }
        if done || err != nil || buf.count > 1 << 20 { return c.cancel() }
        read()
      }
    }
    read()
  }

  func respond(_ c: NWConnection, _ req: Data) {
    let line = String(decoding: req.prefix(while: { $0 != 13 }), as: UTF8.self).split(separator: " ")
    var status = "200 OK", type = "text/plain", body = Data()
    if line.count < 2 || (line[0] != "GET" && line[0] != "HEAD") {
      status = "405 Method Not Allowed"
    } else {
      let parts = line[1].split(separator: "?", maxSplits: 1)
      let query = parts.count > 1 ? String(parts[1]) : ""
      let fromApp = String(decoding: req, as: UTF8.self).contains(appUserAgent)
      var path = String(parts.first ?? "/")
      path = path.removingPercentEncoding ?? path
      if path == "/" && !fromApp && (query.contains("code=") || query.contains("error=")) {
        DispatchQueue.main.async { self.onAuth?(query) }
        let page = query.contains("error=")
          ? Self.loggedInPage.replacingOccurrences(of: "✓", with: "✕").replacingOccurrences(of: "You're logged in", with: "Login cancelled")
          : Self.loggedInPage
        type = "text/html; charset=utf-8"; body = Data(page.utf8)
        return send(c, status, type, body, head: line.first == "HEAD")
      }
      if path.hasSuffix("/") { path += "index.html" }
      let file = root.appendingPathComponent(String(path.drop(while: { $0 == "/" }))).standardizedFileURL
      if file.path.hasPrefix(root.path + "/"), let d = try? Data(contentsOf: file) {
        body = d; type = Self.types[file.pathExtension.lowercased()] ?? "application/octet-stream"
      } else { status = "404 Not Found"; body = Data("Not found".utf8) }
    }
    send(c, status, type, body, head: line.first == "HEAD")
  }

  func send(_ c: NWConnection, _ status: String, _ type: String, _ body: Data, head onlyHead: Bool) {
    let head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\n" +
               "Cache-Control: no-cache\r\nConnection: close\r\n\r\n"
    var out = Data(head.utf8)
    if !onlyHead { out.append(body) }
    c.send(content: out, completion: .contentProcessed { _ in c.cancel() })
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate {
  var server: StaticServer?
  var window: NSWindow!
  var web: WKWebView!

  func applicationDidFinishLaunching(_ note: Notification) {
    buildMenu()
    if isListening() {
      return fail("Something else is already using port \(port), probably another copy of Song Snippet. Quit it and open this one again.")
    }
    startServer()
    buildWindow()
    // Wait (up to ~3 s) for the server, then load the game.
    DispatchQueue.global().async {
      for _ in 0..<30 where !isListening() { usleep(100_000) }
      DispatchQueue.main.async { self.web.load(URLRequest(url: gameURL)) }
    }
  }

  func startServer() {
    guard let root = Bundle.main.resourceURL?.appendingPathComponent("web") else { return }
    do {
      server = try StaticServer(root: root, port: port)
      server?.onFail = { [weak self] e in self?.fail("Couldn't start the game server on port \(port): \(e.localizedDescription)") }
      // Spotify sent the browser back to us after login: finish it in the app window.
      server?.onAuth = { [weak self] query in
        guard let self, let url = URL(string: gameURL.absoluteString + "?" + query) else { return }
        self.web.load(URLRequest(url: url))
        self.showWindow()
      }
    }
    catch { fail("Couldn't start the game server on port \(port): \(error.localizedDescription)") }
  }

  func buildWindow() {
    let cfg = WKWebViewConfiguration()
    cfg.websiteDataStore = .default()          // keeps the Client ID and Spotify login between launches
    cfg.applicationNameForUserAgent = appUserAgent
    web = WKWebView(frame: .zero, configuration: cfg)
    web.navigationDelegate = self
    web.uiDelegate = self
    web.setValue(false, forKey: "drawsBackground")   // no white flash before the page paints
    if #available(macOS 13.3, *) { web.isInspectable = true }

    let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let size = NSSize(width: min(1280, screen.width * 0.9), height: min(860, screen.height * 0.9))
    window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                      styleMask: [.titled, .closable, .miniaturizable, .resizable],
                      backing: .buffered, defer: false)
    window.title = "Song Snippet"
    window.titlebarAppearsTransparent = true      // title bar takes the window's dark color
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(red: 0.08, green: 0.06, blue: 0.10, alpha: 1)
    window.minSize = NSSize(width: 720, height: 560)
    window.collectionBehavior = [.fullScreenPrimary]
    window.isReleasedWhenClosed = false
    window.contentView = web
    window.center()
    window.setFrameAutosaveName("SongSnippetMain")
    showWindow()
  }

  @objc func showWindow() {
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  @objc func reload() { web.reload() }
  @objc func openInBrowser() { NSWorkspace.shared.open(gameURL) }

  // Anything that isn't the game itself (Spotify login, the developer dashboard,
  // other links) opens in the user's normal browser.
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    guard let url = action.request.url, let scheme = url.scheme, scheme == "http" || scheme == "https",
          url.host != "127.0.0.1" else { return decisionHandler(.allow) }
    NSWorkspace.shared.open(url)
    decisionHandler(.cancel)
  }

  // target="_blank" links.
  func webView(_ webView: WKWebView, createWebViewWith cfg: WKWebViewConfiguration,
               for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
    if let url = action.request.url { NSWorkspace.shared.open(url) }
    return nil
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    showWindow(); return false
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  func applicationWillTerminate(_ note: Notification) { server?.stop() }

  func fail(_ msg: String) {
    let a = NSAlert(); a.messageText = "Song Snippet"; a.informativeText = msg; a.runModal()
    NSApp.terminate(nil)
  }

  func buildMenu() {
    let main = NSMenu()
    func menu(_ title: String, _ items: [NSMenuItem]) {
      let top = NSMenuItem(), m = NSMenu(title: title)
      items.forEach(m.addItem); top.submenu = m; main.addItem(top)
    }
    func item(_ title: String, _ action: Selector, _ key: String, _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
      let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
      i.keyEquivalentModifierMask = mods; i.target = target; return i
    }
    menu("Song Snippet", [
      item("Hide Song Snippet", #selector(NSApplication.hide(_:)), "h"),
      .separator(),
      item("Quit Song Snippet", #selector(NSApplication.terminate(_:)), "q"),
    ])
    menu("Edit", [   // needed for copy/paste in text fields (Client ID, guesses)
      item("Undo", Selector(("undo:")), "z"),
      item("Redo", Selector(("redo:")), "z", [.command, .shift]),
      .separator(),
      item("Cut", #selector(NSText.cut(_:)), "x"),
      item("Copy", #selector(NSText.copy(_:)), "c"),
      item("Paste", #selector(NSText.paste(_:)), "v"),
      item("Select All", #selector(NSText.selectAll(_:)), "a"),
    ])
    menu("View", [
      item("Reload", #selector(reload), "r", target: self),
      item("Open in Browser", #selector(openInBrowser), "b", [.command, .shift], target: self),
      .separator(),
      item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
    ])
    menu("Window", [
      item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
      item("Close", #selector(NSWindow.performClose(_:)), "w"),
      .separator(),
      item("Song Snippet", #selector(showWindow), "1", target: self),
    ])
    NSApp.mainMenu = main
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
