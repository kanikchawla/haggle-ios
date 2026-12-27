import HaggleCore
import SwiftUI

@MainActor enum Haptic {
  static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
  static func confirm() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

func announce(_ text: String) { AccessibilityNotification.Announcement(text).post() }

/// Shrinks a little while pressed.
struct Press: ButtonStyle {
  var scale = 0.97
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
      .scaleEffect(configuration.isPressed && !reduced ? scale : 1)
  }
}

extension Shape {
  func dashed(_ color: Color = .edge) -> some View {
    stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: [4.5, 3]))
  }
}

/// The wide pill at the foot of a screen.
struct Pill: View {
  enum Kind { case black, white, dashed, dashedSky, quiet }
  let title: String
  var kind = Kind.black
  var icon: Glyph?
  var action: () -> Void
  init(_ title: String, _ kind: Kind = .black, icon: Glyph? = nil, action: @escaping () -> Void) {
    (self.title, self.kind, self.icon, self.action) = (title, kind, icon, action)
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10.u) {
        if let icon { Icon(icon, 20) }
        Text(title).type(.medium, 17).multilineTextAlignment(.center)
      }
      .foregroundStyle(kind == .black || kind == .dashedSky ? .white : .ink)
      .padding(.horizontal, 14.u).padding(.vertical, 8.u)
      .frame(maxWidth: .infinity, minHeight: kind == .quiet ? 48.u : 58.u)
      .background {
        switch kind {
        case .black: Capsule().fill(Color.ink)
        case .white: Capsule().fill(.white)
        case .dashed: Capsule().dashed().padding(0.75)
        case .dashedSky: Capsule().fill(Color(0x070D26, 0.45)).overlay { Capsule().dashed(.white.opacity(0.65)).padding(0.75) }
        case .quiet: Color.clear
        }
      }
      .contentShape(.capsule)
    }
    .buttonStyle(Press())
  }
}

/// A round button with an icon.
struct Round: View {
  let glyph: Glyph
  let label: String
  var fill = Color.mist
  var tint = Color.ink
  var size: Double = 48
  var action: () -> Void
  init(
    _ glyph: Glyph, _ label: String, fill: Color = .mist, tint: Color = .ink, size: Double = 48,
    action: @escaping () -> Void
  ) { (self.glyph, self.label, self.fill, self.tint, self.size, self.action) = (glyph, label, fill, tint, size, action) }

  var body: some View {
    Button(action: action) {
      Icon(glyph).foregroundStyle(tint).frame(width: size.u, height: size.u).background(fill, in: .circle)
        .contentShape(.circle.inset(by: -2))
    }
    .buttonStyle(Press())
    .accessibilityLabel(label)
  }
}

struct StepButton: View {
  let glyph: Glyph
  let label: String
  var size: Double = 52
  var onSky = true
  var action: () -> Void
  var body: some View {
    Round(glyph, label, fill: onSky ? .white.opacity(0.16) : .white, tint: onSky ? .white : .ink, size: size) {
      Haptic.tick()
      action()
    }
    .buttonRepeatBehavior(.enabled)
  }
}

struct MinuteStepper: View {
  let value: Int
  var range = 5...480
  var onChange: (Int) -> Void
  var body: some View {
    HStack(spacing: 8.u) {
      StepButton(glyph: .minus, label: "5 minutes less", size: 48, onSky: false) { set(value - 5) }.disabled(value <= range.lowerBound)
      Text("\(value)").type(.medium, 20, 26).frame(minWidth: 24.u).accessibilityLabel("\(value) minutes")
      StepButton(glyph: .plus, label: "5 minutes more", size: 48, onSky: false) { set(value + 5) }.disabled(value >= range.upperBound)
    }
  }
  private func set(_ next: Int) {
    let next = min(range.upperBound, max(range.lowerBound, next))
    onChange(next)
    announce("\(next) minutes")
  }
}

