import HaggleCore
import SwiftUI

// The Sol tab, app details, settings and the pages behind it.

struct SolScreen: View {
  @Environment(Model.self) private var model
  var body: some View {
    let settings = model.settings
    let notes = model.read { store, _ in try store.notes().count } ?? 0
    let hour = localTime(nowMs()).minute / 60
    let greeting = withName(hour < 12 ? "Morning" : hour < 18 ? "Afternoon" : "Evening", settings.name)
    Screen(.sol, top: 60, bottom: underMenu + 14) {
      Spacer(minLength: 0)
      Orb(size: 300, breathe: true) { Text("Sol").type(.sans, 50, 65, tracking: -1.5) }
      Text(
        settings.solOn
          ? "“\(greeting). What are we saving time for?”" : "Sol is off. Asking gets you the fixed deal: 5 minutes now for 5 off tomorrow."
      ).type(.serif, 24, 32).multilineTextAlignment(.center).padding(.horizontal, 40.u)
      Spacer(minLength: 24.u)
      VStack(spacing: 0) {
        link("How Sol talks", "\(manners.first { $0.0 == settings.manner }?.1 ?? ""), \(levels[settings.firmness - 1].lowercased())", .solStyle)
        link("What Sol remembers", notes == 0 ? "Nothing yet" : "\(notes) \(notes == 1 ? "note" : "notes")", .memory)
        // A practice chat sends what is typed, which Sol off promises not to do
        if settings.solOn { link("Practise a chat", "Doesn’t count", .chat(practice)) }
      }
      .padding(.horizontal, 24.u)
    }
  }
  private func link(_ label: String, _ value: String, _ route: Route) -> some View {
    Button { model.push(route) } label: {
      VStack(spacing: 0) {
        HStack(spacing: 8.u) {
          Text(label).type(.serif, 19, 25).frame(maxWidth: .infinity, alignment: .leading)
          Text(value).type(.sans, 16, 21).foregroundStyle(Color.slate)
          Icon(.next, 18).foregroundStyle(Color.slate)
        }
        .frame(minHeight: 60.u)
        DashedLine()
      }
      .foregroundStyle(Color.ink).contentShape(.rect)
    }
    .buttonStyle(Press(scale: 1)).accessibilityLabel("\(label), \(value)")
  }
}

struct AppDetail: View {
  @Environment(Model.self) private var model
  let id: String
  /// What was just tapped: the circle shows the new limit for a moment, then today again
  @State private var draft: Int?

  var body: some View {
    if let page = model.read({ try AppPage(id, $0, $1) }) ?? nil {
      let set = draft ?? page.set
      // Only a raise waits
      let pending = page.raiseTomorrow && (set ?? 0) > page.limit
      Screen(page.sky, top: 66) {
        Header(page.name, onSky: true)
        Group {
          if let draft {
            Dial(progress: limitArc(draft), size: 210, label: pending ? "From tomorrow" : "Each day", labelSize: 16, value: String(draft), caption: "minutes", valueSize: 72, bounce: true)
          } else {
            Dial(progress: page.dial.progress, size: 210, color: page.dial.progress <= 0.2 ? Color(0xFFD0A6) : .mint, label: page.dial.label, labelSize: 16, value: page.dial.value, caption: page.dial.caption, valueSize: 72)
          }
        }
        .padding(.top, 14.u).padding(.bottom, 26.u)
        Sheet(side: 20, top: 26, bottom: 18, fills: true) {
          SettingRow("Daily limit", line(page, set, pending), action: nil) {
            MinuteStepper(value: set ?? page.limit) { minutes in
              if model.change({ store, now in try store.setLimit(id, minutes, now) }) { draft = minutes }
            }
          }
          SettingRow("Block hours", page.hours, action: { model.push(.hours) })
          SwitchRow("Warn me", "5 minutes before it closes", isOn: page.warn) { on in model.change { store, _ in try store.setWarn(id, on) } }
          Spacer(minLength: 0)
          Pill("\(page.set == nil ? "Keep" : "Stop") limiting \(page.name)", .quiet) {
            model.change { store, now in
              if page.set == nil { try store.setLimit(id, page.limit, now) } else { try store.removeApp(id, now) }
            }
            draft = nil
          }
        }
      }
      .task(id: draft) {
        guard draft != nil else { return }
        try? await Task.sleep(for: .seconds(3))
        if !Task.isCancelled { draft = nil }
      }
    } else {
      // Not limited any more
      Color.white.ignoresSafeArea().onAppear { model.back() }
    }
  }

