import FamilyControls
import HaggleCore
import ManagedSettings
import SwiftUI

// MARK: Frames

/// A whole screen: a sky, content that scrolls when it has to and fills the height when not, and a footer
/// that stays in view above the keyboard. `top` and `bottom` are measured from the edges of the phone.
struct Screen<Content: View, Footer: View>: View {
  var sky: SkyName
  var top: Double
  var bottom: Double
  @ViewBuilder var content: Content
  @ViewBuilder var footer: Footer
  @Environment(\.bars) private var bars

  init(
    _ sky: SkyName = .white, top: Double = 0, bottom: Double = 0, @ViewBuilder content: () -> Content,
    @ViewBuilder footer: () -> Footer = { EmptyView() }
  ) {
    (self.sky, self.top, self.bottom) = (sky, top, bottom)
    (self.content, self.footer) = (content(), footer())
  }

  var body: some View {
    let under = bottom == 0 ? 0 : clear(bottom, bars, 2)
    let hasFooter = Footer.self != EmptyView.self
    VStack(spacing: 0) {
      GeometryReader { room in
        ScrollView {
          VStack(spacing: 0) { content }
            .padding(.top, top == 0 ? 0 : max(top.u, bars.top + 10))
            .padding(.bottom, hasFooter ? 0 : under)
            .frame(maxWidth: .infinity, minHeight: room.size.height, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
      }
      if hasFooter { footer.padding(.bottom, under) }
    }
    .ignoresSafeArea(.container)
    .background { Sky(sky) }
    .foregroundStyle(Color.ink)
  }
}

/// The white panel at the bottom of a screen.
struct Sheet<Content: View>: View {
  var gap: Double = 9
  var side: Double = 18
  var top: Double = 22
  var bottom: Double = 30
  /// Takes the height that is left
  var fills = false
  @ViewBuilder var content: Content
  @Environment(\.bars) private var bars

  var body: some View {
    VStack(spacing: gap.u) { content }
      .padding(.horizontal, side.u).padding(.top, top.u).padding(.bottom, clear(bottom, bars, 8))
      .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: .top)
      .background {
        // Further down than the screen, for when it is pulled up
        UnevenRoundedRectangle(topLeadingRadius: 34.u, topTrailingRadius: 34.u).fill(.white).padding(.bottom, -700)
      }
  }
}

/// Back button and centred title.
struct Header<Right: View>: View {
  @Environment(Model.self) private var model
  var title: String?
  var onSky = false
  var fill: Color?
  /// "n of 5"
  var step: Int?
  var back: (() -> Void)?
  @ViewBuilder var right: Right

  init(
    _ title: String? = nil, onSky: Bool = false, fill: Color? = nil, step: Int? = nil, back: (() -> Void)? = nil,
    @ViewBuilder right: () -> Right = { Color.clear.frame(width: 48.u, height: 48.u) }
  ) { (self.title, self.onSky, self.fill, self.step, self.back, self.right) = (title, onSky, fill, step, back, right()) }

  var body: some View {
    HStack(spacing: 12.u) {
      Round(.back, "Back", fill: fill ?? (onSky ? .white.opacity(0.16) : .mist), tint: onSky ? .white : .ink) {
        if let back { back() } else { model.back() }
      }
      if let title {
        Text(title).type(.medium, 18, 22).multilineTextAlignment(.center).frame(maxWidth: .infinity)
          .accessibilityAddTraits(.isHeader)
        right
      } else {
        Spacer()
        if let step { Text("\(step) of 5").type(.sans, 15, 20).foregroundStyle(onSky ? .white : .slate) }
      }
    }
    .foregroundStyle(onSky ? .white : .ink)
    .padding(.horizontal, 20.u)
  }
}

struct LoadFailed: View {
  @Environment(Model.self) private var model
  var body: some View {
    VStack(spacing: 12.u) {
      Text("That could not be loaded.").type().foregroundStyle(Color.slate)
      Pill("Try again", .dashed) { Task { try? await model.refresh() } }
    }
    .padding(24.u).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white).foregroundStyle(Color.ink)
  }
}

