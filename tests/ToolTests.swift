import Foundation

@main
struct ToolTests {
  static func testProjectFiles() throws {
    let fm = FileManager.default
    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let root = temp.appendingPathComponent("My Project")
    try fm.createDirectory(
      at: root.appendingPathComponent("src/views"), withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: temp) }
    for path in [
      "src/views/card.blood", "src/package.blood", "src/.hidden.blood", "plasma.json",
      "plasma.name", "verify.json", "notes.txt",
    ] {
      try Data().write(to: root.appendingPathComponent(path))
    }
    let outside = temp.appendingPathComponent("external.blood")
    try Data().write(to: outside)
    try fm.createSymbolicLink(
      at: root.appendingPathComponent("src/escape.blood"), withDestinationURL: outside)
    try fm.createSymbolicLink(
      at: root.appendingPathComponent("src/alias.blood"),
      withDestinationURL: root.appendingPathComponent("src/views/card.blood"))
    guard let paths = projectFiles(in: root) else { preconditionFailure("Could not read fixture") }
    precondition(
      paths == [
        "plasma.json", "plasma.name", "src/package.blood", "src/views/card.blood", "verify.json",
      ])
    let names: [String] = try Blood.project.decode(paths)
    precondition(
      names == [
        "src/package.blood", "src/views/card.blood", "plasma.json", "plasma.name", "verify.json",
      ])
    print("Project discovery, symlink handling and Blood file ordering passed")
  }

  static func main() throws {
    try testProjectFiles()
    let path = "/path with spaces/\"escaped\"/node"
    let args = ["server.mjs", "/project dir", "/runtime", "/blood"]
    let desktop = try AgentConfig.desktop.render(command: path, args: args)
    let settings = try JSONSerialization.jsonObject(with: Data(desktop.utf8)) as! NSDictionary
    precondition(
      settings.value(forKeyPath: "mcpServers.blood-native-studio.command") as? String == path)
    let open = try AgentConfig.opencode.render(command: path, args: args)
    let v2 = try JSONSerialization.jsonObject(with: Data(open.utf8)) as! NSDictionary
    precondition(
      v2.value(forKeyPath: "mcp.servers.blood-native-studio.command") as? [String] == [path] + args)
    let codex = try AgentConfig.codex.render(command: path, args: args)
    precondition(codex.contains(#"command = "/path with spaces/\"escaped\"/node""#))
    let output = """
      $ verify
      {
        "results": [
          {"platform":"Ios", "checked":5,"status":"failed","trace":{"steps":[["wait",250],["tap","open"]],"expect":["title","Inbox"]}},
          {"platform":"Android","checked":1,"status":"unreached","missingTaps":["back"]}
        ]
      }
      """
    let report = Verification.parse(output)!.summary
    precondition(report.contains("wait 250 → tap open"))
    precondition(report.contains("Android   ·   condition never reached"))
    precondition(Verification.parse("Failed to compile") == nil)
    let compact = "$ verify {project}\n" + #"{"results":[{"platform":"Ios","status":"limited","checked":0}],"output":null}"#
    precondition(Verification.parse(compact)?.summary.contains("search limit reached") == true)
    let points = SourceProblem.scan(
      "at src/main.blood:2:3\n --> src/main.blood:2:3\nsrc/../hidden.blood:2")
    precondition(points == [SourceProblem(path: "src/main.blood", line: 2, column: 3)])
    print("MCP settings, Verify results and source locations passed")
  }
}
