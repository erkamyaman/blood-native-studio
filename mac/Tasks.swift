import Foundation

struct Plan: Decodable {
  let tool: String
  let args: [String]
}

struct Tasks {
  let resources = Bundle.main.resourceURL!
  let paths: [String]
  init() throws {
    paths = try String(contentsOf: resources.appendingPathComponent("paths"), encoding: .utf8)
      .components(separatedBy: "\n")
    guard paths.count >= 3 else { throw CocoaError(.fileReadCorruptFile) }
  }
  func prepare(_ action: String, _ target: String, _ root: URL, _ name: String) throws -> (
    Process, URL?, String
  ) {
    let core = Process()
    let output = Pipe()
    core.executableURL = resources.appendingPathComponent("studio-core")
    core.arguments = [action, target, action == "create" ? name : root.path]
    core.standardOutput = output
    try core.run()
    let bytes = output.fileHandleForReading.readDataToEndOfFile()
    core.waitUntilExit()
    guard core.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
    let plan = try JSONDecoder().decode(Plan.self, from: bytes)
    let task = Process()
    var env = ProcessInfo.processInfo.environment
    env["PATH"] =
      paths.dropFirst().map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }.joined(
        separator: ":") + ":/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
    env["NO_COLOR"] = "1"
    task.environment = env
    task.currentDirectoryURL = root
    task.arguments = plan.args
    let runtime = URL(fileURLWithPath: paths[0])
    var scratch: URL?
    switch plan.tool {
    case "plasma": task.executableURL = runtime.appendingPathComponent("standalone/plasma")
    case "node":
      task.executableURL = URL(fileURLWithPath: paths[2])
      task.arguments =
        [runtime.appendingPathComponent("packages/blood-native/bin/blood-native.mjs").path]
        + plan.args
    case "blood":
      task.executableURL = URL(fileURLWithPath: paths[1])
      let fm = FileManager.default
      let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try fm.createDirectory(
        at: temp.appendingPathComponent(".blood-native"), withIntermediateDirectories: true)
      do {
        try fm.copyItem(
          at: root.appendingPathComponent("src"), to: temp.appendingPathComponent("src"))
        try fm.copyItem(
          at: runtime.appendingPathComponent("blood/native"),
          to: temp.appendingPathComponent(".blood-native/native"))
        try #"Workspace { members: ["src", ".blood-native/native"], toolchain: "0.0.27" }"#.write(
          to: temp.appendingPathComponent("workspace.blood"), atomically: true, encoding: .utf8)
      } catch {
        try? fm.removeItem(at: temp)
        throw error
      }
      task.currentDirectoryURL = temp
      scratch = temp
    default: throw CocoaError(.executableLoad)
    }
    return (
      task, scratch,
      ([plan.tool == "node" ? "blood-native" : plan.tool] + plan.args).joined(separator: " ")
    )
  }
}
