import HaggleCore
import SwiftUI

struct Welcome: View {
  @Environment(Model.self) private var model
  var body: some View {
    Screen(top: 92, bottom: 26) {
      VStack(spacing: 18.u) {
        Headline(lead: "Want more time?", italic: "Talk it over", tail: "first", size: 45)
        Text("A gentle limit for the apps that take too much.").type(.sans, 17, 22).foregroundStyle(Color.slate).frame(maxWidth: 290.u)
      }
      .multilineTextAlignment(.center).padding(.horizontal, 28.u)
      ZStack(alignment: .top) {
        Orb(size: 400, color: Color(0x4C89EA)) { EmptyView() }.padding(.horizontal, -40.u).offset(y: -6.u).accessibilityHidden(true)
        VStack(spacing: 28.u) {
          said("10 more minutes?", mine: true, 34)
          said("Sure. What for?", mine: false, 34)
          said("My cousin’s photos", mine: true, 48)
        }
        .padding(.top, 92.u)
      }
      .padding(.top, 8.u).frame(minHeight: 300.u)
    } footer: {
      VStack(spacing: 4.u) {
        Pill("Get started") { model.push(.apps) }
        Pill("See how it works", .quiet) { model.push(.meet(preview: true)) }
      }
      .padding(.horizontal, 20.u).padding(.top, 12.u)
    }
  }
  private func said(_ text: String, mine: Bool, _ edge: Double) -> some View {
    Text(text).type(.serif, 17, 22).foregroundStyle(mine ? .white : .ink).padding(.horizontal, 18.u).padding(.vertical, 12.u)
      .background {
        RoundedRectangle(cornerRadius: 22.u).fill(mine ? Color.ink : .white)
        if !mine { RoundedRectangle(cornerRadius: 22.u).dashed() }
      }
      .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading).padding(.horizontal, edge.u)
  }
}

struct PickApps: View {
  @Environment(Model.self) private var model
  @State private var installed: [PhoneApp]?
  @State private var average: [String: Double] = [:]
  @State private var failed = false
  @State private var additions: Set<String> = []
  /// What a deselected app had, so choosing it again brings it back
  @State private var dropped: [String: Int] = [:]

