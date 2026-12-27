import SwiftUI

/// The design's own drawings, on a 24 wide square, as SVG path data.
struct Glyph: Hashable {
  let d: String
  init(_ d: String) { self.d = d }

  static func circle(_ x: Double, _ y: Double, _ r: Double) -> String {
    "M\(x - r) \(y)a\(r) \(r) 0 1 0 \(2 * r) 0a\(r) \(r) 0 1 0 \(-2 * r) 0"
  }
  static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> String {
    "M\(x + r) \(y)h\(w - 2 * r)a\(r) \(r) 0 0 1 \(r) \(r)v\(h - 2 * r)a\(r) \(r) 0 0 1 \(-r) \(r)h\(2 * r - w)a\(r) \(r) 0 0 1 \(-r) \(-r)v\(2 * r - h)a\(r) \(r) 0 0 1 \(r) \(-r)z"
  }

  static let sun = Glyph(
    circle(12, 12, 4) + "M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6L7 7M17 17l1.4 1.4M5.6 18.4L7 17M17 7l1.4-1.4")
  static let timer = Glyph(circle(12, 13, 7) + "M12 9.5V13l2.5 1.5M10 3h4")
  static let moon = Glyph("M19 14.5A8 8 0 0 1 9.5 5 7.5 7.5 0 1 0 19 14.5z")
  static let bubble = Glyph("M4 12a8 7 0 1 1 4 6l-4 1 1-3.5A7 7 0 0 1 4 12z")
  static let key = Glyph(circle(8, 12, 3.5) + "M11.5 12H20M17 12v3")
  static let up = Glyph("M12 19V5M6 11l6-6 6 6")
  static let plus = Glyph("M12 6v12M6 12h12")
  static let minus = Glyph("M6 12h12")
  static let back = Glyph("M19 12H5M11 6l-6 6 6 6")
  static let bars = Glyph("M6 19v-6M12 19V6M18 19v-9")
  static let tick = Glyph("M6 12.5l4 4 8-9")
  static let cross = Glyph("M18 6L6 18M6 6l12 12")
  static let next = Glyph("M9 18l6-6-6-6")
  static let instagram = Glyph(box(4, 4, 16, 16, 5) + circle(12, 12, 3.6) + "M16.6 7.4h.01")
  static let grid = Glyph(box(3, 3, 7, 7, 1) + box(14, 3, 7, 7, 1) + box(14, 14, 7, 7, 1) + box(3, 14, 7, 7, 1))
  static let phone = Glyph(
    "M13.832 16.568a1 1 0 0 0 1.213-.303l.355-.465A2 2 0 0 1 17 15h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2A18 18 0 0 1 2 4a2 2 0 0 1 2-2h3a2 2 0 0 1 2 2v3a2 2 0 0 1-.8 1.6l-.468.351a1 1 0 0 0-.292 1.233 14 14 0 0 0 6.392 6.384"
  )
}

/// Reads the part of SVG path data that the drawings use: M L H V C A Z, big and small.
func svgPath(_ d: String) -> Path {
  let text = Array(d)
  var i = 0
  var path = Path()
  var (at, start) = (CGPoint.zero, CGPoint.zero)
  var command: Character = "M"

  func skip() { while i < text.count, text[i] == " " || text[i] == "," { i += 1 } }
  /// Numbers may touch: "1.4-1.4", ".5.5"
  func number() -> CGFloat? {
    skip()
    var digits = ""
    while i < text.count {
      let c = text[i]
      guard c.isNumber || (c == "-" && digits.isEmpty) || (c == "." && !digits.contains(".")) else { break }
      digits.append(c)
      i += 1
    }
    return Double(digits).map { CGFloat($0) }
  }
  /// An arc's flags are one digit, and may touch what follows
  func flag() -> Bool {
    skip()
    guard i < text.count else { return false }
    i += 1
    return text[i - 1] == "1"
  }

  while true {
    skip()
    guard i < text.count else { return path }
    if text[i].isLetter {
      command = text[i]
      i += 1
      if command == "Z" || command == "z" {
        path.closeSubpath()
        at = start
        continue
      }
    }
    let base = command.isLowercase ? at : .zero
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: base.x + x, y: base.y + y) }
    // Not something the drawings use
    guard let first = number() else { return path }
    switch Character(command.lowercased()) {
    case "m":
      at = point(first, number() ?? 0)
      start = at
      path.move(to: at)
      command = command == "m" ? "l" : "L"
    case "l":
      at = point(first, number() ?? 0)
      path.addLine(to: at)
    case "h":
      at.x = base.x + first
      path.addLine(to: at)
    case "v":
      at.y = base.y + first
      path.addLine(to: at)
    case "c":
      let a = point(first, number() ?? 0)
      let b = point(number() ?? 0, number() ?? 0)
      at = point(number() ?? 0, number() ?? 0)
      path.addCurve(to: at, control1: a, control2: b)
    case "a":
      let ry = number() ?? 0
      _ = number()
      let (large, sweep) = (flag(), flag())
      let end = point(number() ?? 0, number() ?? 0)
      arc(&path, from: at, to: end, rx: first, ry: ry, large: large, sweep: sweep)
      at = end
    default: return path
    }
  }
}

/// An SVG arc without rotation: a circle's arc once x and y are divided by the radii.
private func arc(_ path: inout Path, from a: CGPoint, to b: CGPoint, rx: CGFloat, ry: CGFloat, large: Bool, sweep: Bool) {
  let (p, q) = (CGPoint(x: a.x / rx, y: a.y / ry), CGPoint(x: b.x / rx, y: b.y / ry))
  let (dx, dy) = (q.x - p.x, q.y - p.y)
  let length = (dx * dx + dy * dy).squareRoot()
  if length == 0 { return }
  // Too far apart for the radius: it grows until they fit
  let r = max(1, length / 2)
  let height = max(0, r * r - length * length / 4).squareRoot() * (large == sweep ? -1 : 1)
  let center = CGPoint(x: (p.x + q.x) / 2 - dy / length * height, y: (p.y + q.y) / 2 + dx / length * height)
  path.addArc(
    center: center, radius: r, startAngle: .radians(atan2(p.y - center.y, p.x - center.x)),
    endAngle: .radians(atan2(q.y - center.y, q.x - center.x)), clockwise: !sweep,
    transform: CGAffineTransform(scaleX: rx, y: ry))
}

struct GlyphShape: Shape {
  let glyph: Glyph
  func path(in rect: CGRect) -> Path {
    svgPath(glyph.d).applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
  }
}

struct Icon: View {
  let glyph: Glyph
  var size: Double = 22
  var stroke = 1.7
  init(_ glyph: Glyph, _ size: Double = 22, stroke: Double = 1.7) { (self.glyph, self.size, self.stroke) = (glyph, size, stroke) }
  var body: some View {
    GlyphShape(glyph: glyph)
      .stroke(style: StrokeStyle(lineWidth: (stroke * size / 24).u, lineCap: .round, lineJoin: .round))
      .frame(width: size.u, height: size.u)
      .accessibilityHidden(true)
  }
}
