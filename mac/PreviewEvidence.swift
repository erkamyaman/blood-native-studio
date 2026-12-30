import CoreGraphics

// Smoke exports ignore status bars and uniform launch frames. Interactive previews always show every frame.
enum PreviewEvidence {
  static func hasContent(_ image: CGImage) -> Bool {
    let w = 96
    let h = 180
    var pixels = [UInt8](repeating: 0, count: w * h)
    return pixels.withUnsafeMutableBytes { bytes in
      guard
        let ctx = CGContext(
          data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
          bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
          bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      let center = bytes[(h / 10 * w)..<(h * 9 / 10 * w)]
      return Int(center.max() ?? 0) - Int(center.min() ?? 0) > 22
    }
  }
}