  var body: some View {
    // After setup this screen is "Add an app": only new ones, saved once their limit is set
    let adding = model.settings.setupDone
    let apps = model.read { try $0.apps($1) } ?? []
    let limited = Set(apps.filter { $0.set != nil }.map(\.packageName))
    let picked = adding ? additions : limited
    let listed = adding ? installed?.filter { !limited.contains($0.id) } : installed
    let chosen = (listed ?? []).filter { picked.contains($0.id) }
    let used = chosen.reduce(0) { $0 + (average[$1.id] ?? 0) }

    Screen(top: 66, bottom: 34) {
      Header(step: adding ? nil : 1)
      VStack(alignment: .leading, spacing: 14.u) {
        Headline(lead: "Which ones", italic: "pull you in?")
        Text("Pick as many as you like. Calls and maps always stay open.").type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24.u).padding(.top, 28.u).padding(.bottom, 34.u)
      if let listed {
        Flow(gap: 12.u) {
          ForEach(listed) { app in
            Choice(label: app.name, selected: picked.contains(app.id), picture: .app(app.id), many: true) { toggle(app, adding, apps) }
          }
        }
        .padding(.horizontal, 24.u)
        if listed.isEmpty {
          Text(installed?.isEmpty == false ? "All your apps already have a limit." : "No apps found on this phone.").type()
            .foregroundStyle(Color.slate)
        }
      } else if !model.permissions.data {
        // iOS shows no app names without it, so it comes first here
        AskForScreenTime().padding(.horizontal, 24.u)
      } else if failed {
        VStack(spacing: 12.u) {
          Text("Your apps could not be loaded.").type().foregroundStyle(Color.slate)
          Pill("Try again", .dashed) { Task { await load() } }
        }
        .padding(.horizontal, 24.u)
      } else {
        ProgressView().tint(.brand).accessibilityLabel("Loading your apps")
      }
    } footer: {
      VStack(spacing: 14.u) {
        if used >= 1 {
          HStack(spacing: 16.u) {
            Text(duration(used)).type(.sans, 38, 40, tracking: -1.14).fixedSize().capped()
            Text("a day goes to \(count(chosen.count)) right now").type(.serif, 16, 21).foregroundStyle(Color.slate)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .padding(.horizontal, 22.u).padding(.vertical, 20.u).background(Color.mist, in: .rect(cornerRadius: 26.u))
          .accessibilityElement(children: .combine)
        }
        Pill("Next, set limits") { next(adding, chosen, limited) }.disabled(chosen.isEmpty)
      }
      .padding(.horizontal, 20.u).padding(.top, 12.u)
    }
    .task(id: model.permissions.data) { await load() }
  }

  private func count(_ n: Int) -> String {
    ["", "this one", "these two", "these three", "these four", "these five"][safe: n] ?? "these \(n)"
  }

  private func load() async {
    guard model.permissions.data else { return }
    failed = false
    do { installed = try await model.phone.installed().filter { !mapsApps.contains($0.id) } } catch {
      log(error)
      failed = true
    }
    average = await model.dailyAverage()
  }

  private func toggle(_ app: PhoneApp, _ adding: Bool, _ apps: [AppState]) {
    if adding {
      additions.formSymmetricDifference([app.id])
      return
    }
    model.save { store, now in
      if let limit = apps.first(where: { $0.packageName == app.id })?.set {
        dropped[app.id] = limit
        try store.removeApp(app.id, now)
      } else {
        try store.addApp(app.id, app.name, dropped[app.id] ?? defaultLimit, now)
      }
    }
  }

  private func next(_ adding: Bool, _ chosen: [PhoneApp], _ limited: Set<String>) {
    if adding { return model.push(.limits(0, add: chosen.map(\.id), set: [])) }
    // Apps removed from the phone since they were chosen
    model.save { store, now in
      for gone in limited.subtracting(chosen.map(\.id)) { try store.removeApp(gone, now) }
    }
    model.push(.limits(0, add: [], set: []))
  }
}

struct AskForScreenTime: View {
  @Environment(Model.self) private var model
  var body: some View {
    VStack(alignment: .leading, spacing: 16.u) {
      Text(
        model.permissions.screenTime
          ? "Haggle may use Screen Time, but not see your apps yet. In Settings, open Screen Time access for Haggle and allow app and website activity."
          : "First let Haggle use Screen Time. iPhone shows your apps and their minutes only then, and they stay on this phone."
      ).type(.serif, 17, 23)
      Pill(model.permissions.screenTime ? "Open Settings" : "Allow Screen Time") { Task { await model.allow(.data) } }
    }
    .padding(20.u).background { RoundedRectangle(cornerRadius: 26.u).dashed() }
  }
}

/// One page for each chosen app, so that Back walks through them.
struct SetLimit: View {
  @Environment(Model.self) private var model
  let i: Int
  /// "Add an app" after setup; `set` holds its earlier pages' limits
  let add: [String]
  let set: [Int]
  @State private var added = defaultLimit
  @State private var average: [String: Double] = [:]
  @State private var installed: [PhoneApp] = []

  var body: some View {
    let queue: [(id: String, name: String, set: Int?)] =
      add.isEmpty
      ? (model.read { try $0.apps($1) } ?? []).filter { $0.set != nil }.map { ($0.packageName, $0.label, $0.set) }
      : add.map { id in (id, installed.first { $0.id == id }?.name ?? "", nil) }
    Group {
      if let app = queue[safe: i] { page(app, queue) } else { Sky(.day).onAppear { model.back() } }
    }
    .task {
      if !add.isEmpty { installed = (try? await model.phone.installed()) ?? [] }
      average = await model.dailyAverage()
    }
  }

