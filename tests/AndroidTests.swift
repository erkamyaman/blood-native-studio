import Foundation

@main
struct AndroidTests {
  static func main() throws {
    let tasks = try Tasks()
    let project = tasks.resources.appendingPathComponent("My App")
    let overrides = AndroidTools(
      resources: tasks.resources,
      environment: [
        "ANDROID_SDK_ROOT": "/override", "ANDROID_NDK_HOME": "/override-ndk",
        "JAVA_HOME": "/override-jdk", "BUILD_TOOLS": "36.1.0",
      ])
    precondition(overrides.sdk == "/override" && overrides.ndk == "/override-ndk")
    precondition(overrides.java == "/override-jdk" && overrides.buildTools == "36.1.0")
    for (version, arch) in [("27.9", "darwin-x86_64"), ("27.10", "darwin-arm64"), ("28", "linux")] {
      let bin = project.appendingPathComponent(
        "ndk/\(version)/toolchains/llvm/prebuilt/\(arch)/bin")
      try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
      try FileManager.default.createSymbolicLink(
        at: bin.appendingPathComponent("clang"), withDestinationURL: URL(fileURLWithPath: "/bin/sh")
      )
    }
    precondition(AndroidTools.installedNDK(in: project.path) == project.path + "/ndk/27.10")
    let devices = try tasks.androidDevices()
    precondition(devices == ["emulator-5554", "emulator-5560"])
    let only = try AndroidTools.selected(nil, from: [devices[0]])
    precondition(only == devices[0])
    precondition((try? AndroidTools.selected(nil, from: [])) == nil)
    precondition((try? tasks.prepare("run", "android", project, "")) == nil)
    precondition((try? tasks.prepare("snapshot", "android", project, "", serial: "phone")) == nil)
    let run = try tasks.prepare("run", "android", project, "", serial: devices[1]).0
    precondition(run.arguments == ["run", "android", project.path, devices[1]])
    precondition(run.environment?["ANDROID_NDK_HOME"] == "/Test NDK")
    precondition(run.environment?["JAVA_HOME"] == "/jdk")
    let snapshot = try tasks.prepare("snapshot", "android", project, "", serial: devices[1]).0
    precondition(
      snapshot.executableURL?.path == run.environment!["ANDROID_HOME"]! + "/platform-tools/adb")
    precondition(snapshot.arguments == ["-s", devices[1], "exec-out", "screencap", "-p"])
    let build = try tasks.prepare("build", "android", project, "").0
    precondition(build.arguments == ["build", "android", project.path])
    func usesRules(_ action: String) throws -> Bool {
      let task = try tasks.prepare(action, "android", project, "").0
      return task.arguments?.contains("--structure") == false
    }
    let fallback = try usesRules("verify")
    precondition(!fallback)
    try Data("{}".utf8).write(to: project.appendingPathComponent("verify.json"))
    let rules = try usesRules("verify")
    let structure = try usesRules("structure")
    precondition(rules && !structure)
    print("Android device selection, snapshot, build, run and verification plans passed.")
  }
}
