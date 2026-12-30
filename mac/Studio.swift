import AppKit

func ink(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let base = ink(0x101114)
let studioPanel = ink(0x191a1f)
let dim = ink(0x989aa7)
let red = ink(0xff4860)
let mono = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
func label(_ s: String, _ size: CGFloat = 12, _ color: NSColor = dim) -> NSTextField {
  let v = NSTextField(labelWithString: s)
  v.textColor = color
  v.font = .systemFont(ofSize: size, weight: .semibold)
  v.lineBreakMode = .byTruncatingMiddle
  return v
}
func row(_ views: [NSView], _ padding: CGFloat = 14) -> NSStackView {
  let v = NSStackView(views: views)
  v.alignment = .centerY
  v.distribution = .fill
  for item in views where type(of: item) == NSView.self {
    item.setContentHuggingPriority(.init(1), for: .horizontal)
    item.heightAnchor.constraint(equalToConstant: 1).isActive = true
  }
  v.spacing = 10
  v.edgeInsets = NSEdgeInsets(top: 0, left: padding, bottom: 0, right: padding)
  return v
}
func fill(_ v: NSView, _ color: NSColor) {
  v.wantsLayer = true
  v.layer?.backgroundColor = color.cgColor
}
func place(_ v: NSView, in host: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
  if v.superview !== host { host.addSubview(v) }
  v.frame = NSRect(x: x, y: y, width: max(0, w), height: max(0, h))
}

final class TopClip: NSClipView {
  override var isFlipped: Bool { true }
}

final class Canvas: NSView {
  var resize: (() -> Void)?
  override func layout() {
    super.layout()
    resize?()
  }
}
final class Gutter: NSRulerView {
  override func drawHashMarksAndLabels(in rect: NSRect) {
    guard let view = clientView as? NSTextView, let manager = view.layoutManager,
      let container = view.textContainer
    else { return }
    let range = manager.glyphRange(forBoundingRect: view.visibleRect, in: container)
    let str = view.string as NSString
    guard range.length > 0 else { return }
    let first = manager.characterIndexForGlyph(at: range.location)
    var number = str.substring(to: first).filter { $0 == "\n" }.count + 1
    manager.enumerateLineFragments(forGlyphRange: range) { _, used, _, glyphs, _ in
      let i = manager.characterIndexForGlyph(at: glyphs.location)
      if i == 0 || str.character(at: i - 1) == 10 {
        let pt = self.convert(
          NSPoint(x: 0, y: used.minY + view.textContainerInset.height), from: view)
        let text = "\(number)" as NSString
        text.draw(
          at: NSPoint(x: 35 - CGFloat(text.length) * 8, y: pt.y + 1),
          withAttributes: [
            .foregroundColor: ink(0x656875),
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
          ])
        number += 1
      }
    }
  }
}

@main
final class Studio: NSObject, NSApplicationDelegate, NSTextViewDelegate, NSWindowDelegate {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1150, height: 760),
    styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
  let picture = NSImageView(), preview = NSView()
  let previewTitle = label("SIMULATOR SNAPSHOT", 10)
  lazy var closePreview = button("", "xmark", "hide")
  let canvas = Canvas(), sidebar = NSView(), files = NSStackView()
  let edit = NSTextView.scrollableTextView(), console = NSTextView.scrollableTextView()
  var editor: NSTextView { edit.documentView as! NSTextView }
  var log: NSTextView { console.documentView as! NSTextView }
  let title = label("Open a Plasma project", 14, .white), crumb = label("Editor", 13, .white)
  let status = label("Ready", 12), cursor = label(""), target = NSPopUpButton()
  var top = NSStackView(), tab = NSStackView(), strip = NSStackView(), bottom = NSStackView()
  var root: URL?, file: URL?, saved = "", urls: [URL] = []
  var running: Process?
  var dirty: Bool { editor.string != saved }
  var smoke = [String]()
  var capture: String?
  static func main() {
    let app = NSApplication.shared
    let studio = Studio()
    app.setActivationPolicy(.regular)
    app.delegate = studio
    withExtendedLifetime(studio) { app.run() }
  }
  func button(_ name: String, _ symbol: String, _ action: String) -> NSButton {
    let b = NSButton(title: name, target: self, action: #selector(click(_:)))
    b.identifier = .init(action)
    b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)
    b.imagePosition = .imageLeading
    b.bezelStyle = .rounded
    b.font = .systemFont(ofSize: 12, weight: .medium)
    return b
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    window.contentView = canvas
    window.title = "Blood Native Studio"
    window.minSize = NSSize(width: 980, height: 590)
    window.delegate = self
    window.isReleasedWhenClosed = false
    fill(canvas, ink(0x303139))
    fill(sidebar, studioPanel)
    let logo = NSImageView(
      image: NSImage(systemSymbolName: "drop.fill", accessibilityDescription: nil)!)
    logo.contentTintColor = red
    logo.symbolConfiguration = .init(pointSize: 21, weight: .bold)
    target.addItems(withTitles: ["iOS Simulator", "Android"])
    let run = button("Run", "play.fill", "run")
    run.bezelColor = ink(0xcf1438)
    top = row([
      logo, label("Blood Native", 16, .white), label("STUDIO", 11, red), NSView(),
      button("New", "plus", "new"), button("Open", "folder", "open"), NSView(), target,
      button("Doctor", "stethoscope", "doctor"), button("Build", "hammer", "build"), run,
      button("Snapshot", "camera", "snapshot"),
    ])
    tab = row([
      crumb, NSView(), button("Save", "square.and.arrow.down", "save"),
      button("Check", "checkmark.circle", "check"), button("Test", "testtube.2", "test"),
      button("Verify", "shield", "verify"),
    ])
    strip = row([
      label("OUTPUT", 11, .white), status, NSView(), button("Stop", "stop.fill", "stop"),
    ])
    bottom = row([
      label("●  Plasma", 12, red), label("Blood 0.0.27"), NSView(), cursor, label("UTF-8"),
    ])
    for v in [top, strip, tab, bottom] { fill(v, studioPanel) }
    fill(preview, base)
    preview.isHidden = true
    picture.imageScaling = .scaleProportionallyUpOrDown
    picture.wantsLayer = true
    picture.layer?.masksToBounds = true
    files.orientation = .vertical
    files.alignment = .leading
    files.spacing = 9
    let scroll = NSScrollView()
    scroll.contentView = TopClip()
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.documentView = files
    for v in [editor, log] {
      v.isRichText = false
      v.isAutomaticQuoteSubstitutionEnabled = false
      v.isAutomaticDashSubstitutionEnabled = false
      v.isAutomaticTextReplacementEnabled = false
      v.isAutomaticSpellingCorrectionEnabled = false
      v.isContinuousSpellCheckingEnabled = false
      v.isAutomaticLinkDetectionEnabled = false
      v.font = mono
      v.textColor = ink(0xe3e4ea)
      v.backgroundColor = base
      v.insertionPointColor = red
      v.textContainerInset = NSSize(width: 10, height: 14)
    }
    log.isEditable = false
    log.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
    log.string = "Open a folder containing src/package.blood or create a new Plasma app."
    editor.isEditable = false
    editor.allowsUndo = true
    editor.delegate = self
    editor.usesFindBar = true
    let ruler = Gutter(scrollView: edit, orientation: .verticalRuler)
    ruler.clientView = editor
    ruler.ruleThickness = 45
    edit.verticalRulerView = ruler
    edit.hasVerticalRuler = true
    edit.rulersVisible = true
    let heading = label("PROJECT", 11)
    canvas.resize = { [unowned self] in
      let w = canvas.bounds.width
      let h = canvas.bounds.height
      place(top, in: canvas, 0, h - 60, w, 60)
      place(sidebar, in: canvas, 0, 29, 213, h - 90)
      place(heading, in: sidebar, 18, h - 129, 170, 18)
      place(title, in: sidebar, 18, h - 157, 176, 22)
      place(scroll, in: sidebar, 14, 8, 194, h - 182)
      place(tab, in: canvas, 214, h - 106, w - 214, 45)
      let pw: CGFloat = preview.isHidden ? 0 : min(310, (h - 398) * 0.46 + 34)
      place(edit, in: canvas, 214, 223, w - 214 - pw, h - 330)
      place(preview, in: canvas, w - pw + 1, 223, pw - 1, h - 330)
      place(previewTitle, in: preview, 14, h - 363, pw - 50, 20)
      place(closePreview, in: preview, pw - 37, h - 367, 30, 28)
      let width = min(pw - 28, (h - 390) * 0.46)
      place(picture, in: preview, (pw - width) / 2, 12, width, h - 390)
      picture.layer?.cornerRadius = max(0, width * 0.11)
      place(strip, in: canvas, 214, 184, w - 214, 38)
      place(console, in: canvas, 214, 29, w - 214, 154)
      place(bottom, in: canvas, 0, 0, w, 28)
    }
    let menu = NSMenu()
    for (name, items) in [
      ("Studio", [("Quit Studio", "terminate:", "q")]),
      (
        "File",
        [("Open…", "openFolder:", "o"), ("Save", "saveFile:", "s"), ("Run", "launch:", "r")]
      ),
      (
        "Edit",
        [
          ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"),
          ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
          ("Find", "performFindPanelAction:", "f"),
        ]
      ),
    ] {
      let list = NSMenu(title: name)
      menu.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = list
      for (item, selector, key) in items {
        let entry = list.addItem(
          withTitle: item, action: NSSelectorFromString(selector), keyEquivalent: key)
        if name == "File" { entry.target = self }
        if key == "f" { entry.tag = Int(NSFindPanelAction.showFindPanel.rawValue) }
      }
    }
    NSApp.mainMenu = menu
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    let args = CommandLine.arguments
    if args.count == 2 && args[1] == "--roundtrip" {
      let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try! FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
      capture = ""
      start("create", parent, "studioscratch")
      return
    }
    if args.count > 1 && args[1].hasPrefix("/") {
      load(URL(fileURLWithPath: args[1]))
    } else if let url = UserDefaults.standard.url(forKey: "project") {
      load(url)
    }
    if args.count == 4 && ["--smoke", "--preview"].contains(args[2]) {
      guard file != nil else {exit(4)}
      capture = args[3]
      smoke = args[2] == "--preview" ? ["test"] : ["doctor", "check", "test", "verify", "run"]
      next()
    }
  }
  func canLeave() -> Bool {
    if running != nil {
      NSSound.beep()
      return false
    }
    if !dirty { return true }
    let alert = NSAlert()
    alert.messageText = "Save your changes?"
    for s in ["Save", "Discard", "Cancel"] { alert.addButton(withTitle: s) }
    switch alert.runModal() {
    case .alertFirstButtonReturn: return save()
    case .alertSecondButtonReturn: return true
    default: return false
    }
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool { canLeave() }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    !window.isVisible || canLeave() ? .terminateNow : .terminateCancel
  }
  @objc func openFolder(_ sender: Any) { choose(false) }
  @objc func saveFile(_ sender: Any) { _ = save() }
  @objc func launch(_ sender: Any) { start("run") }
  func choose(_ new: Bool) {
    let picker = NSOpenPanel()
    picker.canChooseFiles = false
    picker.canChooseDirectories = true
    picker.prompt = new ? "Choose parent folder" : "Open"
    guard picker.runModal() == .OK, let url = picker.url, canLeave() else { return }
    if !new {
      load(url)
      return
    }
    let alert = NSAlert()
    alert.messageText = "New Plasma app"
    alert.informativeText = "Use lowercase letters and digits. Start with a letter."
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    alert.accessoryView = field
    alert.window.initialFirstResponder = field
    alert.addButton(withTitle: "Create")
    alert.addButton(withTitle: "Cancel")
    if alert.runModal() == .alertFirstButtonReturn { start("create", url, field.stringValue) }
  }
  func load(_ url: URL) {
    let dir = url.resolvingSymlinksInPath()
    let src = dir.appendingPathComponent("src")
    let fm = FileManager.default
    guard
      let entries = fm.enumerator(
        at: src, includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles)
    else {
      log.string = "Choose a project containing src/package.blood"
      return
    }
    var list = entries.compactMap { $0 as? URL }.filter {
      $0.pathExtension == "blood" && $0.resolvingSymlinksInPath().path.hasPrefix(dir.path + "/src/")
        && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    }.sorted { $0.path < $1.path }
    guard list.contains(where: { $0.resolvingSymlinksInPath().path == src.appendingPathComponent("package.blood").resolvingSymlinksInPath().path }) else {
      log.string = "Missing src/package.blood"
      return
    }
    for name in ["plasma.json", "plasma.name"] {
      let u = dir.appendingPathComponent(name)
      if fm.fileExists(atPath: u.path) && u.resolvingSymlinksInPath() == u { list.append(u) }
    }
    preview.isHidden = true
    picture.image = nil
    canvas.needsLayout = true
    root = dir
    urls = list
    title.stringValue = dir.lastPathComponent
    if !CommandLine.arguments.contains("--roundtrip") {
      UserDefaults.standard.set(dir, forKey: "project")
    }
    files.views.forEach { $0.removeFromSuperview() }
    files.addArrangedSubview(label("  ▾   src", 13, .white))
    for (i, url) in list.enumerated() {
      let source = url.pathExtension == "blood"
      let name =
        source ? "   " + String(url.path.dropFirst(src.path.count + 1)) : url.lastPathComponent
      let b = button(name, source ? "chevron.left.forwardslash.chevron.right" : "doc", "select")
      b.tag = i
      b.toolTip = url.path
      b.isBordered = false
      b.alignment = .left
      b.widthAnchor.constraint(equalToConstant: 181).isActive = true
      files.addArrangedSubview(b)
    }
    files.frame.size = files.fittingSize
    files.enclosingScrollView?.contentView.scroll(to: .zero)
    log.string = "Ready. Run Doctor to check your setup."
    show(list.first { $0.lastPathComponent == "main.blood" } ?? list[0])
  }
  func show(_ url: URL) {
    do {
      let text = try String(contentsOf: url, encoding: .utf8)
      saved = text
      file = url
      editor.string = text
      editor.isEditable = true
      editor.undoManager?.removeAllActions()
      editor.setSelectedRange(NSRange(location: 0, length: 0))
      editor.scrollToBeginningOfDocument(nil)
      for case let b as NSButton in files.views {
        b.contentTintColor = urls[b.tag] == url ? red : dim
      }
      update()
    } catch { log.string = error.localizedDescription }
  }
  func save() -> Bool {
    guard let url = file else { return false }
    do {
      guard try String(contentsOf: url, encoding: .utf8) == saved else {
        log.string = "File changed on disk. Copy any edits before reopening the project."
        return false
      }
      if dirty {
        try editor.string.write(to: url, atomically: true, encoding: .utf8)
        saved = editor.string
        update()
      }
      return true
    } catch {
      log.string = error.localizedDescription
      return false
    }
  }
  func textDidChange(_ notification: Notification) { update() }
  func textViewDidChangeSelection(_ notification: Notification) {
    let s = editor.string as NSString
    let pos = min(s.length, editor.selectedRange().location)
    cursor.stringValue =
      "Ln \(s.substring(to:pos).filter{$0 == "\n"}.count+1)   Col \(pos-s.lineRange(for:NSRange(location:pos,length:0)).location+1)"
  }
  func update() {
    window.isDocumentEdited = dirty
    crumb.stringValue = (file?.lastPathComponent ?? "") + (dirty ? "   •" : "")
    guard let storage = editor.textStorage else { return }
    let range = NSRange(location: 0, length: storage.length)
    storage.beginEditing()
    storage.addAttributes([.font: mono, .foregroundColor: ink(0xd6d8e0)], range: range)
    let patterns = [
      (
        #"\b(pub|namespace|struct|fn|enum|let|const|mut|match|move|test|assert|if|else|return|true|false)\b"#,
        0xff6481
      ), (#"\b[A-Z][a-zA-Z0-9_]*\b"#, 0x90c9ff), (#"\b[0-9]+\b"#, 0xcfa9ff),
      (#""[^"\n]*""#, 0xf2c887), (#"//.*"#, 0x868b9c),
    ]
    for (pattern, color) in patterns {
      for match
        in (try? NSRegularExpression(pattern: pattern).matches(in: storage.string, range: range))
        ?? []
      {
        storage.addAttribute(.foregroundColor, value: ink(color), range: match.range)
      }
    }
    storage.endEditing()
    edit.verticalRulerView?.needsDisplay = true
  }
  @objc func click(_ b: NSButton) {
    let action = b.identifier!.rawValue
    switch action {
    case "snapshot": snapshot()
    case "hide":
      preview.isHidden = true
      picture.image = nil
      canvas.needsLayout = true
    case "stop": if let task = running, task.isRunning { task.interrupt() }
    case "select": if canLeave() { show(urls[b.tag]) }
    case "new", "open": choose(action == "new")
    case "save": _ = save()
    default: start(action)
    }
  }
  func start(_ action: String, _ parent: URL? = nil, _ name: String = "") {
    guard running == nil else {
      NSSound.beep()
      return
    }
    guard let dir = parent ?? root else {
      choose(false)
      return
    }
    if parent == nil && !save() { return }
    let platform = target.indexOfSelectedItem == 0 ? "ios" : "android"
    do {
      let (task, temp, command) = try Tasks().prepare(action, platform, dir, name)
      let pipe = Pipe()
      task.standardOutput = pipe
      task.standardError = pipe
      log.string = "$ " + command + "\n"
      status.stringValue = action.capitalized + " in progress…"
      status.textColor = ink(0xf2c887)
      do { try task.run() } catch {
        if let temp { try? FileManager.default.removeItem(at: temp) }
        throw error
      }
      running = task
      DispatchQueue.global().async {
        while true {
          let bytes = pipe.fileHandleForReading.availableData
          if bytes.isEmpty { break }
          let part = String(decoding: bytes, as: UTF8.self)
          DispatchQueue.main.async {
            self.log.string += part
            self.log.scrollToEndOfDocument(nil)
          }
        }
        task.waitUntilExit()
        if let temp { try? FileManager.default.removeItem(at: temp) }
        DispatchQueue.main.async {
          self.running = nil
          let ok = task.terminationStatus == 0
          self.status.textColor = ok ? ink(0x7bdfb0) : red
          self.status.stringValue =
            action.capitalized + (ok ? " succeeded" : " failed (\(task.terminationStatus))")
          if ok && action == "create" { self.load(dir.appendingPathComponent(name)) }
          if self.capture != nil {
            print(self.log.string)
            fflush(stdout)
            if !ok { exit(1) }
            self.next()
          }
        }
      }
    } catch {
      log.string = error.localizedDescription
      if capture != nil { exit(1) }
    }
  }
  func snapshot() {
    guard target.indexOfSelectedItem == 0 else {
      log.string = "Snapshots currently support iOS Simulator only."
      return
    }
    let out = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".png")
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    task.arguments = ["simctl", "io", "booted", "screenshot", out.path]
    task.terminationHandler = { process in
      DispatchQueue.main.async {
        defer { try? FileManager.default.removeItem(at: out) }
        guard process.terminationStatus == 0, let data = try? Data(contentsOf: out),
          let image = NSImage(data: data)
        else {
          self.log.string = "Boot one iPhone simulator to take a snapshot."
          if self.capture != nil { exit(2) }
          return
        }
        self.picture.image = image
        self.preview.isHidden = false
        self.canvas.needsLayout = true
        if self.capture != nil { self.exportWindow() }
      }
    }
    do { try task.run() } catch { log.string = error.localizedDescription }
  }
  func next() {
    if !smoke.isEmpty {
      start(smoke.removeFirst())
      return
    }
    if CommandLine.arguments[1] == "--roundtrip" {
      guard let file, let root, root.lastPathComponent == "studioscratch" else { exit(3) }
      let original = saved
      editor.string = "// round trip\n" + original
      precondition(save())
      show(file)
      precondition(saved == "// round trip\n" + original)
      try! original.write(to: file, atomically: true, encoding: .utf8)
      editor.string = "stale"
      precondition(!save())
      show(file)
      precondition(saved == original)
      print("Create, edit, save, reopen and stale-write protection passed")

      try! FileManager.default.removeItem(at: root.deletingLastPathComponent())
      exit(0)
    }
    snapshot()
  }
  func exportWindow() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
      let rep = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds)!
      canvas.cacheDisplay(in: canvas.bounds, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: capture!))
      exit(0)
    }
  }
}