  private func page(_ app: (id: String, name: String, set: Int?), _ queue: [(id: String, name: String, set: Int?)]) -> some View {
    let limit = add.isEmpty ? app.set ?? defaultLimit : added
    // A usual day. 0 = not known, and then nothing about current use is shown.
    let used = Int((average[app.id] ?? 0).rounded())
    let back = used - limit
    return Screen(.day, top: 66, bottom: 34) {
      Header(onSky: true, step: add.isEmpty ? 2 : nil)
      Headline(lead: "How much \(app.name)", italic: "feels right?", size: 36).multilineTextAlignment(.center).foregroundStyle(.white)
        .padding(.horizontal, 24.u).padding(.top, 26.u).padding(.bottom, 40.u)
      Dial(
        progress: limitArc(limit, used), size: 292, label: "Each day", value: String(limit), caption: "minutes", captionSize: 17,
        valueSize: 100, bounce: true, spoken: used > 0 ? "\(limit) minutes of the \(used) you use now" : "\(limit) minutes each day")
      HStack(spacing: 22.u) {
        StepButton(glyph: .minus, label: "Five minutes less", size: 60) { change(app.id, limit - 5) }.disabled(limit <= 5)
        Text(used > 0 ? "You use \(duration(used)) now" : "").type(.serif, 16, 21).foregroundStyle(.white)
          .multilineTextAlignment(.center).frame(width: 136.u)
        StepButton(glyph: .plus, label: "Five minutes more", size: 60) { change(app.id, limit + 5) }.disabled(limit >= 480)
      }
      .padding(.top, 34.u)
      Spacer(minLength: 14.u)
      if back > 0 {
        HStack(spacing: 14.u) {
          AppIcon(.glyph(.sun), fill: Color(0xE3EEFC))
          Text("That’s \(back < 60 ? "\(back) \(minutesWord(back))" : duration(back)) back, every day.").type(.serif, 17, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20.u).padding(.vertical, 18.u).background(.white.opacity(0.92), in: .rect(cornerRadius: 26.u))
        .padding(.horizontal, 20.u).accessibilityElement(children: .combine)
      }
    } footer: {
      Pill("Set \(limit) minutes") { save(limit, queue) }.padding(.horizontal, 20.u).padding(.top, 14.u)
    }
  }

  private func change(_ id: String, _ minutes: Int) {
    let minutes = min(480, max(5, minutes))
    if add.isEmpty { model.save { store, now in try store.setLimit(id, minutes, now) } } else { added = minutes }
    announce("\(minutes) minutes")
  }
  private func save(_ limit: Int, _ queue: [(id: String, name: String, set: Int?)]) {
    let all = set.prefix(i) + [limit]
    if i + 1 < queue.count { return model.push(.limits(i + 1, add: add, set: Array(all))) }
    if add.isEmpty { return model.push(.goal) }
    // All at once, so leaving halfway adds nothing
    let saved = model.change { store, now in
      for (app, minutes) in zip(queue, all) { try store.addApp(app.id, app.name.isEmpty ? "App" : app.name, minutes, now) }
    }
    // Back past these pages and the app list, to where "Add an app" was pressed
    guard saved else { return }
    model.path.removeLast(min(model.path.count, i + 2))
    // What was already used today counts from now on
    Task { do { try await model.refresh() } catch { log(error) } }
  }
}

struct Goal: View {
  @Environment(Model.self) private var model
  @State private var goals: [String] = []
  @State private var words = ""
  private static let nothing = "Nothing at all"
  private static let all = ["Sleeping earlier", "Reading", "Finishing work", "Seeing friends", "Cooking", nothing]