  private func line(_ page: AppPage, _ set: Int?, _ pending: Bool) -> String {
    guard let set else { return page.note }
    let next = max(0, set + page.shift)
    if page.sold { return "Sold today, \(next) tomorrow" }
    // A lower limit counts today too; a raise waits
    return pending || next != set ? "\(page.today) today, \(next) tomorrow" : page.note
  }
}

struct AppPage {
  var name: String
  var sky: SkyName
  var dial: Today.Reading
  var limit: Int
  var set: Int?
  var today: Int
  /// What deals and a sale do to tomorrow's set limit
  var shift: Int
  var sold: Bool
  var note: String
  var raiseTomorrow: Bool
  var hours: String
  var warn: Bool

  init?(_ id: String, _ store: Store, _ now: Int) throws {
    guard let app = try store.apps(now).first(where: { $0.packageName == id }), let today = app.today, let limit = app.limit else { return nil }
    let extraLeft = minutesLeft(app.extraUntil, now)
    let left = extraLeft > 0 ? extraLeft : max(0, today - app.used)
    let rules = try store.hours()
    let open = openState(rules, now)
    let focus = try store.focus(now).flatMap { $0.running ? focusState($0.windows, now) : nil }
    // Same order as the rules: urgent beats everything, then focus, then block hours
    let closed = app.urgentUntil == nil && (focus?.phase == .round || !open.open)
    if let until = app.urgentUntil { dial = .init(label: "Urgent, open until", value: clockAt(until)) } else if app.sold != nil {
      dial = .init(label: "Sold today", value: "0", caption: "minutes left")
    } else if let focus, focus.phase == .round { dial = .init(label: "Closed for focus until", value: clockAt(focus.endsAt)) } else if !open.open {
      dial = open.opensAt.map { .init(label: "Closed until", value: clockAt($0), caption: "your block hours") }
        ?? .init(label: "Closed all week", value: "0", caption: "minutes open")
    } else {
      dial = .init(label: "Still open for", value: String(left), caption: extraLeft > 0 ? "extra minutes" : "of \(today) minutes")
    }
    dial.progress = closed || today == 0 ? 0 : Double(left) / Double(today)
    sky =
      focus?.phase == .break ? .garden : app.urgentUntil != nil ? .dusk : !open.open ? .night : app.extraUntil != nil ? .dusk : left == 0 ? .night : .day
    let settings = try store.settings()
    (name, self.limit, set, self.today, sold, warn) = (app.label, limit, app.set, today, app.sold != nil, app.warn)
    shift = app.set.map { (app.tomorrow ?? $0) - $0 } ?? 0
    raiseTomorrow = settings.raiseTomorrow
    note = app.set == nil ? "Ends tomorrow" : raiseTomorrow ? "Raises start tomorrow" : "Changes start now"
    hours = todayHours(rules, now)
  }
}

struct SettingsScreen: View {
  @Environment(Model.self) private var model
  @State private var export: URL?

