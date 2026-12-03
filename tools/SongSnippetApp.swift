// Song Snippet.app: a tiny Dock app that serves the bundled game on
// http://127.0.0.1:8765/ (the Spotify redirect URI) and opens it in the browser.
// Click the Dock icon to reopen the game; Quit stops the server.
// The server is built in (Network framework), so the app needs nothing else installed.
import AppKit
import Network

let port: UInt16 = 8765
let gameURL = URL(string: "http://127.0.0.1:\(port)/")!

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
      var path = String(line[1].split(separator: "?", maxSplits: 1).first ?? "/")
      path = path.removingPercentEncoding ?? path
      if path.hasSuffix("/") { path += "index.html" }
      let file = root.appendingPathComponent(String(path.drop(while: { $0 == "/" }))).standardizedFileURL
      if file.path.hasPrefix(root.path + "/"), let d = try? Data(contentsOf: file) {
        body = d; type = Self.types[file.pathExtension.lowercased()] ?? "application/octet-stream"
      } else { status = "404 Not Found"; body = Data("Not found".utf8) }
    }
    let head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\n" +
               "Cache-Control: no-cache\r\nConnection: close\r\n\r\n"
    var out = Data(head.utf8)
    if line.first != "HEAD" { out.append(body) }
    c.send(content: out, completion: .contentProcessed { _ in c.cancel() })
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  var server: StaticServer?

  func applicationDidFinishLaunching(_ note: Notification) {
    buildMenu()
    if !isListening() { startServer() }
    // Wait (up to ~3 s) for the server, then open the game.
    DispatchQueue.global().async {
      for _ in 0..<30 where !isListening() { usleep(100_000) }
      DispatchQueue.main.async { self.openGame() }
    }
  }

  func startServer() {
    guard let web = Bundle.main.resourceURL?.appendingPathComponent("web") else { return }
    do {
      server = try StaticServer(root: web, port: port)
      server?.onFail = { [weak self] e in self?.fail("Couldn't start the game server on port \(port): \(e.localizedDescription)") }
    }
    catch { fail("Couldn't start the game server on port \(port): \(error.localizedDescription)") }
  }

  @objc func openGame() { NSWorkspace.shared.open(gameURL) }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    openGame(); return false
  }

  func applicationWillTerminate(_ note: Notification) { server?.stop() }

  func fail(_ msg: String) {
    let a = NSAlert(); a.messageText = "Song Snippet"; a.informativeText = msg; a.runModal()
    NSApp.terminate(nil)
  }

  func buildMenu() {
    let main = NSMenu(), item = NSMenuItem(); main.addItem(item)
    let m = NSMenu()
    m.addItem(withTitle: "Open Game", action: #selector(openGame), keyEquivalent: "o").target = self
    m.addItem(.separator())
    m.addItem(withTitle: "Quit Song Snippet", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.submenu = m
    NSApp.mainMenu = main
  }

  // Right-click on the Dock icon.
  func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    let m = NSMenu()
    m.addItem(withTitle: "Open Game", action: #selector(openGame), keyEquivalent: "").target = self
    return m
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
