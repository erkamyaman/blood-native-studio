import AppKit

@main
struct DeviceInputTests {
  static func main() throws {
    let size = CGSize(width: 1080, height: 2400)
    let serial = "emulator-5556"
    let phone = EmulatorFrame(serial: serial, pixelSize: size)!
    for invalid in [
      nil, "", "12345", "emulator-", "emulator-55a", "emulator-5554\n", "192.168.1.1:5555",
    ] as [String?] {
      precondition(EmulatorFrame(serial: invalid, pixelSize: size) == nil)
    }
    precondition(EmulatorFrame(serial: serial, pixelSize: .zero) == nil)
    let bounds = CGRect(x: 10, y: 20, width: 240, height: 400)
    func tap(_ x: CGFloat, _ y: CGFloat, flipped: Bool = false) -> [String]? {
      phone.tap(
        at: CGPoint(x: x, y: y), in: bounds, thumbnail: CGSize(width: 630, height: 1400),
        flipped: flipped)
    }
    precondition(
      tap(130, 220) == [
        "-s", serial, "shell", #"test "$(getprop ro.kernel.qemu)" = 1 && input tap 540 1200"#,
      ])
    precondition(tap(40, 420)?.last?.hasSuffix("tap 0 0") == true)
    precondition(tap(219.99, 20.01)?.last?.hasSuffix("tap 1079 2399") == true)
    precondition(tap(85, 120, flipped: true)?.last?.hasSuffix("tap 270 600") == true)
    precondition(tap(85, 120)?.last?.hasSuffix("tap 270 1800") == true)
    precondition(tap(39, 220) == nil && tap(220, 220) == nil && tap(130, 20) == nil)
    let landscape = EmulatorFrame(serial: serial, pixelSize: CGSize(width: 2400, height: 1080))!
    func wide(_ y: CGFloat) -> [String]? {
      landscape.tap(
        at: CGPoint(x: 130, y: y), in: bounds, thumbnail: CGSize(width: 1400, height: 630),
        flipped: false)
    }
    precondition(wide(165) == nil && wide(275) == nil)
    precondition(wide(220)?.last?.hasSuffix("tap 1200 540") == true)
    let _ = NSApplication.shared
    let view = DeviceInputView()
    view.bind(serial: serial, pixelSize: size)
    precondition(view.inputToggle.state == .off && !view.inputToggle.isHidden)
    view.inputToggle.performClick(nil)
    view.bind(serial: serial, pixelSize: size)
    precondition(view.inputToggle.state == .on)
    view.bind(serial: "emulator-5558", pixelSize: size)
    precondition(view.inputToggle.state == .off)
    view.inputToggle.performClick(nil)
    view.disconnect()
    precondition(view.inputToggle.state == .off && view.inputToggle.isHidden)
    // Drive an AppKit mouse event into a local recording executable, never a real adb.
    let fm = FileManager.default
    let sdk = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: sdk) }
    let stub = sdk.appendingPathComponent("platform-tools/adb")
    try fm.createDirectory(at: stub.deletingLastPathComponent(), withIntermediateDirectories: true)
    try """
    #!/bin/sh
    printf '%s\\n' "$@" > "$ANDROID_HOME/input" && /bin/mv "$ANDROID_HOME/input" "$ANDROID_HOME/received"
    """.write(to: stub, atomically: true, encoding: .utf8)
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stub.path)
    setenv("ANDROID_HOME", sdk.path, 1)
    precondition(AndroidTools(resources: Bundle.main.resourceURL!).adb.path == stub.path)
    let received = sdk.appendingPathComponent("received")
    let window = NSWindow(
      contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = view
    view.imageScaling = .scaleProportionallyUpOrDown
    view.image = NSImage(size: CGSize(width: 630, height: 1400))
    view.bind(serial: serial, pixelSize: size)
    let location = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
    let click = NSEvent.mouseEvent(
      with: .leftMouseDown, location: location, modifierFlags: [],
      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
      context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    precondition(view.hitTest(location) === view)
    view.mouseDown(with: click)
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    precondition(!fm.fileExists(atPath: received.path))
    view.inputToggle.performClick(nil)
    view.mouseDown(with: click)
    let deadline = Date().addingTimeInterval(3)
    while !fm.fileExists(atPath: received.path) && Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    let command = try String(contentsOf: received, encoding: .utf8)
    precondition(command == tap(130, 220)!.joined(separator: "\n") + "\n")
    print(
      "Emulator selection, portrait and landscape mapping, opt-in, disconnect and mock adb passed.")
  }
}
