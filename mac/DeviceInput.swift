import AppKit

struct EmulatorFrame: Equatable {
  let serial: String
  let pixelSize: CGSize

  init?(serial: String?, pixelSize: CGSize) {
    guard let serial, serial.range(of: #"^emulator-[0-9]+\z"#, options: .regularExpression) != nil,
      [pixelSize.width, pixelSize.height].allSatisfy({
        $0 >= 1 && $0 <= 65536 && $0.rounded() == $0
      })
    else { return nil }
    self.serial = serial
    self.pixelSize = pixelSize
  }

  // Map the displayed thumbnail's centered aspect fit to the original screencap pixels.
  func tap(at point: CGPoint, in bounds: CGRect, thumbnail: CGSize, flipped: Bool) -> [String]? {
    guard thumbnail.width > 0, thumbnail.height > 0, bounds.width > 0, bounds.height > 0 else {
      return nil
    }
    let scale = min(bounds.width / thumbnail.width, bounds.height / thumbnail.height)
    let width = thumbnail.width * scale
    let height = thumbnail.height * scale
    let u = (point.x - bounds.midX) / width + 0.5
    let v = (point.y - bounds.midY) * (flipped ? 1 : -1) / height + 0.5
    guard u >= 0, u < 1, v >= 0, v < 1 else { return nil }
    let x = Int(u * pixelSize.width)
    let y = Int(v * pixelSize.height)
    // Guard on the selected transport itself so a phone cannot receive a tap.
    return [
      "-s", serial, "shell", #"test "$(getprop ro.kernel.qemu)" = 1 && input tap \#(x) \#(y)"#,
    ]
  }
}

final class DeviceInputView: NSImageView {
  var onError: ((String) -> Void)?
  private var binding: EmulatorFrame?
  private var received: TimeInterval = 0
  private var pending: Operation?
  lazy var inputToggle: NSButton = {
    let toggle = NSButton(
      checkboxWithTitle: "Enable taps", target: self, action: #selector(toggleTaps))
    toggle.isHidden = true
    toggle.state = .off
    return toggle
  }()

  func bind(serial: String?, pixelSize: CGSize) {
    let next = EmulatorFrame(serial: serial, pixelSize: pixelSize)
    if next != binding {
      disconnect()
      binding = next
      if let next {
        inputToggle.isHidden = false
        inputToggle.toolTip = "Send clicks to \(next.serial), including other apps on its screen."
      }
    }
    received = ProcessInfo.processInfo.systemUptime
  }

  func disconnect() {
    binding = nil
    inputToggle.state = .off
    inputToggle.isHidden = true
    toggleTaps()
  }

  @objc private func toggleTaps() {
    if inputToggle.state != .on {
      pending?.cancel()
      pending = nil
    }
    window?.invalidateCursorRects(for: self)
  }

  override func resetCursorRects() {
    if binding != nil && inputToggle.state == .on { addCursorRect(bounds, cursor: .crosshair) }
  }

  override func mouseDown(with event: NSEvent) {
    guard let image, let binding, inputToggle.state == .on, pending == nil,
      ProcessInfo.processInfo.systemUptime - received < 3,
      let args = binding.tap(
        at: convert(event.locationInWindow, from: nil), in: bounds, thumbnail: image.size,
        flipped: isFlipped)
    else { return }
    let token = Operation()
    pending = token
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let task = Process()
      task.executableURL = AndroidTools(resources: Bundle.main.resourceURL!).adb
      task.arguments = args
      task.standardOutput = FileHandle.nullDevice
      task.standardError = FileHandle.nullDevice
      guard !token.isCancelled else { return }
      let ok: Bool
      do {
        try task.run()
        let timeout = DispatchWorkItem { [weak task] in
          if let task, task.isRunning { task.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: timeout)
        task.waitUntilExit()
        timeout.cancel()
        ok = task.terminationStatus == 0
      } catch { ok = false }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.pending === token else { return }
        self.pending = nil
        if !ok {
          self.inputToggle.state = .off
          self.toggleTaps()
          self.onError?(
            "Tap failed. Confirm that \(binding.serial) is still running and enable taps again.")
        }
      }
    }
  }
}
