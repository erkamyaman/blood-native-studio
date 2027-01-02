import AppKit

extension Studio {
  func refreshProblems(_ regression: Bool = false) {
    problems.removeAllItems()
    problems.addItem(withTitle: "Problems")
    var points = SourceProblem.scan(log.string)
    if regression {
      points.insert(
        SourceProblem(path: "src/verified_regression_tests.blood", line: 3, column: 1), at: 0)
    }
    for point in points {
      guard let path = root?.appendingPathComponent(point.path), urls.contains(path) else {
        continue
      }
      let item = NSMenuItem(
        title: "\(point.path)  ·  \(point.line)", action: #selector(jump(_:)), keyEquivalent: "")
      item.representedObject = point
      item.target = self
      problems.menu?.addItem(item)
    }
    problems.isHidden = problems.numberOfItems < 2
    problems.item(at: 0)?.title = "Problems (\(problems.numberOfItems - 1))"
  }

  @objc func jump(_ item: NSMenuItem) {
    guard running == nil, let point = item.representedObject as? SourceProblem,
      let url = root?.appendingPathComponent(point.path), urls.contains(url)
    else { return }
    if file != url {
      guard canLeave() else { return }
      show(url)
    }
    guard file == url else { return }
    revealLine(point.line)
  }

  func revealLine(_ line: Int) {
    guard line > 0 else {return}
    let text = editor.string as NSString
    var offset = 0
    for _ in 1..<line {
      if offset >= text.length { return }
      offset = NSMaxRange(text.lineRange(for: NSRange(location: offset, length: 0)))
    }
    let range = text.lineRange(for: NSRange(location: offset, length: 0))
    editor.setSelectedRange(range)
    editor.scrollRangeToVisible(range)
    window.makeFirstResponder(editor)
  }
}
