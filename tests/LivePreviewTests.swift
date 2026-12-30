import AppKit

// Compile only with mac/LivePreview.swift to exercise capture without an SDK.
struct Tasks {
  func prepare(
    _ action: String, _ platform: String, _ project: URL, _ name: String, serial: String?
  ) throws -> (Process, URL?, String) {
    precondition(action == "snapshot")
    let task = Process()
    task.executableURL = Bundle.main.executableURL!
    task.arguments =
      (platform == "android" ? ["-s", "emulator-5556"] : []) + [
        platform, project.path, serial ?? "", "-",
      ]
    return (task, nil, "")
  }
}

@main
struct LivePreviewTests {
  static func main() throws {
    let fm = FileManager.default
    var args = CommandLine.arguments
    if args.count == 7 { args.removeSubrange(1...2) }
    if args.count == 5 {
      let marker = URL(fileURLWithPath: args[2]).appendingPathComponent("active")
      if args[3] == "sleep" {
        signal(SIGTERM, SIG_IGN)
        try String(getpid()).write(to: marker, atomically: true, encoding: .utf8)
        sleep(15)
        return
      }
      if args[3] == "bad" {
        print("not a screenshot")
        return
      }
      if let value = try? String(contentsOf: marker, encoding: .utf8), let pid = Int32(value) {
        precondition(kill(pid, 0) != 0, "New capture started before previous capture exited")
      }
      let width = args[1] == "ios" ? 24 : 700
      let height = args[1] == "ios" ? 64 : 2800
      let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
      let png = image.representation(using: .png, properties: [:])!
      if args[1] == "ios" {
        try png.write(to: URL(fileURLWithPath: args[4]))
      } else {
        FileHandle.standardOutput.write(png)
      }
      return
    }
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    func wait(_ seconds: Double = 10, until done: () -> Bool) {
      let deadline = Date().addingTimeInterval(seconds)
      while !done() && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
      }
      precondition(done(), "Timed out waiting for preview")
    }
    let preview = LivePreview()
    preview.start(platform: "android", project: root, serial: "sleep") { _ in
      fatalError("Stale frame after target switch")
    }
    wait { fm.fileExists(atPath: root.appendingPathComponent("active").path) }
    for (platform, width) in [("ios", 24), ("android", 350)] {
      var count = 0
      preview.start(platform: platform, project: root, serial: nil) { result in
        precondition(Thread.isMainThread)
        guard case .success(let image) = result else { fatalError("Missing frame: \(result)") }
        precondition(image.width == width && image.height == (platform == "ios" ? 64 : 1400))
        precondition(preview.androidSerial == (platform == "ios" ? nil : "emulator-5556"))
        precondition(
          preview.pixelSize
            == (platform == "ios"
              ? CGSize(width: 24, height: 64) : CGSize(width: 700, height: 2800)))
        count += 1
        if count == 3 { preview.stop() }
      }
      wait { count >= 3 }
      precondition(preview.androidSerial == nil && preview.pixelSize == .zero)
      RunLoop.main.run(until: Date().addingTimeInterval(0.4))
      precondition(count == 3, "Unexpected refresh after stop")
    }
    var errors = 0
    preview.start(platform: "android", project: root, serial: "bad") { result in
      guard case .failure = result else { fatalError("Accepted invalid screenshot") }
      errors += 1
    }
    wait { errors > 0 }
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    precondition(errors == 1)
    print("Preview passed target switch, cancellation, refresh, stop and malformed capture checks.")
  }
}
