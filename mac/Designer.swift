import AppKit

private let tones = [0xFF5369, 0x73D9B7, 0x91B8FF, 0xF5F5F8, 0xABB1C1]

private enum Kind: String, CaseIterable, Codable {
  case title = "Title"
  case text = "Text"
  case toggle = "Switch"
  case button = "Button"
  case task = "Task"
  case progress = "Progress"
  case reset = "Reset"
  case section = "Section"

  var filled: Bool { self == .button || self == .task || self == .reset }
  var symbol: String {
    switch self {
    case .title: return "textformat.size.larger"
    case .text: return "text.alignleft"
    case .toggle: return "switch.2"
    case .button: return "rectangle.roundedtop"
    case .task: return "checkmark.circle"
    case .progress: return "chart.bar"
    case .reset: return "arrow.counterclockwise"
    case .section: return "rectangle.stack"
    }
  }
  var help: String {
    switch self {
    case .title: return "Bold heading for the screen or a section."
    case .text: return "Supporting text in your layout."
    case .button: return "Increments the shared tap counter."
    case .toggle: return "Starts on. Each switch keeps its own state."
    case .progress: return "Counts completed tasks on this screen."
    case .task: return "Tap in the running app to mark it done. Color applies when checked."
    case .reset: return "Clears completed tasks on this screen."
    case .section:
      return
        "Groups the layers below this header until the next section. Drag a layer across the header to change its group."
    }
  }
}

private struct Element: Codable {
  let kind: Kind
  var caption: String
  var size: Int
  var tint: Int
  init(_ kind: Kind, _ text: String? = nil) {
    self.kind = kind
    caption = text ?? kind.rawValue
    size = kind == .title ? 32 : 16
    tint = kind == .title || kind == .toggle ? 3 : kind == .text ? 4 : 0
  }

}

private final class DesignControl: NSButton {
  var track: ((NSEvent, Bool) -> Void)?
  override func mouseDown(with event: NSEvent) {
    guard let track, let window, isEnabled else {
      super.mouseDown(with: event)
      return
    }
    let start = event.locationInWindow
    var dragging = false
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      let point = next.locationInWindow
      if next.type == .leftMouseUp {
        if dragging {
          track(next, true)
        } else if bounds.contains(convert(point, from: nil)) {
          performClick(nil)
        }
        return
      }
      if hypot(start.x - point.x, start.y - point.y) >= 4 { dragging = true }
      if dragging { track(next, false) }
    }
  }
}

final class Designer: NSObject, NSTextFieldDelegate {
  private struct Composition: Codable {
    let items: [Element]
    let selected: Int
  }
  private struct Edit: Encodable {
    let state: Composition
    let action: String
    let index: Int
    let text: String
    let size, tint: Int
  }
  private static let initial: Composition = try! Blood.starter.decode([String]())
  private static var starter: [Element] { initial.items }

  static func starterSource() -> String { source(starter) }

  static func sample() -> String {
    source(starter + [Element(.text, #"A "quote", a \ and ${name} 🩸"#)])
  }

  private static func source(_ items: [Element]) -> String {
    (try? Blood.design.string(items)) ?? ""
  }

  private static let marker = "// Studio layout "
  private static func export(_ items: [Element]) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let body = source(items)
    guard !body.isEmpty, let data = try? encoder.encode(items) else { return "" }
    return body + marker + String(decoding: data, as: UTF8.self) + "\n"
  }

  private static func restore(_ current: String) -> Composition? {
    guard let line = current.split(separator: "\n").last, line.hasPrefix(marker),
      let items = try? JSONDecoder().decode(
        [Element].self, from: Data(line.dropFirst(marker.count).utf8)),
      !items.isEmpty,
      items.allSatisfy({ tones.indices.contains($0.tint) && (12...40).contains($0.size) }),
      export(items) == current
    else { return nil }
    return Composition(items: items, selected: 0)
  }
  private var state = Composition(items: [], selected: 0)
  private var items: [Element] { state.items }
  private var selected: Int { state.selected }
  private var undoStack = [Composition](), redoStack = [Composition]()
  private var typing = false
  private let panel = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 1100, height: 672), styleMask: [.titled],
    backing: .buffered, defer: false)
  private let caption = NSTextField(), size = NSPopUpButton(), preview = NSScrollView(),
    outline = NSScrollView()
  private let components = NSView(), layers = NSView(), inspector = NSView()
  private let name = label("", 17, .white), hint = label("", 13),
    empty = label("Select a layer to edit it.", 13)
  private let code = NSScrollView(), sourceView = NSTextView()
  private var swatches = [NSButton]()
  private var undoButton: NSButton!, redoButton: NSButton!, apply: NSButton!, up: NSButton!,
    down: NSButton!, codeButton: NSButton!
  private var tone = 0
  private let guide = NSView()

