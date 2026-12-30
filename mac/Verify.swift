import Foundation

struct Verification: Decodable {
  struct Trace: Decodable {
    enum Value: Decodable {
      case text(String)
      case number(Int)
      init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let text = try? value.decode(String.self) {
          self = .text(text)
        } else {
          self = .number(try value.decode(Int.self))
        }
      }
      var description: String {
        switch self {
        case .text(let string): return string
        case .number(let number): return String(number)
        }
      }
    }
    let steps: [[Value]]
    let expect: [String]?
  }
  struct Result: Decodable {
    let platform, status: String
    let checked: Int
    let trace: Trace?
    let structureError: String?
    let missingTaps: [String]?
  }
  let results: [Result]
  let output: String?

  static func parse(_ log: String) -> Self? {
    let lines = log.split(separator: "\n", omittingEmptySubsequences: false)
    guard let start = lines.firstIndex(where: { $0 == "{" }) else { return nil }
    return try? JSONDecoder().decode(
      Self.self, from: Data(lines[start...].joined(separator: "\n").utf8))
  }

  var summary: String {
    struct Report: Encodable {
      let platform, status: String
      let checked: Int
      let issue: String
      let trace: Bool
      let steps: [[String]]
      let expected, missing: [String]
      let output: String
    }
    let reports = results.enumerated().map { i, r in
      Report(platform: r.platform, status: r.status, checked: r.checked, issue: r.structureError ?? "",
             trace: r.trace != nil, steps: r.trace?.steps.map { $0.map(\.description) } ?? [],
             expected: r.trace?.expect ?? [], missing: r.missingTaps ?? [],
             output: i == results.count - 1 ? output.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "" : "")
    }
    return (try? Blood.summary.string(reports)) ?? "See Verify output below."
  }
}

struct SourceProblem: Equatable {
  let path: String
  let line: Int
  let column: Int
  static func scan(_ text: String) -> [Self] {
    guard
      let pattern = try? NSRegularExpression(
        pattern: #"(?:^|[\s(/])(src/[\w./-]+\.blood):(\d+)(?::(\d+))?"#)
    else { return [] }
    let ns = text as NSString
    var seen = Set<String>()
    return pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap {
      match in
      let path = ns.substring(with: match.range(at: 1))
      let number = ns.substring(with: match.range(at: 2))
      guard !path.contains(".."), let line = Int(number), line > 0,
        seen.insert(path + ":" + number).inserted
      else { return nil }
      let col = match.range(at: 3)
      return Self(
        path: path, line: line,
        column: col.location == NSNotFound ? 1 : Int(ns.substring(with: col)) ?? 1)
    }
  }
}
