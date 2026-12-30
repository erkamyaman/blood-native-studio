import AppKit
import ImageIO

/// A fresh session owns one target. Old callbacks never paint over a new selection.
final class LivePreview {
  private let queue = DispatchQueue(label: "org.blood-native.studio.preview", qos: .utility)
  private var session: CaptureSession?
  private(set) var androidSerial: String?
  private(set) var pixelSize = CGSize.zero

  func stop() {
    session?.cancel()
    session = nil
    androidSerial = nil
    pixelSize = .zero
  }

  func start(
    platform: String, project: URL, serial: String?,
    onFrame: @escaping (Result<CGImage, Error>) -> Void
  ) {
    stop()
    let current = CaptureSession()
    session = current
    request(current, platform, project, serial, onFrame)
  }

  private func request(
    _ current: CaptureSession, _ platform: String, _ project: URL, _ serial: String?,
    _ onFrame: @escaping (Result<CGImage, Error>) -> Void
  ) {
    queue.async { [weak self] in
      guard !current.isCancelled else { return }
      let frame = Result { try current.read(platform, project, serial) }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.session === current else { return }
        let capture = try? frame.get()
        self.androidSerial = capture?.serial
        self.pixelSize = capture?.pixels ?? .zero
        onFrame(frame.map { $0.image })
        if case .success = frame {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard self?.session === current else { return }
            self?.request(current, platform, project, serial, onFrame)
          }
        } else {
          current.cancel()
        }
      }
    }
  }
}

private final class CaptureSession {
  private let lock = NSLock()
  private var cancelled = false
  private var active: Process?
  private var plan: Process?

  var isCancelled: Bool { lock.withLock { cancelled } }

  private static func interrupt(_ task: Process) {
    guard task.isRunning else { return }
    task.terminate()
    DispatchQueue.global().asyncAfter(deadline: .now() + 1) { [weak task] in
      // A disconnected emulator can leave its capture client unresponsive.
      guard let task, task.isRunning else { return }
      kill(task.processIdentifier, SIGKILL)
    }
  }

  func cancel() {
    let process = lock.withLock {
      cancelled = true
      return active
    }
    if let process { Self.interrupt(process) }
  }

  func read(_ platform: String, _ project: URL, _ serial: String?) throws -> (
    image: CGImage, serial: String?, pixels: CGSize
  ) {
    if plan == nil {
      plan = try Tasks().prepare("snapshot", platform, project, "", serial: serial).0
    }
    let task = Process()
    task.executableURL = plan?.executableURL
    task.environment = plan?.environment
    task.arguments = plan?.arguments
    task.standardError = FileHandle.nullDevice
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(
      at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: folder) }
    task.currentDirectoryURL = folder
    let frame = folder.appendingPathComponent(platform == "ios" ? "frame.jpg" : "frame.png")
    if platform == "ios" {
      // Some simctl versions treat "-" as a literal filename, even for stdout.
      guard let arguments = task.arguments, arguments.last == "-" else {
        throw CocoaError(.executableLoad)
      }
      task.arguments = Array(arguments.dropLast()) + [frame.path]
      task.standardOutput = FileHandle.nullDevice
    } else {
      guard fm.createFile(atPath: frame.path, contents: nil) else {
        throw CocoaError(.fileWriteUnknown)
      }
      task.standardOutput = try FileHandle(forWritingTo: frame)
    }
    guard !isCancelled else { throw CancellationError() }
    try task.run()
    let aborted = lock.withLock {
      active = task
      return cancelled
    }
    if aborted { Self.interrupt(task) }
    let timeout = DispatchWorkItem { [weak task] in
      if let task { Self.interrupt(task) }
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + 6, execute: timeout)
    task.waitUntilExit()
    timeout.cancel()
    lock.withLock { active = nil }
    if let output = task.standardOutput as? FileHandle, platform == "android" {
      try output.close()
    }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 1400,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard task.terminationStatus == 0,
      let source = CGImageSourceCreateWithURL(frame as CFURL, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int,
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else {
      let message =
        platform == "ios"
        ? "Boot one iPhone simulator and retry." : "Start the selected Android emulator and retry."
      throw NSError(
        domain: "Studio.Preview", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
    let args = task.arguments ?? []
    let device = platform == "android" && args.count >= 2 && args[0] == "-s" ? args[1] : nil
    return (image, device, CGSize(width: width, height: height))
  }
}
