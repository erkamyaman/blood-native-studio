import Foundation

struct Verification: Decodable {
  let summary: String
  let output: String?

  static func parse(_ log: String) -> Self? {
    guard let start = log.range(of: #"(?m)^[ \t]*\{"#, options: .regularExpression)?.lowerBound
    else { return nil }
    let json = Data(log[start...].utf8)
    return try? JSONDecoder().decode(Self.self, from: Blood.verifySummary.invoke(json))
  }
}

struct SourceProblem: Equatable, Decodable {
  let path: String
  let line: Int
  let column: Int
  static func scan(_ text: String) -> [Self] {
    (try? JSONDecoder().decode([Self].self, from: Blood.locations.invoke(Data(text.utf8)))) ?? []
  }
}
