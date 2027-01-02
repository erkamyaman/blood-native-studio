import Foundation

struct Plan: Decodable {
  let tool: String
  let args: [String]
}

struct Tasks {
  let resources = Bundle.main.resourceURL!
  let paths: [String]
  init() throws {
    let fm = FileManager.default
    let kit = resources.appendingPathComponent("runtime")
    if fm.fileExists(atPath: kit.appendingPathComponent("standalone/plasma").path) {
      let nvm = fm.homeDirectoryForCurrentUser.appendingPathComponent(".nvm/versions/node")
      let versions = (try? fm.contentsOfDirectory(atPath: nvm.path)) ?? []
      let env = ProcessInfo.processInfo.environment
      let nodes = (env["PATH"] ?? "").split(separator: ":").filter { $0.hasPrefix("/") }.map { String($0) + "/node" }
      let installed = versions.filter { $0.hasPrefix("v24.") }.sorted {
        $0.compare($1, options: .numeric) == .orderedDescending
      }.map { nvm.path + "/" + $0 + "/bin/node" }
      let candidates = nodes + installed + ["/opt/homebrew/bin/node", "/usr/local/bin/node"]
      guard let node = candidates.first(where: { fm.isExecutableFile(atPath: $0) }) else {
        throw NSError(domain: "Studio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Install Node.js 24 and reopen Studio."])
      }
      let cache = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                             appropriateFor: nil, create: true)
        .appendingPathComponent("Blood Native Studio/Runtimes", isDirectory: true)
      try fm.createDirectory(at: cache, withIntermediateDirectories: true)
      let target = cache.appendingPathComponent("d40cfdc-alpha1", isDirectory: true)
      if !fm.fileExists(atPath: target.path) {
        let staged = cache.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: staged) }
        try fm.copyItem(at: kit, to: staged)
        do { try fm.moveItem(at: staged, to: target) }
        catch { if !fm.fileExists(atPath: target.path) { throw error } }
      }
      let search = (env["PATH"] ?? "").split(separator: ":").filter { $0.hasPrefix("/") }
      let compilers = [resources.appendingPathComponent("compiler/blood").path,
                       fm.homeDirectoryForCurrentUser.appendingPathComponent(".blood/bin/blood").path]
        + search.map { String($0) + "/blood" } + ["/opt/homebrew/bin/blood", "/usr/local/bin/blood"]
      guard let compiler = compilers.first(where: { fm.isExecutableFile(atPath: $0) }) else {
        throw NSError(domain: "Studio", code: 2, userInfo: [NSLocalizedDescriptionKey: "Install Blood 0.0.28 in ~/.blood/bin and reopen Studio."])
      }
      paths = [target.path, compiler, node]
      return
    }
    paths = try String(contentsOf: resources.appendingPathComponent("paths"), encoding: .utf8)
      .components(separatedBy: "\n")
    guard paths.count >= 3, paths.prefix(3).allSatisfy({ $0.hasPrefix("/") }) else {
      throw CocoaError(.fileReadCorruptFile)
    }
  }
  func androidDevices() throws -> [String] {
    try AndroidTools(resources: resources).devices()
  }

  func prepare(
    _ action: String, _ target: String, _ root: URL, _ name: String, serial: String? = nil,
    preparedSimulator: String? = nil
  ) throws -> (
    Process, URL?, String
  ) {
    let needsAndroid =
      target == "android" && ["doctor", "run", "build", "snapshot"].contains(action)
    let android = needsAndroid ? AndroidTools(resources: resources) : nil
    var device = ""
    if let android, action == "run" || action == "snapshot" {
      device = try AndroidTools.selected(serial, from: android.devices())
    } else if target == "ios", action == "run", let id = preparedSimulator,
      UUID(uuidString: id) != nil {
      device = id
    } else if target == "ios", action == "run" || action == "snapshot" {
      let sim = try Simulator.selected(serial, from: Simulator.list())
      guard sim.booted else { throw Simulator.Failure("Click Run to start the selected simulator.") }
      device = sim.id
    }
    let rules = root.appendingPathComponent("verify.json")
    let command =
      action == "verify" && !FileManager.default.fileExists(atPath: rules.path)
      ? "structure" : action
    let plan: Plan = try Blood.plan.decode([command, target, action == "create" ? name : root.path, device])
    let task = Process()
    var env = ProcessInfo.processInfo.environment
    env["PATH"] =
      paths.dropFirst().prefix(2).map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
      .joined(
        separator: ":") + ":/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
    env["NO_COLOR"] = "1"
    android?.configure(&env)
    task.environment = env
    task.currentDirectoryURL = root
    task.arguments = plan.args
    let runtime = URL(fileURLWithPath: paths[0])
    var scratch: URL?
    switch plan.tool {
    case "xcrun": task.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    case "adb":
      guard let android else { throw CocoaError(.executableLoad) }
      task.executableURL = android.adb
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
        try #"Workspace { members: ["src", ".blood-native/native"], toolchain: "0.0.28" }"#.write(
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