  var body: some View {
    let settings = model.settings
    let allowed = model.permissions
    let missing = [allowed.screenTime, allowed.data, allowed.notifications].filter { !$0 }.count
    let broken = model.problem != nil || missing > 0
    Screen(top: 66, bottom: 28) {
      Header("Settings")
      VStack(spacing: 9.u) {
        NameField().padding(.bottom, 12.u)
        if let (apps, hours) = model.read({ (try $0.apps($1).map(\.label).joined(separator: ", "), todayHours(try $0.hours(), $1)) }) {
          SettingRow("Limited apps", apps.isEmpty ? "None yet" : apps, picture: .glyph(.instagram), action: { model.home() })
          SettingRow("Block hours", hours, picture: .glyph(.sun), action: { model.push(.hours) })
          SwitchRow("Warnings", "5 minutes before", picture: .glyph(.timer), isOn: settings.warnings) { on in set { $0.warnings = on } }
          SwitchRow("Sol can make me offers", "Once a day for each app, two a day at most", picture: .glyph(.bubble), isOn: settings.offers) { on in
            set { $0.offers = on }
          }
          SwitchRow("Raise limits tomorrow", "Not in the middle of a scroll", picture: .glyph(.moon), isOn: settings.raiseTomorrow) { on in
            set { $0.raiseTomorrow = on }
          }
          SettingRow("What Sol can see", "And what stays here", picture: .glyph(.bubble), action: { model.push(.privacy) })
          SettingRow("Permissions", permissionLine(missing), picture: .glyph(.key), action: broken ? fix : nil) {
            if broken { TagView(tag: .urgent, label: "Fix") }
          }
        }
        SettingRow("Emergency help", "If you are in danger", picture: .glyph(.phone), action: { model.push(.help) })
      }
      .padding(.horizontal, 18.u).padding(.top, 24.u)
      Spacer(minLength: 16.u)
      Pill("Export or delete my data", .quiet, action: yourData).padding(.horizontal, 20.u)
    }
    .sheet(item: $export) { ShareSheet(url: $0).presentationDetents([.medium, .large]) }
  }

  private func set(_ edit: (inout Settings) -> Void) { model.change { store, _ in try store.saveSettings(edit) } }

  private func permissionLine(_ missing: Int) -> String {
    if missing > 1 { return "\(missing == 2 ? "Two" : "Three") need you" }
    if missing == 1 { return "One needs you" }
    return model.problem != nil ? "Haggle was stopped" : "All set"
  }
  private func fix() {
    if model.problem != nil { model.push(.blockingOff) } else { Task { await model.allow(.notifications) } }
  }

  private func yourData() {
    model.notice = Notice(
      title: "Your data", text: "Export a copy, or delete everything Haggle has saved on this phone.",
      choices: [
        .init(title: "Export") {
          do {
            let file = FileManager.default.temporaryDirectory.appending(path: "haggle.json")
            try model.store.exportData().write(to: file, options: [.atomic, .completeFileProtection])
            export = file
          } catch {
            log(error)
            next(Notice(title: "That did not work", text: "Try again."))
          }
        },
        .init(title: "Delete", role: .destructive) {
          next(
            Notice(
              title: "Delete all your data?",
              text: "Limits, history, notes and settings are removed and your apps stop closing. This can’t be undone.",
              choices: [
                .init(title: "Delete everything", role: .destructive) { model.deleteEverything() }, .init(title: "Keep my data", role: .cancel),
              ]))
        }, .init(title: "Cancel", role: .cancel),
      ])
  }
  /// One question after another: the first has to be gone
  private func next(_ notice: Notice) {
    Task {
      try? await Task.sleep(for: .milliseconds(400))
      model.notice = notice
    }
  }
}
extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

struct ShareSheet: UIViewControllerRepresentable {
  let url: URL
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [url], applicationActivities: nil)
  }
  func updateUIViewController(_: UIActivityViewController, context: Context) {}
}

struct Hours: View {
  /// A rule with its times as typed
  struct Draft: Equatable, Identifiable {
    var id = UUID()
    var rule: HoursRule
    var from: String
    var to: String
    init(_ rule: HoursRule) { (self.rule, from, to) = (rule, clockText(rule.start), clockText(rule.end)) }
    var problem: String? {
      if rule.name.trimmed.isEmpty { return "Give these hours a name." }
      if rule.days == 0 { return "Pick at least one day." }
      guard let start = parseTime(from), let end = parseTime(to) else { return "Use a time like 8:00 or 22:30." }
      return start == end ? "Start and end can’t be the same." : nil
    }
    var saved: HoursRule {
      var out = rule
      out.name = rule.name.trimmed
      (out.start, out.end) = (parseTime(from) ?? 0, parseTime(to) ?? 0)
      return out
    }
  }
  // Monday first. The number is the bit in the rule's days, where Sunday is 0.
  private static let week = [(1, "Monday"), (2, "Tuesday"), (3, "Wednesday"), (4, "Thursday"), (5, "Friday"), (6, "Saturday"), (0, "Sunday")]

