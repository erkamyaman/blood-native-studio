import AppKit

@main
struct AssistantTests {
  static func main() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    DesignerTests.run()
    func design(_ current: String, _ actions: [String]) -> String {
      RunLoop.main.perform(inModes: [.modalPanel]) {
        let window = NSApp.modalWindow!
        func buttons(_ v: NSView) -> [NSButton] {
          if v.isHidden { return [] }
          if let b = v as? NSButton { return [b] }
          return v.subviews.flatMap { buttons($0) }
        }
        for title in actions + ["Use screen…"] {
          let button = buttons(window.contentView!).first { $0.title == title }!
          precondition(button.isEnabled)
          button.performClick(nil)
        }
      }
      return Designer().compose(current: current)!
    }
    let built = design("", ["Task", "Duplicate", "Progress", "Up", "Up", "Reset", "Undo", "Redo"])
    precondition(built.contains("done1: bool") && built.contains("done2: bool"))
    precondition(built.contains("Progress 2 / 2") && built.contains(".Reset =>"))
    precondition(design(built, []) == built)
    let changed = design(built + "\n// manual edit", ["Title"])
    precondition(!changed.contains("done1: bool"))
    let studio = Studio()
    studio.installMenus()
    RunLoop.main.perform(inModes: [.modalPanel]) {
      let host = NSApp.modalWindow!.contentView!
      let search = host.subviews.compactMap { $0 as? NSSearchField }.first!
      search.stringValue = "Toggle Console"
      let navigator = search.delegate as! Navigator
      navigator.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
      navigator.accept()
    }
    studio.commandPalette()
    precondition(studio.collapsed)
    studio.toggleConsole(studio)
    let fm = FileManager.default
    let bin = Bundle.main.resourceURL!
    let paths = bin.appendingPathComponent("paths")
    try "/runtime\n/compiler\n\(bin.path)/node\n".write(
      to: paths, atomically: true, encoding: .utf8)
    let selected = UUID().uuidString
    let planned = try Tasks().prepare("run", "ios", bin, "", preparedSimulator: selected)
    precondition(planned.0.arguments?.contains(selected) == true)
    for name in ["codex", "claude"] {
      let exe = bin.appendingPathComponent(name)
      let script =
        name == "codex"
        ? """
        #!/bin/bash
        set -eu
        [[ "$*" == *"--sandbox read-only"* ]]
        cat > answer.txt
        """
        : """
        #!/bin/bash
        set -eu
        [[ "$*" == *"--no-session-persistence"* ]]
        cat
        """
      try script.write(to: exe, atomically: true, encoding: .utf8)
      try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: exe.path)
      precondition(tryPath() == bin.path + "/node")
      let prompt = "Check tap → back. Keep $HOME and quotes ' intact."
      studio.resolving = UUID()
      studio.runAssistant(prompt, codex: name == "codex")
      precondition(studio.running == nil)
      studio.resolving = nil
      studio.runAssistant(prompt, codex: name == "codex")
      let until = Date().addingTimeInterval(8)
      while studio.running != nil && Date() < until {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      }
      precondition(studio.running == nil && studio.log.string == prompt)
      precondition(studio.status.stringValue == "Suggestion ready")
    }
    print("Both offline assistant adapters passed")
  }
  static func tryPath() -> String? { try? Tasks().paths[2] }
}
