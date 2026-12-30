import AppKit

func ink(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let base = ink(chrome.colors[0])
let studioPanel = ink(chrome.colors[1])
let dim = ink(chrome.colors[2])
let red = ink(chrome.colors[3])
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
  v.detachesHiddenViews = true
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

final class Studio: NSObject, NSApplicationDelegate, NSTextViewDelegate, NSWindowDelegate {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: chrome.sizes[0], height: chrome.sizes[1]),
    styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
  let picture = DeviceInputView(), preview = DeviceStage(), shell = DeviceShell()
  let previewTitle = label("Connecting", 12)
  let frames = LivePreview()
  let problems = NSPopUpButton(frame: .zero, pullsDown: true)
  var previewPaused = false
  var collapsed = false
  lazy var pausePreview = button("", "pause.fill", "pause")
  let androidSerial = NSPopUpButton()
  lazy var devices = row([androidSerial, button("", "arrow.clockwise", "devices")], 0)
  var platform: String { target.indexOfSelectedItem == 0 ? "ios" : "android" }
  var serial: String? {
    platform == "android" ? androidSerial.selectedItem?.representedObject as? String : nil
  }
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
  var saveMode = "off"
  lazy var welcome = welcomePanel()
  var smoke = [String]()
  var capture: String?
  static func main() {
    if CommandLine.arguments.dropFirst().first == "--designer-starter" {
      print(Designer.starterSource())
      return
    }
    if CommandLine.arguments.dropFirst().first == "--designer-sample" {
      print(Designer.sample())
      return
    }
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
    if action != "run" {
      b.isBordered = false
      b.contentTintColor = ink(0xc7cad5)
    }
    if name.isEmpty { b.imagePosition = .imageOnly }
    b.toolTip = name.isEmpty ? action.capitalized : name
    b.font = .systemFont(ofSize: 12, weight: .medium)
    if action != "run" && action != "select" { b.showsBorderOnlyWhileMouseInside = true }
    return b
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    window.contentView = canvas
    window.title = chrome.title
    window.minSize = NSSize(width: chrome.sizes[2], height: chrome.sizes[3])
    window.delegate = self
    window.isReleasedWhenClosed = false
    fill(canvas, ink(chrome.colors[4]))
    fill(sidebar, studioPanel)
    let logo = NSImageView(
      image: NSImage(systemSymbolName: "drop.fill", accessibilityDescription: nil)!)
    logo.contentTintColor = red
    logo.symbolConfiguration = .init(pointSize: 21, weight: .bold)
    target.addItems(withTitles: chrome.targets)
    target.target = self
    target.action = #selector(changeTarget)
    androidSerial.addItem(withTitle: "Auto select")
    androidSerial.target = self
    androidSerial.action = #selector(changeTarget)
    devices.isHidden = true
    devices.views.last?.toolTip = "Refresh Android emulators"
    pausePreview.toolTip = "Pause preview"
    closePreview.toolTip = "Close preview"
    guard let controls: [[String]] = try? Blood.commands.decode([] as [String]) else {
      fatalError("Studio could not load the workspace from Blood")
    }
    func controlsIn(_ group: String) -> [NSView] {
      controls.filter { $0.first == group }.flatMap { item -> [NSView] in
        if item[3] == "brand" { return [logo, label(item[1], 16, .white)] }
        if item[3] == "target" { return [target] }
        let control = button(item[1], item[2], item[3])
        if item.count > 4 { control.toolTip = item[4] }
        if item[3] == "run" { control.bezelColor = ink(0xcf1438) }
        return [control]
      }
    }
    top = toolbar(controlsIn("brand"), controlsIn("run"))
    crumb.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    tab = toolbar([crumb], controlsIn("file"))
    problems.isHidden = true
    picture.onError = { [weak self] message in self?.log.string += "\n" + message }
    status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    strip = toolbar(controlsIn("console") + [status, problems], controlsIn("stop"))
    bottom = toolbar([label("●  " + chrome.groups[4], 12, red), label(chrome.groups[5])], [cursor, label(chrome.groups[6])])
    bottom.edgeInsets = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
    for (bar, inset) in [(top, 15.0), (tab, 8.0), (strip, 5.0)] {
      bar.edgeInsets = NSEdgeInsets(top: inset, left: 14, bottom: inset, right: 14)
    }
    for v in [top, strip, tab, bottom] { fill(v, studioPanel) }
    fill(top, ink(chrome.colors[5]))
    fill(bottom, ink(chrome.colors[6]))
    preview.clipsToBounds = true
    preview.isHidden = true
    picture.imageScaling = .scaleProportionallyUpOrDown
    picture.wantsLayer = true
    picture.layer?.masksToBounds = true
    files.orientation = .vertical
    files.alignment = .leading
    files.spacing = 3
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
    editor.selectedTextAttributes = [.backgroundColor: ink(0x493044), .foregroundColor: NSColor.white]
    editor.defaultParagraphStyle = {
      let style = NSMutableParagraphStyle()
      style.lineSpacing = 3
      return style
    }()
    editor.allowsUndo = true
    editor.delegate = self
    editor.usesFindBar = true
    let ruler = Gutter(scrollView: edit, orientation: .verticalRuler)
    ruler.clientView = editor
    ruler.ruleThickness = 45
    edit.verticalRulerView = ruler
    edit.hasVerticalRuler = true
    edit.rulersVisible = true
    let heading = label(chrome.groups[0], 10)
    let shortcuts = shortcutsPanel()
    canvas.resize = { [unowned self] in
      struct Window: Encodable {
        let width, height, aspect: CGFloat
        let android, preview, collapsed: Bool
      }
      struct Frame: Decodable {
        let id, parent: String
        let x, y, w, h: CGFloat
      }
      let views: [String: NSView] = [
        "window": canvas, "toolbar": top, "sidebar": sidebar, "heading": heading,
        "title": title, "files": scroll, "taps": picture.inputToggle, "devices": devices,
        "tab": tab, "editor": edit, "stage": preview, "platform": previewTitle,
        "pause": pausePreview, "close": closePreview, "bezel": shell, "screen": picture,
        "strip": strip, "output": console, "footer": bottom, "shortcuts": shortcuts, "welcome": welcome
      ]
      let input = Window(width: canvas.bounds.width, height: canvas.bounds.height,
                         aspect: picture.image.map { $0.size.width / max(1, $0.size.height) } ?? 0.46,
                         android: !devices.isHidden, preview: !preview.isHidden, collapsed: collapsed)
      guard let frames: [Frame] = try? Blood.layout.decode(input) else { return }
      for frame in frames {
        guard let child = views[frame.id], let parent = views[frame.parent] else { continue }
        place(child, in: parent, frame.x, frame.y, frame.w, frame.h)
      }
      picture.layer?.cornerRadius = min(picture.bounds.width, picture.bounds.height) * 0.095
      console.isHidden = collapsed
    }
    installMenus()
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
    if args.count == 4 && args[2] == "--verify-report" {
      guard file != nil else { exit(4) }
      capture = args[3]
      start("verify")
      return
    }
    if [4, 5].contains(args.count) && ["--smoke", "--preview"].contains(args[2]) {
      if args.count == 5 {
        guard args[4] == "android" else { exit(4) }
        target.selectItem(at: 1)
        changeTarget(target)
      }
      guard file != nil else { exit(4) }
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
  @objc func saveFile(_ sender: Any) {

    let edited = dirty
    guard save() else { return }
    switch transition("saved", saveMode, edited ? (running == nil ? "edited" : "busy") : "clean") {
    case "run": start("verify", launchAfterCheck: true)
    case "verify": start("verify")
    case "busy": status.stringValue = "Saved. Task busy, verify manually."
    default: status.stringValue = "Saved"
    }
  }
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
    // Resolve on the filesystem before handing only local regular files to Blood.
    let candidates = entries.compactMap { $0 as? URL } +
      ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter {
        $0.pathExtension == "json" || $0.pathExtension == "name"
      }
    let paths = Set(candidates.map { $0.resolvingSymlinksInPath() }.filter {
      $0.path.hasPrefix(dir.path + "/") &&
        (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    }.map { String($0.path.dropFirst(dir.path.count + 1)) }).sorted()
    guard let names: [String] = try? Blood.project.decode(paths) else {
      log.string = "Missing src/package.blood"
      return
    }
    let list = names.map { dir.appendingPathComponent($0) }
    hidePreview()
    problems.isHidden = true
    if dir != root {
      saveMode = "off"
      updateSaveMenu()
    }
    welcome.isHidden = true
    root = dir
    urls = list
    title.stringValue = dir.lastPathComponent
    if CommandLine.arguments.count <= 2 {
      UserDefaults.standard.set(dir, forKey: "project")
    }
    files.views.forEach { $0.removeFromSuperview() }
    files.addArrangedSubview(label("  " + chrome.groups[1], 12))
    var shownConfig = false
    for (i, url) in list.enumerated() {
      let source = url.pathExtension == "blood"
      if !source && !shownConfig {
        let heading = label("  " + chrome.groups[2], 12)
        heading.heightAnchor.constraint(equalToConstant: 28).isActive = true
        files.addArrangedSubview(heading)
        shownConfig = true
      }
      let name =
        source ? "   " + String(url.path.dropFirst(src.path.count + 1)) : url.lastPathComponent
      let b = button(name, source ? "chevron.left.forwardslash.chevron.right" : "doc", "select")
      b.tag = i
      b.toolTip = url.path
      b.isBordered = false
      b.alignment = .left
      b.heightAnchor.constraint(equalToConstant: 29).isActive = true
      b.wantsLayer = true
      b.layer?.cornerRadius = 6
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
        let active = urls[b.tag] == url
        b.contentTintColor = active ? .white : ink(0xb4b8c6)
        b.layer?.backgroundColor = active ? ink(chrome.colors[7]).cgColor : nil
      }
      update()
    } catch { log.string = error.localizedDescription }
  }
  func save() -> Bool {
    guard let url = file else { return false }
    do {
      let disk = try String(contentsOf: url, encoding: .utf8)
      let decision = try Blood.save.string([disk, saved, editor.string])
      guard decision == "clean" || decision == "write" else {
        log.string = "File changed on disk. Copy any edits before reopening the project."
        return false
      }
      if decision == "write" {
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
    struct Token: Decodable { let start, length, color: Int }
    if let data = try? Blood.highlight.invoke(Data(storage.string.utf8)),
      let spans = try? JSONDecoder().decode([Token].self, from: data)
    {
      for span in spans where span.start >= 0 && span.length <= storage.length - span.start {
        storage.addAttribute(.foregroundColor, value: ink(span.color),
                             range: NSRange(location: span.start, length: span.length))
      }
    }
    storage.endEditing()
    edit.verticalRulerView?.needsDisplay = true
  }
  @objc func click(_ b: NSButton) {
    let action = b.identifier!.rawValue
    switch action {
    case "mcp": connectClient()
    case "console": toggleConsole(b)
    case "rule": editRule()
    case "preview": showPreview()
    case "pause": if previewPaused { showPreview() } else { pause() }
    case "hide": hidePreview()
    case "devices": refreshDevices()
    case "assistant": showAssistant()
    case "design": showDesigner()
    case "stop": if let task = running, task.isRunning { task.interrupt() }
    case "select": if canLeave() { show(urls[b.tag]) }
    case "new", "open": choose(action == "new")
    case "save": saveFile(b)
    default: start(action)
    }
  }
  func start(
    _ action: String, _ parent: URL? = nil, _ name: String = "", launchAfterCheck: Bool = false
  ) {
    guard running == nil else {
      NSSound.beep()
      return
    }
    guard let dir = parent ?? root else {
      choose(false)
      return
    }
    if parent == nil && !save() { return }
    do {
      let (task, temp, command) = try Tasks().prepare(action, platform, dir, name, serial: serial)
      let checkedFile = file
      let checkedText = saved
      let pipe = Pipe()
      task.standardOutput = pipe
      task.standardError = pipe
      problems.isHidden = true
      log.string = "$ " + command + "\n"
      status.stringValue = action.capitalized + " in progress…"
      status.textColor = ink(0xf2c887)
      do { try task.run() } catch {
        if let temp { try? FileManager.default.removeItem(at: temp) }
        throw error
      }
      running = task
      target.isEnabled = false
      androidSerial.isEnabled = false
      DispatchQueue.global().async {
        while true {
          let bytes = ["verify", "structure"].contains(action)
            ? pipe.fileHandleForReading.readDataToEndOfFile() : pipe.fileHandleForReading.availableData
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
          self.target.isEnabled = true
          self.androidSerial.isEnabled = true
          let ok = task.terminationStatus == 0
          self.status.textColor = ok ? ink(chrome.colors[8]) : red
          self.status.stringValue =
            action.capitalized + (ok ? " succeeded" : " failed (\(task.terminationStatus))")
          var regression = false
          if ["verify", "structure"].contains(action),
            let report = Verification.parse(self.log.string)
          {
            if task.terminationStatus == 2 { self.status.stringValue = "Verify inconclusive" }
            self.log.string = report.summary + "\n\n" + self.log.string.replacingOccurrences(of: dir.path, with: ".")
            self.log.scrollToBeginningOfDocument(nil)
            if report.output != nil {
              regression = true
              let test = dir.appendingPathComponent("src/verified_regression_tests.blood")
              if !self.urls.contains(test) && test.resolvingSymlinksInPath() == test {
                let item = self.button("   Regression tests", "testtube.2", "select")
                item.tag = self.urls.count
                item.toolTip = test.path
                item.isBordered = false
                self.urls.append(test)
                self.files.addArrangedSubview(item)
                self.files.frame.size = self.files.fittingSize
              }
            }
          }
          if !ok { self.refreshProblems(regression) }
          if launchAfterCheck && ok {
            let unchanged = self.file == checkedFile && !self.dirty && self.saved == checkedText
            if self.transition("verified", "run", unchanged ? "unchanged" : "edited") == "launch" {
              self.start("run")
            } else {
              self.status.stringValue = "Edited during verification. Run skipped."
            }
            return
          }
          if ok && action == "run" {
            self.log.string =
              "Built and launched " + dir.lastPathComponent + " on " + self.platform + ".\n"
              + self.log.string
              .replacingOccurrences(of: dir.path, with: ".")
              .replacingOccurrences(
                of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
            if self.capture == nil { self.showPreview() }
          }
          if ok && action == "create" { self.load(dir.appendingPathComponent(name)) }
          if self.capture != nil {
            print(self.log.string)
            fflush(stdout)
            if CommandLine.arguments.contains("--verify-report") {
              if regression && !self.problems.isHidden { self.exportWindow() } else { exit(3) }
              return
            }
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
  func next() {
    if !smoke.isEmpty {
      start(smoke.removeFirst())
      return
    }
    if CommandLine.arguments.dropFirst().first == "--roundtrip" {
      guard let file, let root, root.lastPathComponent == "studioscratch" else { exit(3) }
      let original = saved
      editor.string = "// round trip\n" + original
      guard save() else { print(log.string); exit(3) }
      show(file)
      guard saved == "// round trip\n" + original else { exit(3) }
      try! original.write(to: file, atomically: true, encoding: .utf8)
      editor.string = "stale"
      guard !save() else { exit(3) }
      show(file)
      guard saved == original else { exit(3) }
      print("Create, edit, save, reopen and stale-write protection passed")

      try! FileManager.default.removeItem(at: root.deletingLastPathComponent())
      exit(0)
    }
    showPreview()
  }
  func exportWindow() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
      guard let rep = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds), let capture else { exit(4) }
      canvas.cacheDisplay(in: canvas.bounds, to: rep)
      do {
        guard let image = rep.representation(using: .png, properties: [:]) else { exit(4) }
        try image.write(to: URL(fileURLWithPath: capture), options: .atomic)
      } catch { print(error.localizedDescription); exit(4) }
      exit(0)
    }
  }
}

extension Studio {
  @objc func changeTarget(_ sender: NSPopUpButton) {
    devices.isHidden = platform != "android"
    if sender === target && !devices.isHidden { refreshDevices() }
    canvas.needsLayout = true
    switch transition("target", previewPaused ? "paused" : "playing", preview.isHidden ? "hidden" : "visible") {
    case "hide": hidePreview()
    case "resume": showPreview()
    default: break
    }
  }

  func refreshDevices() {
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let result = Result { try Tasks().androidDevices() }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.platform == "android" else { return }
        switch result {
        case .success(let entries):
          let old = self.serial
          self.androidSerial.removeAllItems()
          self.androidSerial.addItem(withTitle: "Auto select")
          for name in entries {
            self.androidSerial.addItem(withTitle: name)
            self.androidSerial.lastItem?.representedObject = name
          }
          if let old {
            if !entries.contains(old) {
              self.androidSerial.addItem(withTitle: old)
              self.androidSerial.lastItem?.representedObject = old
            }
            self.androidSerial.selectItem(withTitle: old)
          }
        case .failure(let error):
          if self.running == nil { self.log.string = error.localizedDescription }
        }
      }
    }
  }

  func showPreview() {
    guard let root else {
      log.string = "Open a Plasma app to preview it."
      return
    }
    preview.isHidden = false
    previewPaused = false
    picture.image = nil
    previewTitle.stringValue = "CONNECTING"
    previewTitle.textColor = dim
    pausePreview.image = NSImage(
      systemSymbolName: "pause.fill", accessibilityDescription: "Pause preview")
    pausePreview.toolTip = "Pause preview"
    canvas.needsLayout = true
    var count = 0
    let start = ProcessInfo.processInfo.systemUptime
    picture.disconnect()
    frames.start(platform: platform, project: root, serial: serial) { [weak self] frame in
      guard let self else { return }
      switch frame {
      case .success(let image):
        if self.picture.image?.size != CGSize(width: image.width, height: image.height) {
          self.canvas.needsLayout = true
        }
        self.picture.image = NSImage(cgImage: image, size: .zero)
        self.picture.bind(serial: self.frames.androidSerial, pixelSize: self.frames.pixelSize)
        self.previewTitle.textColor = ink(chrome.colors[8])
        self.previewTitle.stringValue =
          self.platform == "ios" ? "●  iOS Simulator" : "●  Android emulator"
        if self.capture != nil {
          count += 1
          let elapsed = ProcessInfo.processInfo.systemUptime - start
          if elapsed > 45 {
            print("No rendered UI in the preview")
            exit(5)
          }
          if count >= 3 && elapsed >= 2 && PreviewEvidence.hasContent(image) {
            self.frames.stop()
            print("Live preview received \(count) frames on \(self.platform)")
            self.exportWindow()
          }
        }
      case .failure(let error):
        self.pause()
        self.previewTitle.stringValue = "OFFLINE"
        self.previewTitle.textColor = red
        self.picture.image = nil
        self.log.string += "\nPreview stopped. " + error.localizedDescription + "\n"
        self.log.scrollToEndOfDocument(nil)
        if self.capture != nil {
          print(self.log.string)
          exit(2)
        }
      }
    }
  }

  func stopFrames() {
    frames.stop()
    picture.disconnect()
  }

  func pause() {
    stopFrames()
    previewPaused = true
    previewTitle.stringValue = "PAUSED"
    previewTitle.textColor = dim
    pausePreview.image = NSImage(
      systemSymbolName: "play.fill", accessibilityDescription: "Resume preview")
    pausePreview.toolTip = "Resume preview"
  }

  func hidePreview() {
    stopFrames()
    preview.isHidden = true
    picture.image = nil
    canvas.needsLayout = true
  }

  func windowWillClose(_ notification: Notification) { stopFrames() }
  func applicationWillTerminate(_ notification: Notification) { stopFrames() }
  func windowDidMiniaturize(_ notification: Notification) { stopFrames() }
  func applicationDidHide(_ notification: Notification) { stopFrames() }
  func windowDidDeminiaturize(_ notification: Notification) { resumeIfVisible() }
  func applicationDidUnhide(_ notification: Notification) { resumeIfVisible() }

  func resumeIfVisible() {
    if !preview.isHidden && !previewPaused && !window.isMiniaturized && !NSApp.isHidden {
      showPreview()
    }
  }
}


@_cdecl("studio_mac_run")
public func studioMacRun() -> Int32 {
  Studio.main()
  return 0
}