  var body: some View {
    Screen(top: 66, bottom: 28) {
      Header(step: 3)
      VStack(alignment: .leading, spacing: 14.u) {
        Headline(lead: "What would you", italic: "rather be doing?", size: 42)
        Text("Sol will bring this up when you ask for more time.").type(.sans, 17, 22).foregroundStyle(Color.slate).frame(maxWidth: 320.u, alignment: .leading)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24.u).padding(.top, 28.u)
      Flow(gap: 12.u) {
        ForEach(Self.all, id: \.self) { goal in
          Choice(label: goal, selected: goals.contains(goal), many: true) {
            // "Nothing at all" cannot be picked along with something
            if goals.contains(goal) { goals.removeAll { $0 == goal } } else {
              goals = goal == Self.nothing ? [goal] : goals.filter { $0 != Self.nothing } + [goal]
            }
            keep()
          }
        }
      }
      .padding(.horizontal, 24.u).padding(.top, 32.u)
      VStack(alignment: .leading, spacing: 8.u) {
        Text("In your own words").type(.sans, 16, 20).foregroundStyle(Color.slate)
        Field(label: "In your own words", text: $words, limit: 200, face: .serif, size: 19).submitLabel(.done)
          .onChange(of: words) { if words != model.settings.goal { keep() } }
        Text("What Sol should call you").type(.sans, 16, 20).foregroundStyle(Color.slate).padding(.top, 16.u)
        NameField()
      }
      .padding(.horizontal, 24.u).padding(.top, 34.u).padding(.bottom, 16.u)
    } footer: {
      Pill("Next") { model.push(.meet(preview: false)) }.padding(.horizontal, 20.u).padding(.top, 12.u)
    }
    .onAppear { (goals, words) = (model.settings.goals, model.settings.goal) }
  }
  private func keep() { model.save { store, now in try store.setGoal(goals, words, now) } }
}

struct MeetSol: View {
  @Environment(Model.self) private var model
  /// "See how it works": the introduction alone
  let preview: Bool
  var body: some View {
    Screen(.sol, top: 66, bottom: 28) {
      Header(step: preview ? nil : 4)
      Orb(size: 190, breathe: true) { Text("Sol").type(.sans, 38, 49, tracking: -1.14) }.padding(.top, 4.u)
      VStack(spacing: 10.u) {
        Headline(lead: "This is Sol,", italic: "your second thought", size: 34, inline: true).frame(maxWidth: 300.u)
        Text("An AI you talk to when time runs out. It listens, then makes you an offer.").type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .multilineTextAlignment(.center).padding(.horizontal, 28.u).padding(.top, 4.u)
      if !preview {
        VStack(alignment: .leading, spacing: 10.u) {
          Text("How should Sol talk?").type(.medium, 17, 22)
          SolStyle()
        }
        .padding(.horizontal, 24.u).padding(.top, 28.u)
      }
    } footer: {
      Pill(preview ? "Get started" : "Next") { preview ? model.replace(.apps) : model.push(.permissions) }
        .padding(.horizontal, 20.u).padding(.top, 12.u)
    }
  }
}

struct PermissionsScreen: View {
  @Environment(Model.self) private var model
  @State private var failed = false
  private static let rows: [(Permission, Glyph, String, String)] = [
    (.screenTime, .moon, "Screen Time", "To close an app on time"), (.data, .bars, "App activity", "To count your minutes"),
    (.notifications, .sun, "Notifications", "To warn you first"),
  ]
  var body: some View {
    let on = model.permissions
    // Without these two, blocking cannot work. Notifications can be skipped.
    let ready = on.screenTime && on.data
    Screen(top: 66, bottom: 28) {
      Header(step: 5)
      VStack(alignment: .leading, spacing: 14.u) {
        Headline(lead: "Three switches,", italic: "then you’re set", size: 42)
        Text("iPhone needs you to allow these yourself. The first two come together.").type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24.u).padding(.top, 28.u).padding(.bottom, 30.u)
      VStack(spacing: 9.u) {
        ForEach(Self.rows, id: \.2) { permission, glyph, title, detail in
          let allowed = switch permission { case .screenTime: on.screenTime; case .data: on.data; case .notifications: on.notifications }
          SettingRow(title, detail, picture: .glyph(glyph), spoken: allowed ? "\(title), \(detail), on" : nil, action: nil) {
            if allowed {
              Icon(.tick, 20).foregroundStyle(.white).frame(width: 36.u, height: 36.u).background(Color.ink, in: .circle)
            } else {
              Button { Task { await model.allow(permission) } } label: {
                Text("Turn on").type(.medium, 16).fixedSize().foregroundStyle(.white).padding(.horizontal, 18.u).frame(minHeight: 48.u)
                  .background(Color.ink, in: .capsule)
              }
              .buttonStyle(Press()).accessibilityLabel("Turn on \(title)")
            }
          }
        }
      }
      .padding(.horizontal, 18.u)
      Text(
        "Your screen time history stays on this phone. Sol only gets what you type, your goal and notes, the time, the app you want, and its minutes left if you haggle over selling them."
      ).type(.serif, 16, 23).padding(.horizontal, 20.u).padding(.vertical, 18.u).frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 26.u).dashed() }.padding(.horizontal, 18.u).padding(.top, 20.u)
    } footer: {
      VStack(spacing: 4.u) {
        if failed { Text("Blocking could not start. Try again.").type(.sans, 15).foregroundStyle(Color.failure).padding(.bottom, 8.u) }
        Pill("Finish", action: finish).disabled(!ready)
        if !on.notifications { Pill("Skip notifications", .quiet, action: finish).disabled(!ready) }
      }
      .padding(.horizontal, 20.u).padding(.top, 12.u)
    }
  }
  private func finish() {
    failed = false
    Task {
      // Allowed a moment ago may have changed; today's minutes count from the start
      let reading = (try? await model.refresh()) ?? false
      guard reading, model.startBlocking() else { return failed = true }
      // Back from Ready must not walk into setup again
      model.clear(to: .ready)
    }
  }
}

struct Ready: View {
  @Environment(Model.self) private var model
  var body: some View {
    let apps = model.read { try $0.apps($1) } ?? []
    let total = apps.reduce(0) { $0 + ($1.today ?? 0) }
    // Time already spent today counts against the first day's limit
    let left = apps.reduce(0) { $0 + max(0, ($1.today ?? 0) - $1.used) }
    Screen(.day, top: 104, bottom: 28) {
      Headline(lead: "\(withName("All set", model.settings.name)).", italic: "Have a good day").multilineTextAlignment(.center)
        .foregroundStyle(.white).padding(.horizontal, 24.u).padding(.bottom, 52.u)
      // No number rather than a wrong one while today's use is unknown
      if model.counting == true {
        Dial(
          progress: total > 0 ? Double(left) / Double(total) : 0, size: 300, label: "Open today", labelSize: 18, value: duration(left),
          caption: "across \(apps.count) \(apps.count == 1 ? "app" : "apps")", captionSize: 18, valueSize: 98)
      }
    } footer: {
      Pill("Go to today") { model.home() }.padding(.horizontal, 20.u).padding(.top, 12.u)
    }
  }
}

extension Model {
  /// Asks, then looks again at what is allowed.
  func allow(_ permission: Permission) async {
    await phone.allow(permission)
    do { try await refresh() } catch { log(error) }
  }
  /// Minutes on a usual day by app, over the last finished week. Empty when it can't be read.
  func dailyAverage() async -> [String: Double] {
    guard let days = try? await phone.dailyUsage(since: addDays(dayOf(nowMs()), -7)) else { return [:] }
    let finished = days.filter { $0.key < dayOf(nowMs()) && !$0.value.isEmpty }
    var sum: [String: Double] = [:]
    for day in finished.values { sum.merge(day, uniquingKeysWith: +) }
    return sum.mapValues { $0 / Double(finished.count) }
  }
}
