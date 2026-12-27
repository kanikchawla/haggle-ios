import SwiftUI

enum SkyName {
  case day, dusk, night, garden, dawn, sol, white
  /// Pictures with their own colours
  case kept, chat, offline, done, warning

  var stops: [Gradient.Stop] {
    func g(_ list: [(UInt, Double)]) -> [Gradient.Stop] { list.map { .init(color: Color($0.0), location: $0.1) } }
    return switch self {
    case .day: g([(0x1F62CF, 0), (0x2F74DA, 0.55), (0x7BB0EC, 0.8), (0xB5D4F6, 1)])
    case .dusk: g([(0x2B3FA6, 0), (0x5A54BE, 0.4), (0xA583CF, 0.68), (0xF3BFA9, 1)])
    case .night: g([(0x070D26, 0), (0x122456, 0.48), (0x2C4C94, 0.8), (0x6E8CCB, 1)])
    case .garden: g([(0x11716C, 0), (0x1B827B, 0.52), (0x6CC7AC, 0.8), (0xC5F2DE, 1)])
    case .dawn: g([(0xFFD9C2, 0), (0xFFF1E8, 0.34), (0xFFFFFF, 0.64)])
    case .sol: g([(0xD6E6FB, 0), (0xF4F8FE, 0.3), (0xFFFFFF, 0.6)])
    case .white: g([(0xFFFFFF, 0), (0xFFFFFF, 1)])
    case .kept: g([(0x1F62CF, 0), (0x2F74DA, 0.52), (0x86B6EE, 0.72), (0xC9E0F9, 1)])
    case .chat: g([(0xD6E6FB, 0), (0xF4F8FE, 0.24), (0xFFFFFF, 0.6)])
    case .offline: g([(0xE3E6EC, 0), (0xF6F7F9, 0.3), (0xFFFFFF, 0.6)])
    case .done: g([(0xCFF7E4, 0), (0xF3FDF8, 0.32), (0xFFFFFF, 0.6)])
    case .warning: g([(0xBBC2CE, 0), (0xBBC2CE, 1)])
    }
  }
  /// White text, so a white status bar
  var isDark: Bool { [.day, .dusk, .night, .garden, .kept].contains(self) }
}

// x, y, radius, opacity on the design's frame
private let stars: [(Double, Double, Double, Double)] = [
  (48, 120, 1.4, 0.8), (120, 70, 1, 0.6), (350, 96, 1.6, 0.9), (300, 150, 1, 0.5), (76, 250, 1.2, 0.6),
  (372, 260, 1, 0.7), (32, 380, 1.5, 0.5), (330, 400, 1.2, 0.6), (206, 58, 1.2, 0.7), (384, 470, 1, 0.5),
]

/// Behind a whole screen. White text only on the upper part of the dark ones.
struct Sky: View {
  let name: SkyName
  init(_ name: SkyName) { self.name = name }
  @Environment(Model.self) private var model
  @Environment(\.isTop) private var isTop
  @Environment(\.page) private var page

  var body: some View {
    LinearGradient(stops: name.stops, startPoint: .top, endPoint: .bottom)
      .overlay {
        if name == .night {
          Canvas { context, size in
            for (x, y, r, opacity) in stars {
              let rect = CGRect(x: size.width * (x - r) / 412, y: size.height * (y - r) / 892, width: 2 * r, height: 2 * r)
              context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)))
            }
          }
        }
      }
      .ignoresSafeArea()
      .accessibilityHidden(true)
      // The tabs all lie there at once, so only the front one counts
      .onChange(of: page != nil || isTop ? name : nil, initial: true) { _, shown in
        if let shown { model.show(dark: shown.isDark, on: page) }
      }
  }
}

/// Soft glow, with whatever belongs on it.
struct Orb<Content: View>: View {
  var size: Double = 200
  var color = Color(0x3F7BF0)
  /// Two slow breaths when the screen appears, then still
  var breathe = false
  @ViewBuilder var content: Content
  @State private var big = false
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    ZStack {
      Circle()
        .fill(
          RadialGradient(
            stops: [
              .init(color: color, location: 0), .init(color: color.opacity(0.8), location: 0.37),
              .init(color: color.opacity(0.33), location: 0.71), .init(color: color.opacity(0), location: 1),
            ], center: .center, startRadius: 0, endRadius: size.u / 2)
        )
        .scaleEffect(big ? 1.04 : 1)
        .accessibilityHidden(true)
      content.foregroundStyle(.white).multilineTextAlignment(.center).capped()
    }
    .frame(width: size.u, height: size.u)
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
    .task {
      guard breathe, !reduced else { return }
      for _ in 0..<4 {
        withAnimation(.easeInOut(duration: 1.5)) { big.toggle() }
        try? await Task.sleep(for: .seconds(1.5))
      }
    }
  }
}

/// A plain part and an italic part under it.
struct Headline: View {
  var lead: String
  var italic: String
  var tail: String?
  var size: Double = 44
  /// On one line instead of breaking between them
  var inline = false

  var body: some View {
    let gap = Text(inline ? " " : "\n").font(Face.sans.size(size))
    let first = Text(lead).font(Face.sans.size(size)).tracking((size * -0.03).u)
    let second = Text(italic).font(Face.italic.size(size)).tracking((size * -0.02).u)
    let last = Text(tail.map { "\(inline ? " " : "\n")\($0)" } ?? "").font(Face.sans.size(size)).tracking((size * -0.03).u)
    Text("\(first)\(gap)\(second)\(last)")
      .lineHeight(.multiple(factor: 1.04))
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
      .fixedSize(horizontal: false, vertical: true)
      // As in Dial: spare line height sits above the text
      .offset(y: (size * -0.08).u)
      .accessibilityLabel([lead, italic, tail].compactMap { $0 }.joined(separator: " "))
      .accessibilityAddTraits(.isHeader)
  }
}