/// Draws its content again every second, and lets the screen move on when its time is over.
struct Clocked<Content: View>: View {
  @Environment(Model.self) private var model
  @State private var now = nowMs()
  @ViewBuilder var content: (Int) -> Content
  var body: some View {
    content(now).task {
      while !Task.isCancelled {
        now = nowMs()
        model.settle()
        try? await Task.sleep(for: .milliseconds(1000 - now % 1000 + 5))
      }
    }
  }
}

// MARK: Apps

/// A drawing, or an app's own icon, which only iOS may draw.
enum Picture: Equatable {
  case glyph(Glyph)
  case app(String)
}

/// The tokens iOS gave for each app, by bundle id.
@MainActor enum AppIcons { static var tokens: [String: ApplicationToken] = [:] }

struct AppIcon: View {
  let picture: Picture
  var size: Double = 44
  var fill = Color.white
  var tint = Color.brand
  init(_ picture: Picture, size: Double = 44, fill: Color = .white, tint: Color = .brand) {
    (self.picture, self.size, self.fill, self.tint) = (picture, size, fill, tint)
  }
  var body: some View {
    Circle().fill(fill).frame(width: size.u, height: size.u)
      .overlay {
        switch picture {
        case .glyph(let glyph): Icon(glyph, size / 2).foregroundStyle(tint)
        case .app(let id):
          if let token = AppIcons.tokens[id] {
            Label(token).labelStyle(.iconOnly).scaleEffect((size * 0.64).u / 24)
          } else {
            Icon(.grid, size / 2).foregroundStyle(tint)
          }
        }
      }
      .accessibilityHidden(true)
  }
}

/// Overlapping app icons with a line beside them.
struct AppsCard: View {
  let apps: [AppState]
  let text: String
  var action: (() -> Void)?
  var body: some View {
    let card = HStack(spacing: 14.u) {
      if !apps.isEmpty {
        HStack(spacing: -10.u) {
          ForEach(apps.prefix(3), id: \.packageName) { app in
            AppIcon(.app(app.packageName)).padding(2.u).background(Color(0x3F7BD2), in: .circle)
          }
        }
      }
      Text(text).type(.serif, 17, 22).frame(maxWidth: .infinity, alignment: .leading)
    }
    .foregroundStyle(Color.ink)
    .padding(.horizontal, 18.u).padding(.vertical, 14.u).frame(minHeight: 60.u)
    .background(.white.opacity(0.92), in: .rect(cornerRadius: 28.u))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(([text] + apps.map(\.label)).joined(separator: ", "))
    Group {
      if let action { Button(action: action) { card }.buttonStyle(Press(scale: 0.98)) } else { card }
    }
    .padding(.horizontal, 20.u)
  }
}

// MARK: Rows

struct SettingRow<Trailing: View>: View {
  let title: String
  var detail: String?
  var picture: Picture?
  var spoken: String?
  var action: (() -> Void)?
  @ViewBuilder var trailing: Trailing
  init(
    _ title: String, _ detail: String? = nil, picture: Picture? = nil, spoken: String? = nil, action: (() -> Void)? = nil,
    @ViewBuilder trailing: () -> Trailing = { EmptyView() }
  ) {
    (self.title, self.detail, self.picture, self.spoken, self.action) = (title, detail, picture, spoken, action)
    self.trailing = trailing()
  }