  @Environment(Model.self) private var model
  @State private var rules: [Draft] = []
  @State private var initial: [Draft] = []
  @State private var open: UUID?
  @State private var error = ""

  var body: some View {
    Screen(top: 66, bottom: 28) {
      Header("Block hours", back: leave) { Round(.plus, "Add hours", action: add) }
      VStack(alignment: .leading, spacing: 12.u) {
        Headline(lead: "Awake by day,", italic: "asleep by night", size: 38)
        Text("Your apps stay closed during these hours.").type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24.u).padding(.vertical, 26.u)
      VStack(spacing: 9.u) { ForEach($rules) { $draft in card($draft) } }.padding(.horizontal, 18.u)
      Spacer(minLength: 16.u)
      Pill("Save", action: save).padding(.horizontal, 20.u)
    }
    .onAppear {
      guard initial.isEmpty else { return }
      initial = (model.read { store, _ in try store.hours() } ?? []).map(Draft.init)
      rules = initial
    }
    .onChange(of: rules) {
      error = ""
      model.keepPage = rules != initial
    }
    .onDisappear { model.keepPage = false }
  }

  @ViewBuilder private func card(_ draft: Binding<Draft>) -> some View {
    let it = draft.wrappedValue
    let editing = open == it.id
    let days = it.rule.extra ? daysText(it.rule.days) : ""
    let span = "\(it.from) to \(it.to)\(days.isEmpty ? "" : ", \(days)")"
    VStack(spacing: 12.u) {
      HStack(spacing: 12.u) {
        if editing, it.rule.extra {
          Field(label: "Name", text: draft.rule.name, limit: 30, face: .serif, size: 19, fill: .white, height: 48)
            .overlay { Capsule().stroke(Color.brand, lineWidth: 1.5) }
        } else {
          Button { open = editing ? nil : it.id } label: {
            VStack(alignment: .leading, spacing: 1.u) {
              Text(it.rule.name).type(.serif, 19, 25)
              Text(span).type(.sans, 15, 20).foregroundStyle(Color.slate)
            }
            .foregroundStyle(Color.ink).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 48.u, alignment: .leading).contentShape(.rect)
          }
          .buttonStyle(Press(scale: 1)).accessibilityLabel("\(it.rule.name), \(span), edit")
        }
        Toggle(it.rule.name, isOn: draft.rule.enabled).toggleStyle(Toggled())
      }
      if editing { editor(draft) } else { DayBar(from: it.from, to: it.to).accessibilityLabel("Blocked \(span)") }
    }
    .padding(.horizontal, 18.u).padding(.top, 14.u).padding(.bottom, 16.u).background(Color.mist, in: .rect(cornerRadius: 26.u))
  }

  @ViewBuilder private func editor(_ draft: Binding<Draft>) -> some View {
    let it = draft.wrappedValue
    if it.rule.extra {
      HStack(spacing: 0) {
        ForEach(Self.week, id: \.0) { day, name in
          let on = it.rule.days & (1 << day) != 0
          Button {
            Haptic.tick()
            draft.wrappedValue.rule.days ^= 1 << day
          } label: {
            Text(name.prefix(1)).type(.sans, 16).foregroundStyle(on ? .white : .ink).capped().frame(width: 42.u, height: 42.u)
              .background {
                Circle().fill(on ? Color.ink : .white)
                if !on { Circle().dashed().padding(0.75) }
              }
              .frame(maxWidth: .infinity, minHeight: 48.u).contentShape(.rect)
          }
          .buttonStyle(Press()).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
        }
      }
      .padding(.horizontal, -4.u)
    }
    HStack(spacing: 10.u) {
      time("\(it.rule.name) from", draft.from)
      Text("to").type(.sans, 17).foregroundStyle(Color.slate)
      time("\(it.rule.name) to", draft.to)
      Spacer(minLength: 0)
      if it.rule.extra {
        Button {
          open = nil
          rules.removeAll { $0.id == it.id }
        } label: { Text("Remove").type(.medium, 16).foregroundStyle(Color.ink).frame(minHeight: 48.u).contentShape(.rect) }
        .buttonStyle(Press()).accessibilityLabel("Remove \(it.rule.name)")
      }
    }
    if !error.isEmpty { Text(error).type(.sans, 15, 20).foregroundStyle(Color.failure).frame(maxWidth: .infinity, alignment: .leading) }
  }
  private func time(_ label: String, _ text: Binding<String>) -> some View {
    Field(label: label, text: text, limit: 5, fill: .white, center: true, height: 48).keyboardType(.numbersAndPunctuation).frame(width: 96.u)
  }

  private func add() {
    let draft = Draft(HoursRule(name: "Custom hours", days: 0b0111110, start: 780, end: 840, enabled: true, extra: true))
    rules.append(draft)
    open = draft.id
  }
  private func leave() {
    if rules == initial { return model.back() }
    model.notice = Notice(
      title: "Discard your changes?", text: "The hours you edited are not saved.",
      choices: [.init(title: "Discard", role: .destructive) { model.back() }, .init(title: "Keep editing", role: .cancel)])
  }
  private func save() {
    if let bad = rules.first(where: { $0.problem != nil }), let problem = bad.problem {
      open = bad.id
      error = problem
      return announce(problem)
    }
    if model.change({ store, now in try store.saveHours(rules.map(\.saved), now) }) { model.back() }
  }
  private func daysText(_ days: Int) -> String {
    switch days {
    case 0b0111110: "work days"
    case 0b1000001: "weekends"
    case 0b1111111: "every day"
    default: Self.week.filter { days & (1 << $0.0) != 0 }.map { String($0.1.prefix(3)) }.joined(separator: ", ")
    }
  }
}