  @discardableResult private func control(
    _ title: String, _ symbol: String, _ action: Selector, _ host: NSView, _ x: CGFloat,
    _ y: CGFloat, _ w: CGFloat, _ h: CGFloat = 32
  ) -> NSButton {
    let b = DesignControl(title: title, target: self, action: action)
    let adding = action == #selector(add(_:))
    if adding || action == #selector(selectItem(_:)) {
      b.track = { [weak self, weak b] event, finished in
        guard let self, let b else { return }
        self.drag(event, finished: finished, index: b.tag, adding: adding)
      }
    }
    b.identifier = .init(title)
    b.font = .systemFont(ofSize: 13, weight: .medium)
    b.isBordered = false
    b.contentTintColor = ink(0xe1e3eb)
    if !symbol.isEmpty {
      b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      b.imagePosition = title.isEmpty ? .imageOnly : .imageLeft
    }
    place(b, in: host, x, y, w, h)
    fill(b, ink(0x2d2e36))
    b.layer?.cornerRadius = 7
    return b
  }
  func compose(current: String) -> String? {
    if let saved = Self.restore(current) { state = saved }
    let host = panel.contentView!
    panel.title = "Blood Native Studio"
    panel.isReleasedWhenClosed = false
    panel.appearance = NSAppearance(named: .darkAqua)
    fill(host, ink(0x111216))
    for (x, w) in [(0, 253), (842, 258)] {
      let rail = NSView()
      place(rail, in: host, CGFloat(x), 0, CGFloat(w), 612)
      fill(rail, studioPanel)
    }
    let bar = NSView()
    place(bar, in: host, 0, 613, 1100, 59)
    fill(bar, ink(0x202127))
    place(label("Screen designer", 17, .white), in: bar, 20, 18, 170, 23)
    undoButton = control("Undo", "arrow.uturn.backward", #selector(undoDesign), bar, 270, 13, 82)
    redoButton = control("Redo", "arrow.uturn.forward", #selector(redoDesign), bar, 359, 13, 82)
    codeButton = control(
      "Blood code", "chevron.left.forwardslash.chevron.right", #selector(toggleCode), bar, 690, 13,
      128)
    control("Cancel", "", #selector(cancelDesign), bar, 863, 13, 78).keyEquivalent = "\u{1b}"
    apply = control("Use screen…", "", #selector(useDesign), bar, 953, 13, 127)
    fill(apply, ink(0xc4153d))
    apply.contentTintColor = .white
    place(label("Components", 15, .white), in: host, 18, 565, 200, 24)
    for (i, kind) in Kind.allCases.enumerated() {
      let b = control(
        kind.rawValue, kind.symbol, #selector(add(_:)), host, 16 + CGFloat(i % 2) * 114,
        519 - CGFloat(i / 2) * 41, 106, 34)
      b.tag = i
    }
    control("Sample", "wand.and.stars", #selector(sampleScreen), bar, 466, 13, 108)
    fill(guide, ink(0xFF5369))
    place(label("Drag to the screen or layers", 11), in: host, 18, 374, 215, 17)
    place(label("Layers", 15, .white), in: host, 18, 348, 130, 24)
    control("Clear", "", #selector(clear), host, 174, 347, 62, 26)
    place(outline, in: host, 10, 12, 233, 322)
    let phone = NSView()
    place(phone, in: host, 364, 16, 368, 581)
    fill(phone, base)
    phone.layer?.cornerRadius = 36
    phone.layer?.borderColor = ink(0x555866).cgColor
    phone.layer?.borderWidth = 3
    let pill = NSView()
    place(pill, in: phone, 141, 552, 86, 17)
    fill(pill, .black)
    pill.layer?.cornerRadius = 9
    let home = NSView()
    place(home, in: phone, 125, 13, 118, 4)
    fill(home, dim)
    home.layer?.cornerRadius = 2
    place(preview, in: phone, 11, 36, 346, 510)
    for (scroll, doc) in [(preview, components), (outline, layers)] {
      scroll.contentView = TopClip()
      scroll.hasVerticalScroller = true
      scroll.autohidesScrollers = true
      scroll.scrollerStyle = .overlay
      scroll.backgroundColor = scroll === preview ? base : studioPanel
      scroll.documentView = doc
    }
    place(empty, in: host, 861, 562, 225, 25)
    place(inspector, in: host, 843, 0, 256, 611)
    fill(inspector, studioPanel)
    place(name, in: inspector, 19, 561, 223, 26)
    place(label("Label"), in: inspector, 19, 518, 215, 19)
    place(caption, in: inspector, 18, 482, 220, 30)
    caption.font = .systemFont(ofSize: 15)
    caption.delegate = self
    place(label("Text size"), in: inspector, 19, 433, 114, 22)
    place(size, in: inspector, 128, 427, 114, 32)
    size.addItems(withTitles: ["12", "14", "16", "18", "20", "24", "28", "32", "36", "40"])
    size.target = self
    size.action = #selector(style(_:))
    place(label("Color"), in: inspector, 19, 385, 100, 22)
    for (i, color) in tones.enumerated() {
      let b = control("", "", #selector(style(_:)), inspector, 19 + CGFloat(i) * 46, 343, 34, 32)
      b.tag = i
      b.toolTip = ["Coral", "Mint", "Blue", "White", "Gray"][i]
      b.setAccessibilityLabel(b.toolTip!)
      fill(b, ink(color))
      swatches.append(b)
    }
    up = control("Up", "arrow.up", #selector(arrange(_:)), inspector, 18, 274, 105)
    down = control("Down", "arrow.down", #selector(arrange(_:)), inspector, 133, 274, 105)
    up.tag = 0
    down.tag = 1
    control("Duplicate", "plus.square.on.square", #selector(duplicate), inspector, 18, 230, 220)
    control("Delete", "trash", #selector(arrange(_:)), inspector, 18, 186, 220).tag = 2
    hint.maximumNumberOfLines = 4
    hint.lineBreakMode = .byWordWrapping
    place(hint, in: inspector, 19, 68, 216, 94)
    place(code, in: host, 843, 0, 257, 612)
    code.hasVerticalScroller = true
    code.hasHorizontalScroller = true
    sourceView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
    sourceView.isEditable = false
    sourceView.backgroundColor = studioPanel
    sourceView.textColor = ink(0xbee6dc)
    sourceView.textContainerInset = NSSize(width: 10, height: 10)
    sourceView.frame.size = NSSize(width: 257, height: 612)
    sourceView.isHorizontallyResizable = false
    sourceView.textContainer?.widthTracksTextView = true
    sourceView.textContainer?.containerSize = NSSize(width: 237, height: 100000)
    code.documentView = sourceView
    code.isHidden = true
    render()
    panel.center()
    defer { panel.orderOut(nil) }
    guard NSApp.runModal(for: panel) == .OK else { return nil }
    return Self.export(items)
  }
  private func render(_ update: Bool = true) {
    let valid = items.indices.contains(selected)
    apply.isEnabled = valid
    undoButton.isEnabled = !undoStack.isEmpty
    redoButton.isEnabled = !redoStack.isEmpty
    empty.isHidden = valid || !code.isHidden
    inspector.isHidden = !valid || !code.isHidden
    if !code.isHidden {
      sourceView.string = valid ? Self.source(items) : ""
      sourceView.scrollToBeginningOfDocument(nil)
    }
    if valid && update {
      let e = items[selected]
      name.stringValue = e.kind.rawValue
      hint.stringValue = e.kind.help
      caption.stringValue = e.caption
      tone = e.tint
      size.selectItem(withTitle: String(e.size))
      up.isEnabled = selected > 0
      down.isEnabled = selected + 1 < items.count
      for (i, b) in swatches.enumerated() {
        b.image =
          i == tone
          ? NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Selected") : nil
        b.imagePosition = .imageOnly
        b.contentTintColor = .black
      }
    }
    components.subviews.forEach { $0.removeFromSuperview() }
    layers.subviews.forEach { $0.removeFromSuperview() }
    let width = preview.contentSize.width
    let heights = items.map {
      CGFloat($0.size + ($0.kind.filled ? 34 : $0.kind == .toggle ? 15 : 6))
    }
    let hasButton = items.contains { $0.kind == .button }
    let tasks = items.filter { $0.kind == .task }.count
    var y = max(
      preview.contentSize.height,
      heights.reduce(0, +) + 40
        + CGFloat(18 * items.count + 28 * items.filter { $0.kind == .section }.count)
        + (hasButton ? 28 : 0))
    components.frame.size = NSSize(width: width, height: y)
    layers.frame.size = NSSize(
      width: outline.contentSize.width,
      height: max(outline.contentSize.height, CGFloat(items.count) * 36))
    if items.isEmpty {
      place(label("Add a component to begin", 15), in: components, 73, 240, 235, 24)
      place(label("No layers yet", 13), in: layers, 10, 287, 200, 20)
    }
    var highlight = NSRect.zero
    y -= 18
    var card: NSView?
    let cardColor = ink(0x1B1C22)
    for (i, e) in items.enumerated() {
      if e.kind == .section {
        if card != nil { y -= 14 }
        let group = NSView()
        let end = items[(i + 1)...].firstIndex(where: { $0.kind == .section }) ?? items.count
        let length = heights[i..<end].reduce(0, +) + CGFloat(end - i - 1) * 18 + 28
        place(group, in: components, 18, y - length, width - 36, length)
        fill(group, cardColor)
        group.layer?.cornerRadius = 16
        card = group
        y -= 14
      }
      let indent: CGFloat = card != nil && e.kind != .section ? 16 : 0
      let inset: CGFloat = card == nil ? 18 : 32
      let layer = control(
        "  " + e.caption, e.kind.symbol, #selector(selectItem(_:)), layers, 2 + indent,
        layers.bounds.height - 36 * CGFloat(i + 1), layers.bounds.width - 5 - indent, 32)
      layer.alignment = .left
      layer.tag = i
      layer.lineBreakMode = .byTruncatingTail
      fill(layer, i == selected ? ink(0x523040) : studioPanel)
      if i == selected && update { layers.scrollToVisible(layer.frame) }
      let color = ink(tones[e.tint])
      let text =
        e.kind == .task
        ? "○  " + e.caption : e.kind == .progress ? e.caption + " 0 / " + String(tasks) : e.caption
      y -= heights[i]
      let entry = control(
        text, "", #selector(selectItem(_:)), components, inset, y, width - 2 * inset, heights[i])
      entry.tag = i
      entry.font = .systemFont(
        ofSize: CGFloat(e.size),
        weight: e.kind == .title || e.kind == .section
          ? .bold : e.kind.filled ? .semibold : .regular)
      entry.alignment = e.kind.filled ? .center : .left
      entry.contentTintColor = e.kind == .task ? .white : e.kind.filled ? .black : color
      entry.toolTip = text
      entry.lineBreakMode = .byTruncatingTail
      fill(
        entry,
        e.kind == .task ? ink(0x242631) : e.kind.filled ? color : card == nil ? base : cardColor)
      entry.layer?.cornerRadius = e.kind.filled ? 14 : 4
      if e.kind == .toggle {
        let toggle = NSSwitch()
        toggle.state = .on
        toggle.target = self
        toggle.tag = i
        toggle.action = #selector(selectItem(_:))
        entry.frame.size.width -= 56
        place(toggle, in: components, width - inset - 50, y + heights[i] / 2 - 13, 44, 26)
      }
      if i == selected {
        entry.layer?.borderWidth = 1.5
        entry.layer?.borderColor = ink(0xf9547a).cgColor
        highlight = entry.frame.insetBy(dx: 0, dy: -10)
      }
      y -= 18
    }
    if card != nil { y -= 14 }
    if hasButton { place(label("Taps  0", 14, .white), in: components, 18, y - 22, 160, 22) }
    if valid && update { components.scrollToVisible(highlight) }
  }

  private func drag(_ event: NSEvent, finished: Bool, index: Int, adding: Bool) {
    guide.removeFromSuperview()
    if !finished {
      for view in [layers, components] {
        let point = view.convert(event.locationInWindow, from: nil)
        if view.visibleRect.insetBy(dx: 0, dy: -30).contains(point) {
          view.autoscroll(with: event)
          break
        }
      }
    }
    guard
      let doc = [layers, components].first(where: {
        $0.visibleRect.contains($0.convert(event.locationInWindow, from: nil))
      })
    else { return }
    let point = doc.convert(event.locationInWindow, from: nil)
    let entries = doc.subviews.compactMap { $0 as? DesignControl }
    let slot = entries.firstIndex { point.y > $0.frame.midY } ?? entries.count
    if !finished {
      let y =
        slot < entries.count
        ? entries[slot].frame.maxY + 1 : (entries.last?.frame.minY ?? doc.bounds.maxY) - 4
      place(
        guide, in: doc, 5, min(doc.visibleRect.maxY - 3, max(doc.visibleRect.minY, y)),
        doc.bounds.width - 10, 3)
      return
    }
    let destination = !adding && slot > index ? slot - 1 : slot
    if !adding && destination == index {
      send("select", index)
      return
    }
    var next = state
    if adding {
      guard let expanded = edit("add", index, from: next) else {
        NSSound.beep()
        return
      }
      next = expanded
    } else {
      next = Composition(items: items, selected: index)
    }
    guard let moved = edit("move", destination, from: next) else {
      NSSound.beep()
      return
    }
    replace(moved)
  }

  private func replace(_ next: Composition, typingNow: Bool = false) {
    if !typingNow || !typing {
      undoStack.append(state)
      if undoStack.count > 80 { undoStack.removeFirst() }
    }
    typing = typingNow
    redoStack.removeAll()
    state = next
    render(!typingNow)
  }

  private func edit(_ action: String, _ index: Int, from value: Composition) -> Composition? {
    let edit = Edit(
      state: value, action: action, index: index, text: caption.stringValue,
      size: Int(size.titleOfSelectedItem ?? "") ?? 16, tint: tone)
    return try? Blood.compose.decode(edit)
  }
  private func send(_ action: String, _ index: Int = 0) {
    guard let next = edit(action, index, from: state) else {
      NSSound.beep()
      return
    }
    if action == "select" {
      typing = false
      state = next
      render()
    } else {
      replace(next, typingNow: action == "caption")
    }
  }
  @objc private func undoDesign() {
    guard let back = undoStack.popLast() else { return }
    redoStack.append(state)
    state = back
    typing = false
    render()
  }
  @objc private func redoDesign() {
    guard let next = redoStack.popLast() else { return }
    undoStack.append(state)
    state = next
    typing = false
    render()
  }
  @objc private func toggleCode() {
    code.isHidden.toggle()
    codeButton.title = code.isHidden ? "Blood code" : "Properties"
    render()
  }
  @objc private func sampleScreen() { replace(Self.initial) }
  @objc private func clear() { send("blank") }
  @objc private func duplicate() { send("duplicate") }
  @objc private func selectItem(_ sender: NSControl) { send("select", sender.tag) }
  @objc private func add(_ sender: NSButton) { send("add", sender.tag) }
  @objc private func arrange(_ sender: NSButton) {
    switch sender.tag {
    case 0 where selected > 0: send("move", selected - 1)
    case 1 where selected + 1 < items.count: send("move", selected + 1)
    case 2: if items.count == 1 { clear() } else { send("arrange", 2) }
    default: break
    }
  }
  func controlTextDidChange(_ obj: Notification) { send("caption") }
  func controlTextDidEndEditing(_ obj: Notification) { typing = false }
  @objc private func style(_ sender: NSControl) {
    if sender !== size { tone = sender.tag }
    send("style")
  }
  @objc private func cancelDesign() { NSApp.stopModal(withCode: .cancel) }
  @objc private func useDesign() { NSApp.stopModal(withCode: .OK) }
}

extension Studio {
  @objc func showDesigner() {
    guard let file,
      file.resolvingSymlinksInPath().path
        == root?.resolvingSymlinksInPath().appendingPathComponent("src/main.blood").path,
      editor.isEditable,
      running == nil
    else {
      let alert = NSAlert()
      alert.messageText =
        "Open src/main.blood in a Plasma starter and finish any running task first."
      alert.runModal()
      return
    }
    let before = editor.string
    guard let code = Designer().compose(current: before), !code.isEmpty else { return }
    let confirm = NSAlert()
    confirm.messageText = "Replace the entire editor buffer for src/main.blood?"
    confirm.informativeText =
      "This creates a new starter screen with sample handlers and tests. Existing code and unsaved edits will be replaced. Undo is available until you switch files. Review before saving or running."
    confirm.addButton(withTitle: "Cancel")
    confirm.addButton(withTitle: "Replace in editor")
    guard confirm.runModal() == .alertSecondButtonReturn, self.file == file, editor.string == before
    else { return }
    window.makeFirstResponder(editor)
    editor.insertText(
      code, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
    editor.setSelectedRange(NSRange(location: 0, length: 0))
    editor.scrollToBeginningOfDocument(nil)
  }
}