  var body: some View {
    let words = spoken ?? [title, detail].compactMap { $0 }.joined(separator: ", ")
    let row = HStack(spacing: 14.u) {
      if let picture { AppIcon(picture) }
      VStack(alignment: .leading, spacing: 1.u) {
        Text(title).type(.serif, 18, 23.4)
        if let detail { Text(detail).type(.sans, 15, 19.5).foregroundStyle(Color.slate) }
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      trailing
    }
    .foregroundStyle(Color.ink)
    .padding(.horizontal, 16.u).padding(.vertical, 11.u).frame(minHeight: 72.u)
    .background(Color.mist, in: .rect(cornerRadius: 22.u))
    if let action {
      Button(action: action) { row }.buttonStyle(Press(scale: 0.98)).accessibilityLabel(words)
    } else if spoken != nil {
      row.accessibilityElement(children: .ignore).accessibilityLabel(words)
    } else {
      row
    }
  }
}

/// The whole row is one switch.
struct SwitchRow: View {
  let title: String
  let detail: String
  var picture: Picture?
  let isOn: Bool
  let onChange: (Bool) -> Void
  init(_ title: String, _ detail: String, picture: Picture? = nil, isOn: Bool, onChange: @escaping (Bool) -> Void) {
    (self.title, self.detail, self.picture, self.isOn, self.onChange) = (title, detail, picture, isOn, onChange)
  }
  var body: some View {
    SettingRow(title, detail, picture: picture, action: {
      Haptic.tick()
      onChange(!isOn)
    }) { Knob(on: isOn) }
    .accessibilityRepresentation {
      Toggle("\(title), \(detail)", isOn: Binding(get: { isOn }, set: onChange))
    }
  }
}

struct AppRow: View {
  let id: String
  let name: String
  let detail: String
  /// Share of the limit left. The ring is orange at a fifth or less.
  let remaining: Double
  let action: () -> Void
  var body: some View {
    SettingRow(name, detail, picture: .app(id), action: action) {
      ZStack {
        Circle().stroke(Color(0xD3D9E2), lineWidth: 3.u)
        if remaining > 0 {
          Circle().trim(from: 0, to: min(1, remaining))
            .stroke(remaining <= 0.2 ? Color.warning : .brand, style: StrokeStyle(lineWidth: 3.u, lineCap: .round))
            .rotationEffect(.degrees(-90))
        }
      }
      .frame(width: 34.u, height: 34.u).padding(3.u)
    }
  }
}

enum Tag: String {
  case deal = "Deal", left = "Left it", urgent = "Urgent", later = "Not now"
  init(_ kind: AskKind) {
    self = switch kind { case .deal: .deal; case .left: .left; case .urgent: .urgent; case .notnow: .later }
  }
  var color: Color {
    switch self { case .deal: Color(0xD8E8FC); case .left: Color(0xCFF7E4); case .urgent: Color(0xFCE6D8); case .later: Color(0xE4DEF7) }
  }
}
struct TagView: View {
  let tag: Tag
  var label: String?
  var body: some View {
    Text(label ?? tag.rawValue).type(.serif, 15).padding(.horizontal, 13.u).padding(.vertical, 7.u)
      .background(tag.color, in: .rect(cornerRadius: 16.u)).fixedSize()
  }
}

struct DashedLine: View {
  var color = Color.edge
  var dash: [CGFloat] = [4.5, 3]
  var body: some View {
    Path { $0.move(to: CGPoint(x: 0, y: 0.75)); $0.addLine(to: CGPoint(x: 2000, y: 0.75)) }
      .stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: dash)).frame(height: 1.5).clipped().accessibilityHidden(true)
  }
}

struct FactRow: View {
  let label: String
  let value: String
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12.u) {
        Text(label).type(.sans, 16, 21).foregroundStyle(Color.slate)
        Spacer()
        Text(value).type(.serif, 18, 23).multilineTextAlignment(.trailing)
      }
      .frame(minHeight: 54.u)
      DashedLine()
    }
    .accessibilityElement(children: .combine)
  }
}

struct DayDots: View {
  let now: Int
  var body: some View {
    let today = (localTime(now).weekday + 6) % 7
    HStack(spacing: 0) {
      ForEach(0..<7, id: \.self) { i in
        if i > 0 { Spacer(minLength: 0) }
        Text(String("MTWTFSS".dropFirst(i).prefix(1))).type(i == today ? .medium : .sans, 15).capped()
          .foregroundStyle(i == today ? Color.ink : .white)
          .frame(width: 36.u, height: 36.u)
          .background {
            if i <= today { Circle().fill(.white.opacity(i == today ? 1 : 0.16)) } else {
              Circle().dashed(.white.opacity(0.55)).padding(0.75)
            }
          }
      }
    }
    .accessibilityElement(children: .ignore).accessibilityLabel("Today is \(weekday(now))")
  }
}

