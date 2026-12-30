import AppKit

// Let AppKit distribute the remaining width between tool groups.
func toolbar(_ left: [NSView], _ right: [NSView]) -> NSStackView {
  let bar = NSStackView()
  bar.orientation = .horizontal
  bar.alignment = .centerY
  bar.spacing = 12
  bar.setViews(left, in: .leading)
  bar.setViews(right, in: .trailing)
  bar.detachesHiddenViews = true
  return bar
}

final class DeviceStage: NSView {
  override func draw(_ dirtyRect: NSRect) {
    ink(0x1b1d24).setFill()
    bounds.fill()
    ink(0x343740).setFill()
    for x in stride(from: 10, to: Int(bounds.width), by: 17) {
      for y in stride(from: 10, to: Int(bounds.height)-44, by: 17) {
        NSRect(x:x, y:y, width:1, height:1).fill()
      }
    }
    ink(0x16181e).setFill()
    NSRect(x:0,y:bounds.height-43,width:bounds.width,height:43).fill()
  }
}

final class DeviceShell: NSView {
  override func draw(_ dirtyRect: NSRect) {
    let radius = bounds.width * 0.12
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx:1,dy:1), xRadius:radius,yRadius:radius)
    ink(0x07080b).setFill()
    path.fill()
    ink(0x666a78).setStroke()
    path.lineWidth = 1.5
    path.stroke()
  }
}

struct StudioShell: Decodable {
  let title: String
  let targets, welcome, groups: [String]
  let sizes: [CGFloat]
  let colors: [Int]
  let menus, shortcut: [[String]]
}

let chrome: StudioShell = {
  guard let value: StudioShell = try? Blood.shell.decode([String]()) else {
    fatalError("Unable to load the Studio interface from Blood")
  }
  return value
}()

extension Studio {
  func transition(_ action: String, _ mode: String, _ condition: String = "") -> String {
    (try? Blood.transition.string([action, mode, condition])) ?? "off"
  }

  @objc func newApp(_ sender: Any) { choose(true) }
  @objc func toggleConsole(_ sender: Any) {
    collapsed.toggle()
    canvas.needsLayout = true
  }
  @objc func togglePreview(_ sender: Any) {
    if preview.isHidden { showPreview() } else { hidePreview() }
  }

  func installMenus() {
    let menu = NSMenu()
    var list = NSMenu()
    for spec in chrome.menus {
      let (name, item, action, key) = (spec[0], spec[1], spec[2], spec[3])
      if list.title != name {
        list = NSMenu(title: name)
        menu.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = list
      }
      let entry = list.addItem(withTitle: item, action: NSSelectorFromString(action), keyEquivalent: key)
      if name != "Studio" && name != "Edit" { entry.target = self }
      if action == "performFindPanelAction:" { entry.tag = Int(NSFindPanelAction.showFindPanel.rawValue) }
    }
    NSApp.mainMenu = menu
  }

  func shortcutsPanel() -> NSView {
    let view = NSView()
    place(label(chrome.groups[3], 10), in: view, 4, 123, 178, 16)
    for (i,item) in chrome.shortcut.enumerated() {
      let y = CGFloat(89 - i * 29)
      let control = button("  " + item[0], item[1], item[2])
      control.alignment = .left
      control.toolTip = item[0]
      place(control, in: view, 2, y, 141, 28)
      let key = label(item[3], 11)
      key.alignment = .right
      place(key, in: view, 142, y + 5, 39, 16)
    }
    return view
  }

  func welcomePanel() -> NSView {
    let view = NSView()
    let text = chrome.welcome
    let drop = NSImageView(image: NSImage(systemSymbolName: "drop.fill", accessibilityDescription: nil)!)
    drop.contentTintColor = red
    drop.symbolConfiguration = .init(pointSize: 40, weight: .bold)
    place(drop, in: view, 205, 165, 70, 65)
    for (i, size) in [13, 28, 13].enumerated() {
      let line = label(text[i], CGFloat(size), i == 1 ? .white : dim)
      line.alignment = .center
      place(line, in: view, 0, [142, 94, 65][i], 480, [18, 39, 23][i])
    }
    let create = button(text[3], "plus", "new")
    create.showsBorderOnlyWhileMouseInside = false
    create.isBordered = true
    create.contentTintColor = nil
    create.bezelColor = ink(0xcf1438)
    place(create, in: view, 100, 12, 140, 35)
    place(button(text[4], "folder", "open"), in: view, 246, 12, 136, 35)
    return view
  }
}
