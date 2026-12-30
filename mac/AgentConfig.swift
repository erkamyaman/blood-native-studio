import Foundation

enum AgentConfig: String {
  case desktop, codex, opencode

  func render(command: String, args: [String]) throws -> String {
    try Blood.configuration.string([rawValue, command] + args)
  }
}