struct TabBar: View {
  @Environment(Model.self) private var model
  @Environment(\.bars) private var bars
  let current: Tab
  private static let looks: [(Tab, String, Glyph)] = [
    (.today, "Today", .sun), (.focus, "Focus", .timer), (.sol, "Sol", .bubble), (.week, "Week", .bars),
  ]
  var body: some View {
    HStack(spacing: 0) {
      ForEach(Self.looks, id: \.0) { tab, label, glyph in
        let on = tab == current
        Button { model.pick(tab) } label: {
          VStack(spacing: 3.u) {
            Icon(glyph, 23)
            Text(label).type(on ? .medium : .sans, 13, 17.3).capped()
          }
          .foregroundStyle(on ? .white : Color(0xA9AFBA))
          .frame(maxWidth: .infinity, minHeight: 60.u).contentShape(.rect)
        }
        .buttonStyle(Press(scale: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
      }
    }
    .padding(.horizontal, 10.u).frame(minHeight: 70.u)
    .background(Color.ink, in: .rect(cornerRadius: 35.u))
    .padding(.horizontal, 16.u).padding(.bottom, max(22.u, bars.bottom + 4))
    .accessibilityElement(children: .contain).accessibilityAddTraits(.isTabBar)
  }
}
/// Room for the floating menu under a page.
let underMenu: Double = 108
/// Room at the bottom of a page: past the menu when it asks for that, or else past iOS's own bar.
@MainActor private func clear(_ bottom: Double, _ bars: EdgeInsets, _ gap: Double) -> CGFloat {
  max(bottom.u, bottom < underMenu ? bars.bottom + gap : bars.bottom + 4 + (bottom - 26).u)
}

// MARK: You

struct Avatar: View {
  let name: String
  let size: Double
  var body: some View {
    let face = beam(name.isEmpty ? "Haggle" : name)
    Canvas { context, box in
      context.scaleBy(x: box.width / 36, y: box.height / 36)
      let all = CGRect(x: 0, y: 0, width: 36, height: 36)
      context.fill(Path(all), with: .color(Color(web: face.back)))
      func moved(_ m: Beam.Move) -> GraphicsContext {
        var c = context
        c.translateBy(x: m.x, y: m.y)
        c.translateBy(x: 18, y: 18)
        c.rotate(by: .degrees(m.degrees))
        c.translateBy(x: -18, y: -18)
        c.scaleBy(x: m.scale, y: m.scale)
        return c
      }
      moved(face.bodyMove).fill(
        Path(roundedRect: all, cornerRadius: min(18, face.bodyRadius), style: .circular), with: .color(Color(web: face.body)))
      let front = moved(face.faceMove)
      if face.open {
        front.stroke(svgPath("M15 \(face.mouth)c2 1 4 1 6 0"), with: .color(.black), style: StrokeStyle(lineWidth: 1, lineCap: .round))
      } else {
        front.fill(svgPath("M13 \(face.mouth)a1 0.75 0 0 0 10 0"), with: .color(.black))
      }
      for x in face.eyes {
        front.fill(Path(roundedRect: CGRect(x: Double(x), y: 14, width: 1.5, height: 2), cornerRadius: 0.75), with: .color(.black))
      }
    }
    .frame(width: size.u, height: size.u).clipShape(.circle).accessibilityHidden(true)
  }
}

/// The face and the name beside it, saved while typing.
struct NameField: View {
  @Environment(Model.self) private var model
  @State private var name = ""
  var body: some View {
    HStack(spacing: 14.u) {
      Avatar(name: name.trimmed, size: 58)
      Field(label: "Your name", text: $name, hint: "Your name", limit: 24, face: .serif, size: 19)
        .textInputAutocapitalization(.words).textContentType(.givenName).submitLabel(.done)
    }
    .onAppear { name = model.settings.name }
    .onChange(of: name) { if name.trimmed != model.settings.name { model.save { store, _ in try store.saveSettings { $0.name = name.trimmed } } } }
  }
}

// MARK: Sol

struct Bubble: View {
  let from: SolRequest.Turn.Side
  let text: String
  var body: some View {
    if from == .sol {
      Text(text).type(.serif, 20, 27).frame(maxWidth: 310.u, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityLabel("Sol: \(text)")
    } else {
      Text(text).type(.sans, 17, 23).foregroundStyle(.white).padding(.horizontal, 18.u).padding(.vertical, 13.u)
        .background(
          Color.ink,
          in: UnevenRoundedRectangle(
            topLeadingRadius: 24.u, bottomLeadingRadius: 24.u, bottomTrailingRadius: 6.u, topTrailingRadius: 24.u))
        .frame(maxWidth: 270.u, alignment: .trailing).frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel("You: \(text)")
    }
  }
}

let manners: [(Manner, String)] = [(.warm, "Warm"), (.straight, "Straight"), (.playful, "Playful")]
let levels = ["Very easy", "Easy", "Fair", "Firm", "Very firm"]

/// The manner pills and the firmness slider, saved as they change.
struct SolStyle: View {
  @Environment(Model.self) private var model
  var body: some View {
    let settings = model.settings
    VStack(spacing: 22.u) {
      HStack(spacing: 8.u) {
        ForEach(manners, id: \.0) { value, label in
          Choice(label: label, selected: settings.manner == value, wide: true) {
            model.save { store, _ in try store.saveSettings { $0.manner = value } }
          }
        }
      }
      FirmScale(value: settings.firmness) { value in model.save { store, _ in try store.saveSettings { $0.firmness = value } } }
    }
  }
}

struct FirmScale: View {
  let value: Int
  let onChange: (Int) -> Void
  var body: some View {
    let level = levels[min(5, max(1, value)) - 1]
    VStack(spacing: 4.u) {
      HStack(alignment: .firstTextBaseline) {
        Text("How firm?").type(.medium, 17, 22)
        Spacer()
        Text(level).type(.serif, 19, 25)
      }
      GeometryReader { room in
        let (thumb, width) = (36.u, room.size.width)
        ZStack(alignment: .leading) {
          Capsule().fill(Color.chosen).frame(height: 8.u)
          Circle().fill(Color.ink).frame(width: thumb).offset(x: Double(value - 1) / 4 * (width - thumb))
            .animation(.easeOut(duration: 0.12), value: value)
        }
        .frame(maxHeight: .infinity).contentShape(.rect)
        .gesture(
          DragGesture(minimumDistance: 0).onChanged { touch in
            set(1 + Int(((touch.location.x - thumb / 2) / (width - thumb) * 4).rounded()))
          })
      }
      .frame(height: 48.u)
    }
    .accessibilityElement(children: .ignore).accessibilityLabel("How firm").accessibilityValue("\(level), \(value) of 5")
    .accessibilityAdjustableAction { set(value + ($0 == .increment ? 1 : -1)) }
  }
  private func set(_ next: Int) {
    let next = min(5, max(1, next))
    guard next != value else { return }
    Haptic.tick()
    onChange(next)
  }
}

/// Never mind, who you are talking to, and the urgent way in.
struct SolHeader: View {
  let subtitle: String
  let onClose: () -> Void
  var onUrgent: (() -> Void)?
  var body: some View {
    HStack(spacing: 12.u) {
      Round(.cross, "Never mind, leave it", fill: .white, action: onClose)
      VStack(spacing: 0) {
        Text("Sol").type(.medium, 18, 23)
        Text(subtitle).type(.sans, 14, 18).foregroundStyle(Color.slate)
      }
      .multilineTextAlignment(.center).frame(maxWidth: .infinity)
      .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
      if let onUrgent { Round(.key, "Open now, it’s urgent", fill: .white, action: onUrgent) } else {
        Color.clear.frame(width: 48.u, height: 48.u)
      }
    }
    .padding(.horizontal, 20.u)
  }
}

struct Composer: View {
  @Binding var text: String
  let hint: String
  var busy = false
  var typing: FocusState<Bool>.Binding
  let onSend: () -> Void
  var body: some View {
    HStack(spacing: 8.u) {
      TextField("", text: $text, prompt: Text(hint).foregroundStyle(Color.slate)).type(.sans, 17).tint(.brand)
        .focused(typing).submitLabel(.send).onSubmit(send)
        .onChange(of: text) { if text.count > 500 { text = String(text.prefix(500)) } }
        .frame(minHeight: 48.u).accessibilityLabel("Message to Sol")
      Round(.up, "Send", fill: .ink, tint: .white, action: send).disabled(busy)
    }
    .padding(.leading, 20.u).padding([.vertical, .trailing], 5.u)
    .background(Color.mist, in: .rect(cornerRadius: 30.u)).padding(.horizontal, 16.u)
  }
  private func send() { if !busy { onSend() } }
}

/// The white card with the glow: an offer from Sol, or the fixed deal when offline.
struct OfferCard<Cost: View>: View {
  let minutes: Int
  var sign = ""
  var unit: String?
  var color = Color(0x2F68DC)
  var size: Double = 60
  var shadow = Color(0x2560BD, 0.18)
  var busy = false
  /// One line instead of the glow, while the keyboard takes the room
  var compact = false
  let decline: (String, () -> Void)
  let accept: (String, () -> Void)
  @ViewBuilder var cost: Cost

  var body: some View {
    let under = unit ?? minutesWord(minutes)
    VStack(spacing: 0) {
      if compact {
        Text("\(sign)\(minutes) \(under)").type(.number, 28, 34).frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 4.u).padding(.top, 10.u).padding(.bottom, 8.u)
      } else {
        Orb(size: 196, color: color) {
          VStack(spacing: 0) {
            Text("\(sign)\(minutes)").type(.number, size, size * 0.95, tracking: size * -0.03)
              .offset(y: (size * -0.12).u)
            Text(under).type(.serif, 16, 21)
          }
        }
      }
      HStack(alignment: .center, spacing: 12.u) { cost }.padding(.horizontal, 4.u).padding(.bottom, 16.u)
      HStack(spacing: 10.u) {
        Pill(decline.0, .dashed, action: decline.1)
        Pill(accept.0, action: accept.1).disabled(busy)
      }
    }
    .padding(.horizontal, 18.u).padding(.top, 8.u).padding(.bottom, 18.u)
    .background { RoundedRectangle(cornerRadius: 32.u).fill(.white).shadow(color: shadow, radius: 22.u, y: 14.u) }
    .padding(.horizontal, 16.u)
  }
}
struct Cost: View {
  let label: String
  let value: String
  var trailing = false
  var body: some View {
    VStack(alignment: trailing ? .trailing : .leading, spacing: 1.u) {
      Text(label).type(.sans, 15, 20).foregroundStyle(Color.slate)
      Text(value).type(.serif, 18, 23)
    }
    .multilineTextAlignment(trailing ? .trailing : .leading)
    .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading).accessibilityElement(children: .combine)
  }
}

let helpLine = "If you are in danger now, call your local emergency number."

/// Where to turn in danger: in India the numbers, elsewhere the plain line only.
struct HelpPanel<Content: View>: View {
  @ViewBuilder var content: Content
  @Environment(\.openURL) private var openURL
  init(@ViewBuilder content: () -> Content = { EmptyView() }) { self.content = content() }
  var body: some View {
    VStack(alignment: .leading, spacing: 12.u) {
      Text(helpLine).type(.sans, 17, 22)
      ForEach(localHelp(TimeZone.current.identifier), id: \.number) { help in
        // iOS asks before it calls: the person makes the call
        Pill("\(help.name), \(help.number)", .dashed) { if let url = URL(string: "tel:\(help.number)") { openURL(url) } }
      }
      content
    }
    .padding(18.u).background(Color.mist, in: .rect(cornerRadius: 32.u)).padding(.horizontal, 16.u)
  }
}

struct HelpLink: View {
  @Environment(Model.self) private var model
  var body: some View {
    Button { model.push(.help) } label: {
      Text("In danger? Get help").type(.medium, 15).foregroundStyle(Color.slate).frame(minHeight: 48.u).padding(.horizontal, 20.u)
        .contentShape(.rect)
    }
    .buttonStyle(Press())
  }
}

struct UrgentLink: View {
  @Environment(Model.self) private var model
  let id: String
  var body: some View {
    Button { model.push(.urgent(id)) } label: {
      HStack(spacing: 10.u) {
        Icon(.key, 20)
        Text("It’s urgent, open now").type(.medium, 17)
      }
      .foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 48.u).contentShape(.rect)
    }
    .buttonStyle(Press())
  }
}
