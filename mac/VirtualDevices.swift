import Foundation

private struct VirtualDeviceError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

extension AndroidTools {
  private var emulator: URL { URL(fileURLWithPath: sdk).appendingPathComponent("emulator/emulator") }

  private func query(_ tool: URL, _ arguments: [String]) throws -> [String] {
    let process = Process()
    process.executableURL = tool
    process.arguments = arguments
    var env = ProcessInfo.processInfo.environment
    configure(&env)
    process.environment = env
    process.standardError = FileHandle.nullDevice
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    let timer = DispatchWorkItem {
      if process.isRunning { process.terminate() }
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timer)
    defer { timer.cancel() }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw VirtualDeviceError("Could not query \(tool.lastPathComponent). Refresh the device list.")
    }
    return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
  }

  private func runningAVDs() throws -> [(name: String, serial: String)] {
    try devices().map { serial in
      let response = try? query(adb, ["-s", serial, "emu", "avd", "name"])
      let name = response?.first.flatMap { $0.hasPrefix("KO:") || $0 == "OK" ? nil : $0 }
      return (name ?? serial, serial)
    }
  }

  func virtualDevices() throws -> [(name: String, serial: String?)] {
    let running = try runningAVDs()
    var result: [(name: String, serial: String?)] = running.map { ($0.name, $0.serial) }
    if FileManager.default.isExecutableFile(atPath: emulator.path) {
      do {
        let names = try query(emulator, ["-list-avds"])
        let stopped = Set(names).subtracting(running.map(\.name))
        result += stopped.sorted().map { ($0, nil) }
      } catch {
        if running.isEmpty { throw error }
      }
    }
    return result
  }

  func bootVirtualDevice(_ name: String, timeout: TimeInterval = 180) throws -> String {
    let matches = try virtualDevices().filter { $0.name == name }
    guard matches.count == 1, !name.isEmpty, !name.hasPrefix("-") else {
      throw VirtualDeviceError("Refresh the device list and select one Android emulator.")
    }
    let deadline = ProcessInfo.processInfo.systemUptime + timeout
    var launch: Process?
    if matches[0].serial == nil {
      let process = Process()
      process.executableURL = emulator
      process.arguments = ["-avd", name]
      var env = ProcessInfo.processInfo.environment
      configure(&env)
      process.environment = env
      process.standardInput = FileHandle.nullDevice
      process.standardOutput = FileHandle.nullDevice
      process.standardError = FileHandle.nullDevice
      try process.run()
      launch = process
    }
    while ProcessInfo.processInfo.systemUptime < deadline {
      let running = try runningAVDs().filter { $0.name == name }
      if running.count > 1 { throw VirtualDeviceError("Multiple emulators use \(name). Select a serial.") }
      if let serial = running.first?.serial,
        (try? query(adb, ["-s", serial, "shell", "getprop", "sys.boot_completed"])) == ["1"]
      {
        return serial
      }
      if let launch, !launch.isRunning, launch.terminationStatus != 0 {
        throw VirtualDeviceError("Could not launch \(name). Try starting it in Android Studio.")
      }
      Thread.sleep(forTimeInterval: min(1, max(0, deadline - ProcessInfo.processInfo.systemUptime)))
    }
    throw VirtualDeviceError("Timed out waiting for \(name) to boot. Refresh the device list.")
  }
}
