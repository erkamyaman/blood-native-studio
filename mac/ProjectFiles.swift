import Foundation

// Resolve local files here. Blood selects and orders the files shown in the editor.
func projectFiles(in directory: URL) -> [String]? {
  let root = directory.resolvingSymlinksInPath()
  let fm = FileManager.default
  guard
    let entries = fm.enumerator(
      at: root.appendingPathComponent("src"), includingPropertiesForKeys: [.isRegularFileKey],
      options: .skipsHiddenFiles)
  else { return nil }

  let prefix = root.path + "/"
  var paths = Set<String>()
  func collect(_ entry: URL) {
    let file = entry.resolvingSymlinksInPath()
    guard file.path.hasPrefix(prefix),
      let values = try? file.resourceValues(forKeys: [.isRegularFileKey]),
      values.isRegularFile == true
    else { return }
    paths.insert(String(file.path.dropFirst(prefix.count)))
  }
  for case let entry as URL in entries { collect(entry) }
  let configs = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
  for file in configs ?? [] where file.pathExtension == "json" || file.pathExtension == "name" {
    collect(file)
  }
  return paths.sorted()
}