/// The day as a strip, with the blocked part dark on it.
private struct DayBar: View {
  let from: String
  let to: String
  var body: some View {
    let (start, end) = (parseTime(from), parseTime(to))
    // An end before the start runs past midnight: two pieces
    let pieces: [(Int, Int)] = if let start, let end { end > start ? [(start, end)] : [(start, 1440), (0, end)] } else { [] }
    Canvas { context, size in
      for (a, b) in pieces {
        let x = size.width * Double(a) / 1440
        context.fill(Path(CGRect(x: x, y: 0, width: size.width * Double(b - a) / 1440, height: size.height)), with: .color(Color(0x122456)))
      }
    }
    .background(Color(0xA9CBF5)).frame(height: 10.u).clipShape(.capsule).accessibilityElement()
  }
}

struct Memory: View {
  @Environment(Model.self) private var model
  @State private var draft: String?
  @FocusState private var typing: Bool
  private static let counts = ["", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]

  var body: some View {
    let notes = model.read { store, _ in try store.notes() } ?? []
    let count = notes.count
    Screen(top: 66, bottom: 28) {
      Header("What Sol remembers")
      VStack(alignment: .leading, spacing: 12.u) {
        Headline(
          lead: count == 0 ? "Nothing" : "\(Self.counts[safe: count] ?? "\(count)") \(count == 1 ? "thing" : "things")",
          italic: count == 0 ? "to remember yet" : "you’ve told Sol", size: 38)
        Text("Sol reads these each time you ask. Remove any you don’t want used.").type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24.u).padding(.top, 26.u).padding(.bottom, 28.u)
      VStack(spacing: 9.u) {
        ForEach(notes) { note in
          SettingRow(note.text, source(note, nowMs()), action: nil) {
            Round(.cross, "Forget: \(note.text)", fill: .white) { model.save { store, _ in try store.removeNote(note.id) } }
          }
        }
      }
      .padding(.horizontal, 18.u)
      VStack(spacing: 12.u) {
        if let text = draft {
          Field(label: "New note", text: Binding(get: { text }, set: { draft = $0 }), limit: 120).focused($typing).submitLabel(.done)
            .onSubmit(add).onAppear { typing = true }
          Pill("Save note", action: add)
        } else {
          Pill("Add a note", .dashed) { draft = "" }
        }
      }
      .padding(.horizontal, 18.u).padding(.top, 18.u)
      Spacer(minLength: 16.u)
      if count > 0 {
        Pill("Forget everything", .quiet) {
          model.notice = Notice(
            title: "Forget everything?", text: "All of Sol’s notes are removed, your goal included.",
            choices: [
              .init(title: "Forget", role: .destructive) { model.save { store, _ in try store.forgetNotes() } }, .init(title: "Cancel", role: .cancel),
            ])
        }
        .padding(.horizontal, 20.u)
      }
    }
  }
  private func add() {
    if let text = draft, !text.trimmed.isEmpty { model.save { store, now in try store.addNote(text, .you, now) } }
    draft = nil
  }
  private func source(_ note: Note, _ now: Int) -> String {
    if note.source == .goal { return "Your goal, from setup" }
    if note.source == .you { return "Added by you" }
    let (day, today) = (dayOf(note.at), dayOf(now))
    if day == today { return "From today’s chat" }
    if day == addDays(today, -1) { return "From yesterday’s chat" }
    return day > addDays(today, -7) ? "From \(weekday(note.at))’s chat" : "From a chat on \(dayMonth(note.at))"
  }
}

