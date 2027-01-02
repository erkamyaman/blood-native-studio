import Foundation

@main
struct DeviceToolTests {
  static func main() throws {
    let project = URL(fileURLWithPath: CommandLine.arguments[1])
    let tools = DeviceTools(
      project: project, target: "emulator-5554", android: true, resources: project)
    let app = try tools.identifier()
    precondition(app == "dev.bloodnative.plasma.cabinbag")
    try FileManager.default.removeItem(at: project.appendingPathComponent("plasma.name"))
    let unnamed = try tools.identifier()
    precondition(unnamed == "dev.bloodnative.local.app" + CommandLine.arguments[2])
    try "cabinbag".write(to: project.appendingPathComponent("plasma.name"), atomically: true, encoding: .utf8)
    let entries = """
      123   0   UIKitApplication:dev.bloodnative.plasma.cabinbag2[foo]
      432   0   UIKitApplication:dev.bloodnative.plasma.cabinbag[foo]
      """
    precondition(DeviceTools.simulatorPID(entries, app: app) == 432)
    precondition(DeviceTools.simulatorPID(entries, app: "dev.bloodnative.plasma.cabin") == nil)
    try tools.rotate()
    let logs = try tools.logs()
    precondition(logs == "app message")
    precondition((try? tools.screenshot()) == nil)
    for id in ["USB1000", "emulator-7777", "emulator-5554\n"] {
      let alternate = DeviceTools(project: project, target: id, android: true, resources: project)
      precondition((try? alternate.rotate()) == nil)
      precondition((try? alternate.logs()) == nil)
    }
    print("Pinned emulator, filtered app logs, rotation and rejected screenshot passed.")
  }
}
