import Foundation

enum Blood: Int32 {
  case plan = 1, design, highlight, project, summary, save, configuration, layout, commands, rule

  case starter = 11, compose = 12, shell = 20, transition = 21, navigate = 22, mobile = 23, interact = 24

  case locations = 25, assistantArgs, assistantRequest, verifySummary

  func invoke(_ input: Data) throws -> Data {
    var bytes = Data(count: 4096)
    for _ in 0...1 {
      let count = input.withUnsafeBytes { src in
        bytes.withUnsafeMutableBytes { dst in
          studio_apply(rawValue, src.bindMemory(to: UInt8.self).baseAddress, src.count,
                       dst.bindMemory(to: UInt8.self).baseAddress, dst.count)
        }
      }
      guard blood_last_trap_code() == 0, count != 0 else { throw CocoaError(.coderInvalidValue) }
      if count > 0 { return bytes.prefix(Int(count)) }
      bytes = Data(count: Int(-count))
    }
    throw CocoaError(.coderInvalidValue)
  }

  func string(_ input: some Encodable) throws -> String {
    String(decoding: try invoke(JSONEncoder().encode(input)), as: UTF8.self)
  }
  func decode<T: Decodable>(_ input: some Encodable) throws -> T {
    try JSONDecoder().decode(T.self, from: invoke(JSONEncoder().encode(input)))
  }
}