struct Privacy: View {
  @Environment(Model.self) private var model
  var body: some View {
    let on = model.settings.solOn
    Screen(top: 66, bottom: 28) {
      Header("What Sol can see")
      VStack(alignment: .leading, spacing: 12.u) {
        card(
          "Sent when you ask", .up, .deal,
          [
            "What you type", "The app you want and its limit", "The time of day", "Your name, goal and notes",
            "The app’s minutes left, when you haggle over selling them",
          ])
        card("Never leaves this phone", .moon, .left, ["Your screen time history", "Which other apps you have", "Anything inside your apps"])
        Text("Rather not send anything? Switch Sol off and use the fixed deal: 5 minutes now for 5 off tomorrow.").type(.sans, 17, 25)
          .foregroundStyle(Color.slate).padding(.horizontal, 6.u).padding(.top, 12.u)
      }
      .padding(.horizontal, 18.u).padding(.top, 26.u)
      Spacer(minLength: 16.u)
      // With Sol off, the blocker must stop sending offers too
      Pill(on ? "Switch Sol off" : "Switch Sol on", .dashed) { model.change { store, _ in try store.saveSettings { $0.solOn = !on } } }
        .padding(.horizontal, 20.u)
    }
  }
  private func card(_ title: String, _ glyph: Glyph, _ tag: Tag, _ lines: [String]) -> some View {
    VStack(alignment: .leading, spacing: 11.u) {
      Text(title).type(.medium, 20, 26).accessibilityAddTraits(.isHeader)
      ForEach(lines, id: \.self) { line in
        HStack(spacing: 10.u) {
          Icon(glyph, 20)
          Text(line).type(.serif, 17, 22).fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    .padding(.horizontal, 20.u).padding(.top, 20.u).padding(.bottom, 22.u).frame(maxWidth: .infinity, alignment: .leading)
    .background(tag.color, in: .rect(cornerRadius: 28.u))
  }
}

struct HowSolTalks: View {
  @Environment(Model.self) private var model
  /// Examples for easy, fair and firm. Never sent or charged.
  private static let samples: [Manner: [String]] = [
    .warm: ["Of course. Take 10, and 3 come off tomorrow.", "I can do 5. Is it worth 5 of tomorrow?", "You asked me to hold the line. Let’s leave it here today."],
    .straight: ["Fine. 10 now, 3 off tomorrow.", "5. It costs you 5 tomorrow.", "No. You set this limit."],
    .playful: ["Go on then. 10 for you, 3 for my collection.", "Ten? Cute. 5, and I keep 5 of tomorrow.", "Nice try. My pockets are staying shut."],
  ]
  var body: some View {
    let settings = model.settings
    Screen(.sol, top: 66, bottom: 40) {
      Header("How Sol talks", fill: .white)
      Spacer(minLength: 24.u)
      VStack(alignment: .leading, spacing: 22.u) {
        Bubble(from: .you, text: "10 more minutes?")
        Text(Self.samples[settings.manner]![settings.firmness < 3 ? 0 : settings.firmness == 3 ? 1 : 2]).type(.serif, 28, 36)
          .frame(minHeight: 108.u, alignment: .topLeading)
        Text("An example. Real offers depend on your day.").type(.sans, 15, 20).foregroundStyle(Color.slate)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24.u)
      Spacer(minLength: 24.u)
      SolStyle().padding(.horizontal, 20.u)
    }
  }
}

struct BlockingOff: View {
  @Environment(Model.self) private var model
  var body: some View {
    let stopped = model.problem == .stopped
    let data = model.problem == .data
    let steps =
      stopped ? ["Tap Start again", "Keep Haggle installed and allowed"]
      : data ? ["Open Settings", "Find Haggle under Screen Time access", "Allow app and website activity"]
      : ["Tap Allow again", "Choose Continue", "Confirm with Face ID or your passcode"]
    Screen(.dawn, top: 66, bottom: 28) {
      Header(fill: .white)
      Orb(size: 220, color: .peach) { Icon(.sun, 72, stroke: 1.2).foregroundStyle(Color.ink) }
      VStack(spacing: 14.u) {
        Headline(lead: "Your apps", italic: "aren’t closing")
        Text(
          stopped ? "iPhone stopped Haggle’s timers, so limits aren’t working right now."
            : data ? "iPhone no longer shares your app activity with Haggle, so limits aren’t working right now."
            : "Screen Time access for Haggle is switched off, so limits aren’t working right now."
        ).type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .multilineTextAlignment(.center).padding(.horizontal, 26.u).padding(.top, 4.u)
      VStack(alignment: .leading, spacing: 12.u) {
        ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
          HStack(spacing: 12.u) {
            Text("\(i + 1)").type(.sans, 17).frame(minWidth: 42.u, minHeight: 42.u).background { Circle().dashed().padding(0.75) }
            Text(step).type(.serif, 18, 23)
          }
          .accessibilityElement(children: .combine)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 30.u).padding(.top, 30.u)
      Spacer(minLength: 16.u)
      VStack(spacing: 4.u) {
        Pill(stopped ? "Start again" : data ? "Open Settings" : "Allow again") {
          if stopped {
            do { try model.phone.start() } catch { log(error) }
            Task { try? await model.refresh() }
          } else {
            Task { await model.allow(data ? .data : .screenTime) }
          }
        }
        Pill("Later", .quiet) { model.back() }
      }
      .padding(.horizontal, 20.u)
    }
    // Leaves by itself once fixed
    .onChange(of: model.problem == nil) { _, fixed in if fixed, model.path.last?.route == .blockingOff { model.back() } }
  }
}

/// Help that needs no Sol and no word list. Works offline; saves and sends nothing.
struct HelpScreen: View {
  var body: some View {
    Screen(top: 66, bottom: 28) {
      Header("Emergency help")
      HelpPanel().padding(.top, 24.u)
    }
  }
}

struct Missing: View {
  @Environment(Model.self) private var model
  var body: some View {
    Screen(top: 66, bottom: 28) {
      Spacer()
      Headline(lead: "This screen", italic: "doesn’t exist", size: 38).multilineTextAlignment(.center)
      Pill("Go to today") { model.home() }.padding(20.u)
      Spacer()
    }
  }
}
