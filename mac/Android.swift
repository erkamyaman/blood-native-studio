import Foundation

struct AndroidTools {
  let sdk: String
  let ndk: String?
  let java: String?
  let buildTools: String
  var adb: URL { URL(fileURLWithPath: sdk).appendingPathComponent("platform-tools/adb") }

  init(resources: URL, environment: [String: String] = ProcessInfo.processInfo.environment) {
    let config = resources.appendingPathComponent("android-paths")
    let saved =
      (try? String(contentsOf: config, encoding: .utf8).components(separatedBy: "\n")) ?? []
    func value(_ index: Int, _ names: String...) -> String? {
      for name in names {
        if let entry = environment[name], !entry.isEmpty { return entry }
      }
      return saved.indices.contains(index) && !saved[index].isEmpty ? saved[index] : nil
    }
    let fm = FileManager.default
    let home =
      value(0, "ANDROID_HOME", "ANDROID_SDK_ROOT")
      ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Android/sdk").path
    sdk = home
    buildTools = value(3, "BUILD_TOOLS") ?? "36.0.0"
    ndk = value(1, "ANDROID_NDK_HOME") ?? Self.installedNDK(in: home)
    java = value(2, "JAVA_HOME") ?? Self.installedJava()
  }

  static func installedNDK(in sdk: String) -> String? {
    let directory = URL(fileURLWithPath: sdk).appendingPathComponent("ndk")
    let versions = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    return versions.filter { $0.first?.isNumber == true }
      .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
      .map { directory.appendingPathComponent($0).path }
      .first { version in
        ["darwin-arm64", "darwin-aarch64", "darwin-x86_64"].contains { arch in
          FileManager.default.isExecutableFile(
            atPath: version + "/toolchains/llvm/prebuilt/" + arch + "/bin/clang")
        }
      }
  }

  static func installedJava() -> String? {
    let candidates = [
      "/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home",
      "/Applications/Android Studio.app/Contents/jbr/Contents/Home",
      "/opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home",
    ]
    if let match = candidates.first(where: {
      FileManager.default.isExecutableFile(atPath: $0 + "/bin/javac")
    }) {
      return match
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/libexec/java_home")
    process.arguments = ["-v", "21+"]
    process.standardError = FileHandle.nullDevice
    let output = Pipe()
    process.standardOutput = output
    guard (try? process.run()) != nil else { return nil }
    let path = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    process.waitUntilExit()
    return process.terminationStatus == 0 && !path.isEmpty ? path : nil
  }

  func configure(_ env: inout [String: String]) {
    env["ANDROID_HOME"] = sdk
    env["ANDROID_NDK_HOME"] = ndk
    env["JAVA_HOME"] = java
    env["BUILD_TOOLS"] = buildTools
  }

  static func onlineEmulators(_ output: String, includeUSB: Bool = false) -> [String] {
    output.split(whereSeparator: \.isNewline).compactMap { line in
      let fields = line.split(whereSeparator: \.isWhitespace)
      guard fields.count >= 2, fields[1] == "device",
        fields[0].range(of: includeUSB ? #"^[a-zA-Z0-9_-]+$"# : #"^emulator-[0-9]+$"#, options: .regularExpression) != nil
      else { return nil }
      return String(fields[0])
    }.sorted()
  }

  func devices(includeUSB: Bool = false) throws -> [String] {
    guard FileManager.default.isExecutableFile(atPath: adb.path) else {
      throw AndroidError("Install Android SDK Platform-Tools. Studio expected adb at \(adb.path).")
    }
    let process = Process()
    process.executableURL = adb
    process.arguments = ["devices"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let timeout = DispatchWorkItem {
      if process.isRunning { process.terminate() }
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timeout)
    defer { timeout.cancel() }
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw AndroidError("Could not list Android emulators. Try adb devices.\n" + output)
    }
    return Self.onlineEmulators(output, includeUSB: includeUSB)
  }

  static func selected(_ serial: String?, from devices: [String]) throws -> String {
    if let serial {
      guard devices.contains(serial) else {
        throw AndroidError("The selected Android emulator is offline. Refresh the device list.")
      }
      return serial
    }
    guard let only = devices.first else {
      throw AndroidError("Start an arm64 Android emulator in Android Studio and try again.")
    }
    guard devices.count == 1 else {
      throw AndroidError("Select one of the running Android emulators first.")
    }
    return only
  }
}

private struct AndroidError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}
