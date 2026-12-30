import AppKit

struct NavigationHit: Decodable {
  let index, line: Int
  let title: String
}

private final class NavigationTable: NSTableView {
  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 36, 76: (delegate as? Navigator)?.accept()
    case 53: NSApp.stopModal()
    default: super.keyDown(with: event)
    }
  }
}

final class Navigator: NSObject, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
  private let mode: String
  private let names: [String]
  private let values: [String]
  private let window = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 650, height: 390), styleMask: [.titled],
    backing: .buffered, defer: false)
  private let field = NSSearchField()
  private let list = NavigationTable()
  private let info = label("")
  private var results: [NavigationHit] = []
  private var chosen: NavigationHit?
  private var pending: Timer?

  init(_ mode: String, names: [String], values: [String]) {
    self.mode = mode
    self.names = names
    self.values = values
  }

  func choose(_ title: String) -> NavigationHit? {
    window.title = title
    window.isReleasedWhenClosed = false
    let host = window.contentView!
    fill(host, studioPanel)
    field.placeholderString = mode == "search" ? "Search project text" : "Type to filter"
    field.delegate = self
    field.font = .systemFont(ofSize: 16)
    place(field, in: host, 14, 340, 622, 34)
    let scroll = NSScrollView()
    place(scroll, in: host, 14, 38, 622, 290)
    list.headerView = nil
    list.backgroundColor = base
    list.rowHeight = 30
    list.addTableColumn(NSTableColumn(identifier: .init("result")))
    list.tableColumns[0].width = 605
    list.dataSource = self
    list.delegate = self
    list.target = self
    list.doubleAction = #selector(accept)
    scroll.hasVerticalScroller = true
    scroll.documentView = list
    place(info, in: host, 18, 8, 614, 22)
    update()
    window.center()
    window.initialFirstResponder = field
    defer {
      pending?.invalidate()
      window.orderOut(nil)
    }
    NSApp.runModal(for: window)
    return chosen
  }

  func controlTextDidChange(_ obj: Notification) {
    pending?.invalidate()
    results = []
    list.reloadData()
    info.stringValue = "Searching…"
    let item = Timer(timeInterval: 0.12, repeats: false) { [weak self] _ in self?.update() }
    pending = item
    RunLoop.main.add(item, forMode: .modalPanel)
  }

  func update() {
    pending?.invalidate()
    pending = nil
    results = (try? Blood.navigate.decode([mode, field.stringValue] + values)) ?? []
    list.reloadData()
    if !results.isEmpty {
      list.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
      list.scrollRowToVisible(0)
    }
    let summary = results.count == 200 ? "First 200 matches" : "\(results.count) matches"
    info.stringValue = summary + "     ↑ ↓  Select      Return  Open      Esc  Close"
  }

  func numberOfRows(in tableView: NSTableView) -> Int { results.count }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView?
  {
    let hit = results[row]
    let prefix = hit.line == 0 ? "" : "\(names[hit.index]):\(hit.line)     "
    let line = label(prefix + hit.title, 13, .white)
    line.lineBreakMode = .byTruncatingTail
    line.toolTip = String(line.stringValue.prefix(400))
    return line
  }

  @objc func accept() {
    if pending != nil { update() }
    guard results.indices.contains(list.selectedRow) else {
      NSSound.beep()
      return
    }
    chosen = results[list.selectedRow]
    NSApp.stopModal()
  }
  func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
    switch command {
    case #selector(NSResponder.cancelOperation(_:)): NSApp.stopModal()
    case #selector(NSResponder.insertNewline(_:)): accept()
    case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveDown(_:)):
      if pending != nil { update() }
      if !results.isEmpty {
        let delta = command == #selector(NSResponder.moveUp(_:)) ? -1 : 1
        let index = min(results.count - 1, max(0, list.selectedRow + delta))
        list.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        list.scrollRowToVisible(index)
      }
    default: return false
    }
    return true
  }
}

extension Studio {
  @objc func deviceTools() { showDeviceTools() }
  @objc func quickOpen() { navigate("files", "Quick Open") }
  @objc func findProject() { navigate("search", "Find in Project") }
  @objc func findSymbol() { navigate("symbols", "Go to Symbol in Project") }

  func navigate(_ mode: String, _ title: String) {
    guard let root else {
      choose(false)
      return
    }
    let candidates = urls.filter {
      $0.resolvingSymlinksInPath().path == $0.path && $0.path.hasPrefix(root.path + "/")
    }
    let names = candidates.map { String($0.path.dropFirst(root.path.count + 1)) }
    var values = names
    var incomplete = false
    if mode != "files" {
      var remaining = 2_000_000
      values = candidates.map { url in
        if url == file { return editor.string }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
          size <= remaining, let text = try? String(contentsOf: url, encoding: .utf8)
        else {
          incomplete = true
          return ""
        }
        remaining -= size
        return text
      }
    }
    let heading = incomplete ? title + " (some files skipped)" : title
    let navigator = Navigator(mode, names: names, values: values)
    guard let hit = navigator.choose(heading),
      candidates.indices.contains(hit.index)
    else { return }
    let dest = candidates[hit.index]
    guard urls.contains(dest), dest.resolvingSymlinksInPath().path == dest.path else { return }
    if dest != file {
      guard canLeave() else { return }
      show(dest)
    }
    guard dest == file else { return }
    if hit.line > 0 { revealLine(hit.line) } else { window.makeFirstResponder(editor) }
  }

  @objc func goToLine() {
    let alert = NSAlert()
    alert.messageText = "Go to line"
    let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 26))
    alert.accessoryView = input
    alert.window.initialFirstResponder = input
    alert.addButton(withTitle: "Go")
    alert.addButton(withTitle: "Cancel")
    if alert.runModal() == .alertFirstButtonReturn, let line = Int(input.stringValue) {
      revealLine(line)
    }
  }

  @objc func commandPalette() {
    let commands = chrome.menus.filter {
      ["File", "View", "Studio Tools"].contains($0[0]) && $0[2] != "commandPalette"
    }
    let names = commands.map { $0[0] + "  ›  " + $0[1] }
    let navigator = Navigator("commands", names: names, values: names)
    guard let hit = navigator.choose("Command Palette")
    else { return }
    let command = commands[hit.index]
    let selector = NSSelectorFromString(command[2])
    guard let menu = NSApp.mainMenu?.item(withTitle: command[0])?.submenu,
      let item = menu.items.first(where: { $0.action == selector })
    else { return }
    NSApp.sendAction(selector, to: self, from: item)
  }

  @objc func chooseDestination() {
    devicePicker.performClick(nil)
  }
  @objc func runCheck() { start("check") }
  @objc func runTests() { start("test") }
  @objc func runVerify() { start("verify") }
}
