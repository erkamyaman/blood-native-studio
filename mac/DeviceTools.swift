import AppKit
import CryptoKit
import ImageIO

struct DeviceTools {
  struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }
  let project: URL
  let target: String
  let android: Bool
  let resources: URL

  private func run(_ executable: URL, _ args: [String], _ error: String) throws -> Data {
    let task = Process()
    task.executableURL = executable
    task.arguments = args
    task.standardError = FileHandle.nullDevice
    task.standardInput = FileHandle.nullDevice
    let output = Pipe()
    task.standardOutput = output
    try task.run()
    let stop = DispatchWorkItem {
      guard task.isRunning else { return }
      task.terminate()
      DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
        if task.isRunning { kill(task.processIdentifier, SIGKILL) }
      }
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: stop)
    defer { stop.cancel() }
    var data = Data()
    while true {
      let part = output.fileHandleForReading.availableData
      if part.isEmpty { break }
      data.append(part)
      if data.count > 32 * 1024 * 1024 {
        task.terminate()
        throw Failure("Device output exceeded 32 MB.")
      }
    }
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw Failure(error) }
    return data
  }

  private var xcrun: URL { URL(fileURLWithPath: "/usr/bin/xcrun") }

  private func emulator() throws -> URL {
    let tools = AndroidTools(resources: resources)
    guard android, target.range(of: #"^emulator-[0-9]+\z"#, options: .regularExpression) != nil,
      try tools.devices().contains(target),
      try text(tools.adb, ["-s", target, "shell", "getprop", "ro.kernel.qemu"]) == "1"
    else { throw Failure("Select a running Android emulator. Physical devices are excluded.") }
    return tools.adb
  }

  private func checkSimulator() throws {
    guard !android, try Simulator.selected(target, from: Simulator.list()).booted else {
      throw Failure("Select a running simulator.")
    }
  }

  private func text(_ executable: URL, _ args: [String]) throws -> String {
    String(
      decoding: try run(
        executable, args, "Could not query the selected device. Check that the app is running."),
      as: UTF8.self
    ).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func rotate() throws {
    let reply = try text(emulator(), ["-s", target, "emu", "rotate"])
    guard reply == "OK" else { throw Failure("This emulator could not rotate.") }
  }

  func screenshot() throws -> Data {
    let data: Data
    if android {
      data = try run(
        emulator(), ["-s", target, "exec-out", "screencap", "-p"], "Android screenshot failed.")
    } else {
      try checkSimulator()
      let fm = FileManager.default
      let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try fm.createDirectory(
        at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
      defer { try? fm.removeItem(at: dir) }
      let file = dir.appendingPathComponent("screen.png")
      _ = try run(
        xcrun, ["simctl", "io", target, "screenshot", "--type=png", file.path],
        "iOS screenshot failed.")
      data = try Data(contentsOf: file)
    }
    guard let image = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceGetType(image) as String? == "public.png",
      CGImageSourceGetStatus(image) == .statusComplete
    else { throw Failure("No complete PNG was received.") }
    return data
  }

  func identifier() throws -> String {
    let file = project.appendingPathComponent("plasma.name")
    if FileManager.default.fileExists(atPath: file.path) {
      let meta = try file.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
      ])
      guard meta.isRegularFile == true, meta.isSymbolicLink != true, let size = meta.fileSize,
        size <= 128
      else {
        throw Failure("Use a regular plasma.name file from a Plasma starter.")
      }
      let name = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .newlines)
      guard name.range(of: #"^[a-z][a-z0-9]{0,39}\z"#, options: .regularExpression) != nil else {
        throw Failure("Invalid plasma.name. Use the app identifier from your starter.")
      }
      return "dev.bloodnative.plasma." + name
    }
    // Plasma hashes the physical path returned by pwd -P, including /private.
    guard let physical = realpath(project.path, nil) else {
      throw Failure("Cannot resolve the project folder.")
    }
    defer { free(physical) }
    let path = String(cString: physical)
    if let tasks = try? Tasks(),
      project.resolvingSymlinksInPath().path
        == URL(fileURLWithPath: tasks.paths[0]).appendingPathComponent("examples/tour")
        .resolvingSymlinksInPath().path
    {
      return android ? "dev.bloodnative.tour" : "dev.bloodnative.tour.standalone"
    }
    let suffix = SHA256.hash(data: Data(path.utf8)).prefix(10).map { String(format: "%02x", $0) }
      .joined()
    return "dev.bloodnative.local.app" + suffix
  }

  static func simulatorPID(_ output: String, app: String) -> Int? {
    for line in output.split(whereSeparator: \.isNewline) {
      let row = line.split(whereSeparator: \.isWhitespace)
      if row.count == 3, row[2].hasPrefix("UIKitApplication:" + app + "["), let pid = Int(row[0]),
        pid > 0
      {
        return pid
      }
    }
    return nil
  }

  func logs() throws -> String {
    let app = try identifier()
    let stream: String
    if android {
      let adb = try emulator()
      let result = try text(adb, ["-s", target, "shell", "pidof", app])
      guard let pid = Int(result), pid > 0 else {
        throw Failure("Run this app on the selected emulator first.")
      }
      stream = try text(
        adb, ["-s", target, "logcat", "-d", "--pid=\(pid)", "-t", "200", "-v", "threadtime"])
    } else {
      try checkSimulator()
      let command = ["simctl", "spawn", target]
      let list = try text(xcrun, command + ["launchctl", "list"])
      guard let pid = Self.simulatorPID(list, app: app) else {
        throw Failure("Run this app on the selected simulator first.")
      }
      stream = try text(
        xcrun,
        command + ["log", "show", "--style", "compact", "--last", "5m", "--process", String(pid)])
    }
    return stream.split(whereSeparator: \.isNewline).suffix(200).joined(separator: "\n")
  }
}

