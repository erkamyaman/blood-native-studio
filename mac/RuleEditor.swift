import AppKit

extension Studio {
  @objc func editRule() {
    guard let root, running == nil else {
      NSSound.beep()
      return
    }
    let destination = root.appendingPathComponent("verify.json")
    if file == destination {
      window.makeFirstResponder(editor)
      return
    }
    if FileManager.default.fileExists(atPath: destination.path) {
      guard destination.resolvingSymlinksInPath() == destination, canLeave() else { return }
      if !urls.contains(destination) { load(root) }
      show(destination)
      return
    }
    let alert = NSAlert()
    alert.messageText = "What should stay true?"
    alert.informativeText =
      "Create verify.json. Verify will check the exact text at this view path after each interaction. Add a condition to check one screen."
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 6
    var fields = [NSTextField]()
    for (title, hint) in [
      ("View path", "screen/title"), ("Expected text", "Inbox"),
      ("Only when this path matches (optional)", "screen/tab"), ("Condition text", "Inbox"),
    ] {
      stack.addArrangedSubview(label(title))
      let field = NSTextField()
      field.placeholderString = hint
      field.widthAnchor.constraint(equalToConstant: 370).isActive = true
      stack.addArrangedSubview(field)
      fields.append(field)
    }
    stack.frame.size = stack.fittingSize
    alert.accessoryView = stack
    alert.window.initialFirstResponder = fields[0]
    alert.addButton(withTitle: "Create Rule")
    alert.addButton(withTitle: "Cancel")
    while alert.runModal() == .alertFirstButtonReturn {
      let values = fields.map(\.stringValue)
      guard !values[0].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        !values[2].isEmpty || values[3].isEmpty
      else {
        alert.informativeText =
          "Enter a view path and supply a condition path if you entered condition text."
        continue
      }
      guard canLeave() else { return }
      var rule: [String: Any] = ["expect": Array(values.prefix(2)), "depth": 4]
      if !values[2].isEmpty { rule["when"] = Array(values.suffix(2)) }
      do {
        var data = try JSONSerialization.data(
          withJSONObject: rule, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        data.append(10)
        try data.write(to: destination, options: .withoutOverwriting)
        load(root)
        show(destination)
        status.stringValue = "Rule saved. Choose Verify to try it."
      } catch { log.string = error.localizedDescription }
      return
    }
  }
}
