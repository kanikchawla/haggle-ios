import SwiftUI

/// How full a circle a limit draws: every step moves it, and it never quite closes.
func limitArc(_ limit: Int, _ used: Int = 0) -> Double { 1 - exp(-Double(limit) / (0.8 * Double(max(used, 60)))) }

/// The circle with a number. Only for dark skies: its text is white.
struct Dial: View {
  /// 0 to 1. Anything outside is clamped.
  var progress: Double
  var size: Double = 248
  var color = Color.mint
  var icon: Glyph?
  var label: String?
  var labelSize: Double = 17
  var value: String
  var caption: String?
  var captionSize: Double = 16
  var valueSize: Double = 76
  var light: Bool?
  /// A small bounce when the value is changed by hand. Not for countdowns.
  var bounce = false
  /// Instead of label, value and caption read as one sentence
  var spoken: String?

  @State private var shown = 0.0
  @State private var scale = 1.0
  @Environment(\.accessibilityReduceMotion) private var reduced

  private var target: Double { min(1, max(0, progress.isFinite ? progress : 0)) }

  var body: some View {
    let (box, unit) = (size.u, size.u / 200)
    ZStack {
      Circle().fill(
        RadialGradient(
          stops: [.init(color: .white.opacity(0), location: 0.52), .init(color: .white.opacity(0.2), location: 1)],
          center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 0.765 * box))
      Circle().stroke(.white.opacity(0.32), lineWidth: unit).padding(4 * unit)
      Arc(shown: shown, color: color, unit: unit)
      VStack(spacing: 6.u) {
        if let icon { Icon(icon, 26).padding(.bottom, label == nil ? 0 : 5.u) }
        if let label { Text(label).type(.serif, labelSize, labelSize * 1.3) }
        Text(value)
          .type(light ?? (valueSize >= 80) ? .light : .number, valueSize, valueSize * 0.95, tracking: valueSize * -0.03)
          .monospacedDigit()
          .lineLimit(1).minimumScaleFactor(0.5)
          // iOS puts all of a line's spare height above the digits
          .offset(y: (valueSize * -0.15).u)
        if let caption { Text(caption).type(.serif, captionSize, captionSize * 1.3) }
      }
      .foregroundStyle(.white).multilineTextAlignment(.center).capped()
      .frame(width: 0.88 * box)
    }
    .frame(width: box, height: box)
    .scaleEffect(scale)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spoken ?? [label, value, caption].compactMap { $0 }.joined(separator: " "))
    .onAppear { move(to: target) }
    .onChange(of: target) { move(to: target) }
    .onChange(of: value) {
      guard bounce, !reduced else { return }
      withAnimation(.easeOut(duration: 0.09)) { scale = 1.05 } completion: { withAnimation(.spring) { scale = 1 } }
    }
  }

  private func move(to share: Double) {
    if reduced { shown = share } else { withAnimation(.easeInOut(duration: 0.6)) { shown = share } }
  }

  private struct Arc: View, Animatable {
    var shown: Double
    let color: Color
    let unit: CGFloat
    var animatableData: Double {
      get { shown }
      set { shown = newValue }
    }
    var body: some View {
      ZStack {
        ForEach([(7.0, 0.22), (2.2, 1.0)], id: \.0) { width, opacity in
          Circle().trim(from: 0, to: shown)
            .stroke(color.opacity(opacity), style: StrokeStyle(lineWidth: width * unit, lineCap: .round))
            .rotationEffect(.degrees(-90))
        }
        .padding(4 * unit)
        ZStack {
          Circle().fill(.white.opacity(0.3)).frame(width: 14 * unit)
          Circle().fill(.white).frame(width: 6.4 * unit)
        }
        .offset(y: -96 * unit)
        .rotationEffect(.degrees(360 * shown))
      }
    }
  }
}