/// The design's switch, drawn.
struct Toggled: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button {
      Haptic.tick()
      configuration.isOn.toggle()
    } label: {
      Knob(on: configuration.isOn).padding(8.u).contentShape(.rect)
    }
    .buttonStyle(.plain)
    .padding(-8.u)
    .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
  }
}
struct Knob: View {
  let on: Bool
  var body: some View {
    Capsule().fill(on ? Color.brand : Color(0x8A93A3)).frame(width: 54.u, height: 32.u)
      .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).padding(4.u) }
      .animation(.easeOut(duration: 0.15), value: on)
  }
}

/// A pill to choose. `many` where several can be chosen.
struct Choice: View {
  let label: String
  let selected: Bool
  var picture: Picture?
  /// White outline version for dark skies
  var onSky = false
  var many = false
  /// Shares its row evenly
  var wide = false
  var action: () -> Void

  var body: some View {
    Button {
      Haptic.tick()
      action()
    } label: {
      HStack(spacing: 10.u) {
        if let picture {
          AppIcon(picture, size: 40, fill: selected ? .white : .mist, tint: selected ? .brand : .slate)
        }
        Text(label).type(.serif, onSky ? 17 : 18).foregroundStyle(onSky && !selected ? .white : .ink)
          .lineLimit(wide ? 1 : nil).minimumScaleFactor(0.7)
      }
      .padding(.leading, wide ? 4.u : picture == nil ? 20.u : 6.u).padding(.trailing, wide ? 4.u : 20.u).padding(.vertical, 6.u)
      .frame(maxWidth: wide ? .infinity : nil, minHeight: onSky ? 50.u : picture == nil ? 52.u : 54.u)
      .background {
        if onSky {
          Capsule().fill(.white.opacity(selected ? 1 : 0.08))
          if !selected { Capsule().dashed(.white.opacity(0.65)).padding(0.75) }
        } else {
          Capsule().fill(selected ? Color.chosen : .white)
          Capsule().dashed(selected ? .brand : .edge).padding(0.75)
        }
      }
      .contentShape(.capsule)
    }
    .buttonStyle(Press())
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct Field: View {
  let label: String
  @Binding var text: String
  var hint = ""
  var limit: Int
  var face = Face.sans
  var size: Double = 17
  var fill = Color.mist
  var center = false
  var height: Double = 58
  var body: some View {
    TextField("", text: $text, prompt: Text(hint).foregroundStyle(Color.slate))
      .type(face, size)
      .foregroundStyle(Color.ink).tint(.brand)
      .multilineTextAlignment(center ? .center : .leading)
      .padding(.horizontal, center ? 8.u : 20.u)
      .frame(minHeight: height.u)
      .background(fill, in: .capsule)
      .accessibilityLabel(label)
      .onChange(of: text) { if text.count > limit { text = String(text.prefix(limit)) } }
  }
}

/// Lays its views in rows, starting a new one when the next does not fit.
struct Flow: Layout {
  var gap: CGFloat
  var center = false

  private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(views: [(Int, CGSize)], width: CGFloat, height: CGFloat)] {
    var rows: [(views: [(Int, CGSize)], width: CGFloat, height: CGFloat)] = []
    for i in subviews.indices {
      let size = subviews[i].sizeThatFits(ProposedViewSize(width: width, height: nil))
      if let last = rows.last, last.width + gap + size.width <= width {
        rows[rows.count - 1].views.append((i, size))
        rows[rows.count - 1].width += gap + size.width
        rows[rows.count - 1].height = max(last.height, size.height)
      } else {
        rows.append(([(i, size)], size.width, size.height))
      }
    }
    return rows
  }
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = rows(proposal.width ?? .infinity, subviews)
    let height = rows.map(\.height).reduce(0, +) + gap * CGFloat(max(0, rows.count - 1))
    return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY
    for row in rows(bounds.width, subviews) {
      var x = bounds.minX + (center ? (bounds.width - row.width) / 2 : 0)
      for (i, size) in row.views {
        subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
        x += size.width + gap
      }
      y += row.height + gap
    }
  }
}
