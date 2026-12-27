import SwiftUI

/// The design is drawn on a 412 x 892 frame. Everything is that size times `k`: lib/scale.ts.
enum Frame { nonisolated(unsafe) static var k: CGFloat = 1 }
extension Int { var u: CGFloat { CGFloat(self) * Frame.k } }
extension Double { var u: CGFloat { CGFloat(self) * Frame.k } }

enum Face: String {
  case sans = "Geist-Regular"
  case medium = "Geist-Medium"
  case serif = "SourceSerif4-Regular"
  case italic = "SourceSerif4-Italic"
  /// Big numbers only: 52 and up
  case number = "Outfit-Regular"
  case light = "Outfit-Light"

  func size(_ size: Double) -> Font { .custom(rawValue, size: size.u, relativeTo: .body) }
}

extension View {
  /// `line` is the line height in the same units as `size`.
  func type(_ face: Face = .sans, _ size: Double = 16, _ line: Double? = nil, tracking: Double = 0) -> some View {
    font(face.size(size)).tracking(tracking.u).lineHeight(line.map { .multiple(factor: $0 / size) })
  }
  /// For words inside a shape that cannot grow.
  func capped() -> some View { dynamicTypeSize(...DynamicTypeSize.xxLarge) }
}

extension Color {
  init(_ hex: UInt, _ opacity: Double = 1) {
    self.init(
      .sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255,
      opacity: opacity)
  }
  init(web: String) { self.init(UInt(web.dropFirst(), radix: 16) ?? 0) }

  static let ink = Color(0x0C0D10)
  static let brand = Color(0x2560BD)
  static let slate = Color(0x5F6673)
  static let mist = Color(0xF1F3F6)
  static let chosen = Color(0xCFE6FB)
  static let edge = Color(0xC9D0DA)
  static let mint = Color(0x7DF3BE)
  static let peach = Color(0xFFA36B)
  static let warning = Color(0xD9480F)
  static let failure = Color(0xB00020)
}
