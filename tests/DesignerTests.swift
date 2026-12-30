import AppKit

struct DesignerTests {
  @MainActor static func run() {
    func edit(_ source: String, _ work: @escaping @MainActor (NSWindow) -> Void) -> String {
      RunLoop.main.perform(inModes: [.modalPanel]) {
        MainActor.assumeIsolated {
          let window = NSApp.modalWindow!
          work(window)
          button(window, "Use screen…").performClick(nil)
        }
      }
      return Designer().compose(current: source)!
    }
    func button(_ window: NSWindow, _ title: String) -> NSButton {
      func all(_ v: NSView) -> [NSButton] {
        if v.isHidden { return [] }
        if let b = v as? NSButton { return [b] }
        return v.subviews.flatMap { all($0) }
      }
      return all(window.contentView!).first { $0.title == title }!
    }
    func drag(_ window: NSWindow, _ title: String, _ x: CGFloat, _ y: CGFloat) {
      let b = button(window, title)
      let start = b.convert(NSPoint(x: b.bounds.midX, y: b.bounds.midY), to: nil)
      func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
      }
      let point = NSPoint(x: x, y: y)
      window.postEvent(event(.leftMouseUp, point), atStart: true)
      window.postEvent(event(.leftMouseDragged, point), atStart: true)
      b.mouseDown(with: event(.leftMouseDown, start))
    }
    let built = edit("") { w in
      drag(w, "Section", 470, 450)
      drag(w, "Task", 470, 340)
      drag(w, "Title", 120, 330)
      drag(w, "  Task", 120, 330)
      button(w, "Undo").performClick(nil)
      button(w, "Redo").performClick(nil)
      drag(w, "  Task", 470, 230)
      drag(w, "Text", 1030, 420)
      button(w, "Progress").performClick(nil)
      button(w, "Reset").performClick(nil)
    }
    precondition(built.contains("v.col(\"item1\""))
    precondition(built.contains("screen/item1/item2"))
    precondition(built.contains("Progress 1 / 1"))
    precondition(!built.contains("\"kind\":\"Text\""))
    precondition(edit(built) { _ in } == built)
    print("Drag, reorder, undo, redo, cancelled drop and reopen passed")
  }
}
