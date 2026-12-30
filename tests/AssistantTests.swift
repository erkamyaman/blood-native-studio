import AppKit

@main
struct AssistantTests {
  static func main() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let studio = Studio()
    let fm = FileManager.default
    let bin = Bundle.main.resourceURL!
    let paths = bin.appendingPathComponent("paths")
    try "/runtime\n/compiler\n\(bin.path)/node\n".write(
      to: paths, atomically: true, encoding: .utf8)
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