private final class DevicePanel: NSObject, NSSearchFieldDelegate {
  let tools: DeviceTools
  let panel = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 700, height: 468), styleMask: [.titled],
    backing: .buffered, defer: false)
  let output = NSTextView()
  let search = NSSearchField()
  let status = label("Only the running app’s process is queried.", 12)
  var buttons = [NSButton]()
  var lines = ""
  init(_ tools: DeviceTools) {
    self.tools = tools
    super.init()
    let host = panel.contentView!
    panel.title = "Device tools"
    panel.isReleasedWhenClosed = false
    place(
      label(tools.project.lastPathComponent + "  /  " + tools.target, 14, .labelColor), in: host,
      18, 422, 660, 26)
    search.placeholderString = "Filter recent logs"
    search.delegate = self
    place(search, in: host, 18, 384, 480, 28)
    let scroll = NSScrollView()
    place(scroll, in: host, 18, 84, 664, 290)
    scroll.hasVerticalScroller = true
    output.isEditable = false
    output.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
    output.isVerticallyResizable = true
    output.textContainer?.widthTracksTextView = true
    output.frame.size = scroll.contentSize
    output.autoresizingMask = [.width]
    output.textContainerInset = NSSize(width: 8, height: 8)
    output.string = "Load up to 200 recent lines from this app."
    place(label("Screenshots include the entire device display.", 11), in: host, 350, 18, 265, 22)
    scroll.documentView = output
    place(status, in: host, 18, 57, 660, 21)
    func button(_ title: String, _ action: Selector, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) {
      let b = NSButton(title: title, target: self, action: action)
      place(b, in: host, x, y, width, 34)
      buttons.append(b)
    }
    button("Load app logs", #selector(refresh), 505, 381, 180)
    button("Save screenshot…", #selector(save), 12, 12, 180)
    if tools.android { button("Rotate 90°", #selector(rotate), 196, 12, 136) }
    button("Done", #selector(done), 584, 12, 102)
    buttons.last?.keyEquivalent = "\u{1b}"
  }

  func controlTextDidChange(_ obj: Notification) { filter() }
  func filter() {
    let query = search.stringValue
    output.string = lines.split(whereSeparator: \.isNewline).filter {
      query.isEmpty || $0.localizedCaseInsensitiveContains(query)
    }.joined(separator: "\n")
    if output.string.isEmpty { output.string = "No matching log lines." }
  }
  func performTask<T>(_ job: @escaping (DeviceTools) throws -> T, _ finish: @escaping (T) -> Void) {
    buttons.dropLast().forEach { $0.isEnabled = false }
    status.stringValue = "Waiting for device…"
    DispatchQueue.global(qos: .userInitiated).async { [tools] in
      let result = Result { try job(tools) }
      DispatchQueue.main.async { [self] in
        guard panel.sheetParent != nil else { return }
        buttons.forEach { $0.isEnabled = true }
        switch result {
        case .success(let response): finish(response)
        case .failure(let error): status.stringValue = error.localizedDescription
        }
      }
    }
  }
  @objc func done() { panel.sheetParent?.endSheet(panel) }
  @objc func refresh() {
    lines = ""
    output.string = ""
    performTask({ try $0.logs() }) { [self] logs in
      lines = logs
      filter()
      status.stringValue = "Loaded at " + Date().formatted(date: .omitted, time: .standard)
    }
  }
  @objc func rotate() {
    performTask({ try $0.rotate() }) { [self] in status.stringValue = "Rotation requested." }
  }
  @objc func save() {
    performTask({ try $0.screenshot() }) { [self] png in
      let save = NSSavePanel()
      save.allowedContentTypes = [.png]
      save.nameFieldStringValue = tools.project.lastPathComponent + ".png"
      save.beginSheetModal(for: panel) { [self] result in
        guard result == .OK, let url = save.url else {
          status.stringValue = "Save cancelled."
          return
        }
        performTask({ _ in try png.write(to: url, options: .atomic) }) { [self] in
          status.stringValue = "Saved " + url.lastPathComponent
        }
        status.stringValue = "Saving screenshot…"
      }
    }
  }
}

extension Studio {
  func showDeviceTools() {
    guard let root, let serial, !serial.hasPrefix("avd:") else {
      let alert = NSAlert()
      alert.messageText = "Open a Plasma project and select a running device in the sidebar."
      alert.beginSheetModal(for: window)
      return
    }
    let view = DevicePanel(
      DeviceTools(
        project: root, target: serial, android: platform == "android",
        resources: Bundle.main.resourceURL!))
    window.beginSheet(view.panel) { _ in withExtendedLifetime(view) {} }
  }
}
