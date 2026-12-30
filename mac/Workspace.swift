import AppKit

// Let AppKit distribute the remaining width between tool groups.
func toolbar(_ left: [NSView], _ right: [NSView]) -> NSStackView {
  let bar = NSStackView()
  bar.orientation = .horizontal
  bar.alignment = .centerY
  bar.spacing = 12
  bar.setViews(left, in: .leading)
  bar.setViews(right, in: .trailing)
  bar.detachesHiddenViews = true
  return bar
}

final class DeviceStage: NSView {
  override func draw(_ dirtyRect: NSRect) {
    ink(0x1b1d24).setFill()
    bounds.fill()
    ink(0x343740).setFill()
    for x in stride(from: 10, to: Int(bounds.width), by: 17) {
      for y in stride(from: 10, to: Int(bounds.height)-44, by: 17) {
        NSRect(x:x, y:y, width:1, height:1).fill()
      }
    }
    ink(0x16181e).setFill()
    NSRect(x:0,y:bounds.height-43,width:bounds.width,height:43).fill()
  }
}

final class DeviceShell: NSView {
  override func draw(_ dirtyRect: NSRect) {
    let radius = bounds.width * 0.12
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx:1,dy:1), xRadius:radius,yRadius:radius)
    ink(0x07080b).setFill()
    path.fill()
    ink(0x666a78).setStroke()
    path.lineWidth = 1.5
    path.stroke()
  }
}
