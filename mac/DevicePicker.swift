import AppKit

struct Destination {
  let id: String
  let title: String
  let online: Bool

  static func list(_ platform: String) throws -> [Destination] {
    if platform == "ios" {
      let sims = try Simulator.list()
      let counts = Dictionary(grouping: sims, by: \.label)
      return sims.map {
        let suffix = counts[$0.label]?.count == 1 ? "" : " · " + $0.id.prefix(6)
        return Destination(id: $0.id, title: $0.label + suffix, online: $0.booted)
      }
    }
    let tools = AndroidTools(resources: try Tasks().resources)
    return try tools.virtualDevices().map { name, serial in
      if let serial {
        return Destination(
          id: serial, title: name == serial ? serial : "\(name) · \(serial)", online: true)
      }
      return Destination(id: "avd:" + name, title: name, online: false)
    }
  }

  static func ready(_ platform: String, _ id: String?) throws -> String {
    if platform == "ios" {
      let simulator = try Simulator.selected(id, from: Simulator.list())
      if !simulator.booted { try simulator.boot() }
      return simulator.id
    }
    let tools = AndroidTools(resources: try Tasks().resources)
    if let id, id.hasPrefix("avd:") {
      return try tools.bootVirtualDevice(String(id.dropFirst(4)))
    }
    return try AndroidTools.selected(id, from: tools.devices())
  }
}

extension Studio {
  @objc func changeTarget(_ sender: NSPopUpButton) {
    if sender === target {
      populateDevices([])
      refreshDevices()
    } else {
      selections[platform] = devicePicker.selectedItem?.representedObject as? String
      devicePicker.synchronizeTitleAndSelectedItem()
      devicePicker.toolTip = devicePicker.titleOfSelectedItem
    }
    canvas.needsLayout = true
    if serial?.hasPrefix("avd:") == true {
      hidePreview()
      return
    }
    switch transition(
      "target", previewPaused ? "paused" : "playing", preview.isHidden ? "hidden" : "visible")
    {
    case "hide": hidePreview()
    case "resume": showPreview()
    default: break
    }
  }

  func populateDevices(_ choices: [Destination]) {
    devicePicker.removeAllItems()
    devicePicker.addItem(withTitle: "Auto select")
    let selected = serial
    for choice in choices {
      let entry = NSMenuItem(
        title: (choice.online ? "●  " : "") + choice.title, action: nil, keyEquivalent: "")
      entry.representedObject = choice.id
      entry.toolTip = choice.online ? "Running" : "Click Run to boot this device."
      devicePicker.menu?.addItem(entry)
      if choice.id == selected { devicePicker.select(entry) }
    }
    if let selected, !choices.contains(where: { $0.id == selected }) {
      devicePicker.addItem(withTitle: choices.isEmpty ? "Selected device" : "Unavailable")
      devicePicker.lastItem?.representedObject = selected
      devicePicker.select(devicePicker.lastItem)
    }
    devicePicker.synchronizeTitleAndSelectedItem()
    devicePicker.toolTip = devicePicker.titleOfSelectedItem
  }

  func refreshDevices() {
    let scope = platform
    deviceRefresh = UUID()
    let request = deviceRefresh
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let result = Result { try Destination.list(scope) }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.deviceRefresh == request, self.platform == scope else { return }
        switch result {
        case .success(let choices): self.populateDevices(choices)
        case .failure(let error):
          self.devicePicker.toolTip = error.localizedDescription
          if self.running == nil && self.capture == nil {
            self.log.string = error.localizedDescription
          }
        }
      }
    }
  }

  func resolveRun() {
    let scope = platform
    let selected = serial
    let project = root
    let source = file
    let original = saved
    let request = UUID()
    resolving = request
    target.isEnabled = false
    devicePicker.isEnabled = false
    status.stringValue = "Preparing device…"
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let result = Result { try Destination.ready(scope, selected) }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.resolving == request else { return }
        self.resolving = nil
        self.target.isEnabled = true
        self.devicePicker.isEnabled = true
        guard self.root == project, self.file == source, self.saved == original, !self.dirty else {
          self.status.stringValue = "Project changed. Run again."
          return
        }
        switch result {
        case .success(let id):
          self.selections[scope] = id
          self.refreshDevices()
          self.start("run", resolved: id)
        case .failure(let error):
          self.status.stringValue = "Device unavailable"
          self.log.string = error.localizedDescription
          if self.capture != nil {
            print(self.log.string)
            exit(1)
          }
        }
      }
    }
  }
}
