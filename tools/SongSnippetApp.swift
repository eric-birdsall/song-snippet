// Song Snippet.app: a tiny Dock app that serves the bundled game on
// http://127.0.0.1:8765/ (the Spotify redirect URI) and opens it in the browser.
// Click the Dock icon to reopen the game; Quit stops the server.
import AppKit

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

final class AppDelegate: NSObject, NSApplicationDelegate {
  var server: Process?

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
    guard let web = Bundle.main.resourceURL?.appendingPathComponent("web").path else { return }
    let pythons = ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
    guard let py = pythons.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
      fail("Song Snippet needs Python 3 to run its local server, and none was found.\n\nInstall it with: xcode-select --install")
      return
    }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: py)
    p.arguments = ["-m", "http.server", String(port), "--bind", "127.0.0.1", "--directory", web]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    do { try p.run(); server = p } catch { fail("Couldn't start the game server: \(error.localizedDescription)") }
  }

  @objc func openGame() { NSWorkspace.shared.open(gameURL) }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    openGame(); return false
  }

  func applicationWillTerminate(_ note: Notification) { server?.terminate() }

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
