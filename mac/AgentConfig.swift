import Foundation

enum AgentConfig {
  case desktop, codex, opencode

  func render(command: String, args: [String]) throws -> String {
    if self == .codex {
      let encoder = JSONEncoder()
      encoder.outputFormatting = .withoutEscapingSlashes
      let bin = String(decoding: try encoder.encode(command), as: UTF8.self)
      let array = String(decoding: try encoder.encode(args), as: UTF8.self)
      return
        "[mcp_servers.blood_native_studio]\ncommand = \(bin)\nargs = \(array)\ntool_timeout_sec = 320"
    }
    let settings: [String: Any]
    if self == .opencode {
      let local: [String: Any] = ["type": "local", "command": [command] + args]
      settings = ["mcp": ["servers": ["blood-native-studio": local]]]
    } else {
      let config: [String: Any] = ["command": command, "args": args]
      settings = ["mcpServers": ["blood-native-studio": config]]
    }
    return String(
      decoding: try JSONSerialization.data(
        withJSONObject: settings,
        options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]), as: UTF8.self)
  }
}
