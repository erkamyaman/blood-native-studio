import Foundation

struct Simulator {
  let id: String
  let label: String
  let booted: Bool

  static func parse(_ data: Data) throws -> [Simulator] {
    struct Entry: Decodable {
      let name, state, udid: String
      let isAvailable: Bool
    }
    struct Inventory: Decodable {
      let devices: [String: [Entry]]
    }
    let prefix = "com.apple.CoreSimulator.SimRuntime.iOS-"
    let inventory = try JSONDecoder().decode(Inventory.self, from: data)
    var result = [Simulator]()
    for (runtime, entries) in inventory.devices where runtime.hasPrefix(prefix) {
      let version = runtime.dropFirst(prefix.count).replacingOccurrences(of: "-", with: ".")
      for entry in entries where entry.isAvailable && UUID(uuidString: entry.udid) != nil {
        result.append(
          Simulator(
            id: entry.udid, label: "\(entry.name) · iOS \(version)",
            booted: entry.state == "Booted"))
      }
    }
    return result.sorted { a, b in
      if a.booted != b.booted { return a.booted }
      if a.label == b.label { return a.id < b.id }
      return a.label.localizedStandardCompare(b.label) == .orderedAscending
    }
  }

  static func selected(_ id: String?, from all: [Simulator]) throws -> Simulator {
    if let id {
      guard let match = all.first(where: { $0.id == id }) else {
        throw Failure("The selected simulator is unavailable. Refresh the device list.")
      }
      return match
    }
    let running = all.filter(\.booted)
    guard running.count == 1 else {
      throw Failure("Choose an iPhone or iPad in the sidebar and click Run.")
    }
    return running[0]
  }

  static func list() throws -> [Simulator] {
    try parse(simctl(["list", "devices", "available", "--json"], timeout: 12))
  }

  func boot() throws {
    _ = try Self.simctl(["bootstatus", id, "-b"], timeout: 180)
  }

  struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }

  private static func simctl(_ args: [String], timeout: TimeInterval) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = ["simctl"] + args
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    try process.run()
    let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
    defer { watchdog.cancel() }
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw Failure(
        "Could not \(args[0] == "list" ? "list simulators" : "start the simulator"). Check Xcode and your iOS runtime."
      )
    }
    return output
  }
}
