import AppKit

private let tones = [0xFF5369, 0x73D9B7, 0x91B8FF, 0xF5F5F8, 0xABB1C1]

private enum Kind: String, CaseIterable {
  case title = "Title"
  case text = "Text"
  case toggle = "Switch"
  case button = "Button"
}

private struct Element {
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
  var literal: String {
    caption.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
      .map(String.init).joined()
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
      .replacingOccurrences(of: "$", with: "$$")
  }
}

final class Designer: NSObject, NSTextFieldDelegate {
  private static let starter = [
    Element(.title, "Focus mode"), Element(.text, "Choose what gets through."),
    Element(.toggle, "Allow calls"), Element(.toggle, "Allow reminders"),
    Element(.button, "Try a tap"),
  ]

  static func starterSource() -> String { source(starter) }

  static func sample() -> String {
    source(starter + [Element(.text, #"A "quote", a \ and ${name} 🩸"#)])
  }

  private static func source(_ items: [Element]) -> String {
    var fields = ["taps: i64 = 0"]
    var messages = ["Tap"]
    var updates = [".Tap => { s.taps += 1 }"]
    var views = [String]()
    var checks = [String]()
    for (i, e) in items.enumerated() {
      let color = String(format: "native.rgb(0x%06X)", tones[e.tint])
      let font = "font_size: \(e.size).0"
      let key = "item\(i)"
      checks.append("assert t.has(\"screen/\(key)\")")
      switch e.kind {
      case .title, .text:
        let weight = e.kind == .title ? "Bold" : "Regular"
        views.append(
          "v.text(\"\(key)\", \"\(e.literal)\", native.Style { \(font), weight: .\(weight), color: \(color) })"
        )
      case .toggle:
        fields.append("enabled\(i): bool = true")
        messages.append("Toggle\(i)(bool)")
        updates.append(".Toggle\(i)(value) => { s.enabled\(i) = value }")
        views.append(
          """
          v.row("\(key)", native.Style { align: .Center, gap: 12.0 }) { v =>
                      v.text("label", "\(e.literal)", native.Style { flex: 1.0, \(font), color: \(color) })
                      v.switch("switch", s.enabled\(i), \(color)) { value => .Toggle\(i)(value) }
                  }
          """)
      case .button:
        views.append(
          "v.button(\"\(key)\", \"\(e.literal)\", .Tap, native.Style { \(font), weight: .Semibold, radius: 14.0, padding_y: 14.0, background: \(color), color: native.BLACK, press_scale: 0.97 })"
        )
      }
    }
    if let i = items.firstIndex(where: { $0.kind == .button }) {
      views.append(
        #"v.text("total", "Taps  ${s.taps}", native.Style { font_size: 14.0, color: native.WHITE })"#
      )
      checks += ["t.tap(\"screen/item\(i)\")", "assert t.text(\"screen/total\") == \"Taps  1\""]
    }
    return """
      namespace app

      @derive(Eq, std.Json)
      pub struct State { \(fields.joined(separator: ", ")) }

      @derive(Eq)
      pub enum Msg { \(messages.joined(separator: ", ")) }

      pub fn on(mut s: State, move msg: Msg, mut cmds: native.Cmds<Msg>) {
          match msg {
              \(updates.joined(separator: "\n        "))
          }
      }

      pub fn draw(s: State, mut v: native.View<Msg>) {
          v.scroll("screen", native.Style { flex: 1.0, padding_top: v.env.top + 24.0, padding_bottom: v.env.bottom + 24.0, padding_x: 24.0, gap: 18.0, background: native.rgb(0x101114) }) { v =>
              \(views.joined(separator: "\n        "))
          }
      }

      test "screen controls" {
          let t = native.Test.open<State, Msg>(State {}, draw, on)
          \(checks.joined(separator: "\n    "))
      }

      """
  }

  private var items = starter
  private var selected = 0
  private let panel = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 714, height: 516),
    styleMask: [.titled], backing: .buffered, defer: false)
  private let caption = NSTextField(), size = NSPopUpButton(), tint = NSPopUpButton()
  private let position = label("", 12, .white), preview = NSScrollView()
  private let components = NSView()
  private var up: NSButton!, down: NSButton!, remove: NSButton!

  private func control(_ title: String, _ action: Selector) -> NSButton {
    NSButton(title: title, target: self, action: action)
  }
  func compose() -> String? {
    let host = panel.contentView!
    panel.title = "Design a new screen"
    panel.isReleasedWhenClosed = false
    fill(host, studioPanel)
    place(label("ADD A CONTROL", 11), in: host, 22, 472, 250, 18)
    for (i, kind) in Kind.allCases.enumerated() {
      let b = control(kind.rawValue, #selector(add(_:)))
      b.tag = i
      place(b, in: host, CGFloat(16 + 150 * (i % 2)), CGFloat(430 - 35 * (i / 2)), 148, 32)
    }
    place(position, in: host, 22, 347, 280, 24)
    up = control("Move up", #selector(arrange(_:)))
    down = control("Move down", #selector(arrange(_:)))
    remove = control("Remove", #selector(arrange(_:)))
    for (i, b) in [up!, down!, remove!].enumerated() {
      b.tag = i
      place(b, in: host, CGFloat(16 + 101 * i), 306, 96, 32)
    }
    place(label("Label"), in: host, 22, 263, 100, 20)
    place(caption, in: host, 22, 228, 286, 27)
    caption.delegate = self
    for (i, choice) in [size, tint].enumerated() {
      let x = CGFloat(22 + i * 150)
      place(label(i == 0 ? "Text size" : "Color"), in: host, x, 182, 128, 20)
      place(choice, in: host, x - 4, 147, 141, 30)
      choice.target = self
      choice.action = #selector(style)
    }
    size.addItems(withTitles: ["12", "14", "16", "18", "20", "24", "28", "32", "36", "40"])
    tint.addItems(withTitles: ["Coral", "Mint", "Blue", "White", "Gray"])
    place(label("Select a control in the preview to edit it."), in: host, 22, 94, 300, 25)
    let cancel = control("Cancel", #selector(cancelDesign))
    cancel.keyEquivalent = "\u{1b}"
    let apply = control("Use screen…", #selector(useDesign))
    apply.bezelColor = ink(0xcf1438)
    place(cancel, in: host, 15, 22, 112, 35)
    place(apply, in: host, 171, 22, 144, 35)
    place(label("LAYOUT PREVIEW", 11), in: host, 360, 472, 250, 18)
    place(preview, in: host, 349, 24, 342, 435)
    preview.contentView = TopClip()
    preview.hasVerticalScroller = true
    preview.autohidesScrollers = true
    preview.backgroundColor = base
    preview.documentView = components
    render()
    panel.center()
    defer { panel.orderOut(nil) }
    return NSApp.runModal(for: panel) == .OK ? Self.source(items) : nil
  }

  private func render(_ updateFields: Bool = true) {
    let item = items[selected]
    if updateFields {
      caption.stringValue = item.caption
      size.selectItem(withTitle: String(item.size))
      tint.selectItem(at: item.tint)
      position.stringValue = "\(item.kind.rawValue)    \(selected + 1) of \(items.count)"
      up.isEnabled = selected > 0
      down.isEnabled = selected + 1 < items.count
      remove.isEnabled = items.count > 1
    }
    components.subviews.forEach { $0.removeFromSuperview() }
    let width = preview.contentSize.width
    let heights = items.map { CGFloat($0.size + ($0.kind == .button ? 32 : 20)) }
    let hasButton = items.contains { $0.kind == .button }
    var y = max(
      preview.contentSize.height,
      heights.reduce(0, +) + 48 + CGFloat(18 * items.count) + (hasButton ? 28 : 0))
    components.frame.size = NSSize(width: width, height: y)
    var highlight = NSRect.zero
    y -= 24
    for (i, e) in items.enumerated() {
      let shade = ink(tones[e.tint])
      let entry = control(e.caption, #selector(selectItem(_:)))
      entry.isBordered = false
      entry.tag = i
      entry.alignment = e.kind == .button ? .center : .left
      entry.font = .systemFont(
        ofSize: CGFloat(e.size),
        weight: e.kind == .title ? .bold : e.kind == .button ? .semibold : .regular)
      entry.contentTintColor = e.kind == .button ? .black : shade
      entry.toolTip = e.caption
      entry.lineBreakMode = .byTruncatingTail
      y -= heights[i]
      place(entry, in: components, 24, y, width - 48, heights[i])
      fill(entry, e.kind == .button ? shade : base)
      entry.layer?.cornerRadius = e.kind == .button ? 14 : 6
      if e.kind == .toggle {
        let toggle = NSSwitch()
        toggle.state = .on
        toggle.target = self
        toggle.tag = i
        toggle.action = #selector(selectItem(_:))
        entry.frame.size.width -= 56
        place(toggle, in: components, width - 68, y + heights[i] / 2 - 13, 44, 26)
      }
      if selected == i {
        entry.layer?.borderWidth = 1
        entry.layer?.borderColor = NSColor.controlAccentColor.cgColor
        highlight = entry.frame.insetBy(dx: 0, dy: -12)
      }
      y -= 18
    }
    if hasButton { place(label("Taps  0", 14, .white), in: components, 24, y - 22, 160, 22) }
    components.scrollToVisible(highlight)
  }
  @objc private func selectItem(_ sender: NSControl) {
    selected = sender.tag
    render()
  }
  @objc private func add(_ sender: NSButton) {
    items.append(Element(Kind.allCases[sender.tag]))
    selected = items.count - 1
    render()
  }
  @objc private func arrange(_ sender: NSButton) {
    if sender === remove {
      items.remove(at: selected)
      selected = min(items.count - 1, selected)
    } else {
      let next = selected + (sender === up ? -1 : 1)
      items.swapAt(selected, next)
      selected = next
    }
    render()
  }
  func controlTextDidChange(_ obj: Notification) {
    items[selected].caption = caption.stringValue
    render(false)
  }
  @objc private func style() {
    items[selected].size = Int(size.titleOfSelectedItem ?? "") ?? 16
    items[selected].tint = tint.indexOfSelectedItem
    render(false)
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
    guard let code = Designer().compose() else { return }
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
