import HaggleCore
import SwiftUI

struct TodayScreen: View {
  @Environment(Model.self) private var model

  var body: some View {
    // White until the sky is known, or a day sky would flash before night or dusk
    if model.counting == nil {
      if model.refreshFailed { LoadFailed() } else { Color.white.ignoresSafeArea() }
    } else if let today = model.read({ try Today($0, $1, counting: model.counting == true) }) {
      page(today)
    } else {
      LoadFailed()
    }
  }

  private func page(_ today: Today) -> some View {
    Screen(today.sky, top: 66) {
      HStack(spacing: 12.u) {
        VStack(alignment: .leading, spacing: 4.u) {
          Text(today.greeting).type(.sans, 28, 31, tracking: -0.84).lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
          Text(today.mood).type(.sans, 16, 21)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Button { model.push(.settings) } label: {
          Avatar(name: today.name, size: 44).padding(2.u).background(.white.opacity(0.16), in: .circle)
        }
        .buttonStyle(Press()).accessibilityLabel("Settings")
      }
      .foregroundStyle(.white).padding(.horizontal, 22.u).padding(.bottom, 20.u)
      if today.blocked == nil {
        Dial(
          progress: today.dial.progress, icon: today.dial.icon, label: today.dial.label, value: today.dial.value,
          caption: today.dial.caption)
      } else {
        let empty = today.blocked == .empty
        Headline(lead: empty ? "Nothing is" : "Haggle can’t see", italic: empty ? "limited yet" : "your screen time", size: 38)
          .multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 24.u).padding(.vertical, 32.u)
      }
      DayDots(now: today.now).padding(.horizontal, 24.u).padding(.top, 22.u).padding(.bottom, 20.u)
      Sheet(bottom: underMenu, fills: true) {
        HStack(spacing: 12.u) {
          Text("\(weekday(today.now)), \(dayMonth(today.now))").type(.medium, 18, 23)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
          Round(.plus, "Add an app", size: 44) { model.push(.apps) }
        }
        .padding(.horizontal, 4.u)
        if let blocked = today.blocked {
          VStack(alignment: .leading, spacing: 12.u) {
            Text(
              blocked == .empty
                ? "Add an app to give it a daily limit."
                : "Allow Screen Time with app and website activity, so your minutes can be counted."
            ).type(.sans, 17, 22).foregroundStyle(Color.slate)
            Pill(blocked == .empty ? "Add an app" : "Allow Screen Time") {
              if blocked == .empty { model.push(.apps) } else { Task { await model.allow(.data) } }
            }
          }
          .padding(.horizontal, 4.u)
        } else {
          ForEach(today.rows) { row in
            AppRow(id: row.id, name: row.name, detail: row.detail, remaining: row.remaining) { model.push(.app(row.id)) }
          }
        }
      }
    }
  }
}

/// Everything the first screen says.
struct Today {
  struct Row: Identifiable {
    var id: String
    var name: String
    var detail: String
    var remaining: Double
  }
  struct Reading {
    var icon: Glyph?
    var label: String
    var value: String
    var caption: String?
    var progress = 0.0
  }
  enum Blocked { case usage, empty }
  var now: Int
  var sky: SkyName
  var name: String
  var greeting: String
  var mood: String
  /// Instead of the dial and rows when there is nothing to count
  var blocked: Blocked?
  var dial: Reading
  var rows: [Row] = []

  init(_ store: Store, _ now: Int, counting: Bool) throws {
    self.now = now
    var (total, left, extra) = (0, 0, false)
    for app in try store.apps(now) {
      guard let limit = app.today else { continue }
      let unused = max(0, limit - app.used)
      let extraLeft = minutesLeft(app.extraUntil, now)
      let open = extraLeft > 0 ? extraLeft : unused
      total += limit
      // An urgent open is not counted: it can run all day
      left += open
      if app.extraUntil != nil || app.urgentUntil != nil { extra = true }
      let detail =
        app.urgentUntil.map { "Urgent, open until \(clockAt($0))" } ?? (app.sold != nil ? "Sold today" : "\(duration(open)) left")
      rows.append(
        Row(id: app.packageName, name: app.label, detail: detail, remaining: limit > 0 ? Double(open) / Double(limit) : 0))
    }
    let hours = openState(try store.hours(), now)
    let session = try store.focus(now)
    let focus = session.flatMap { $0.running ? focusState($0.windows, now) : nil }
    let spent = !rows.isEmpty && left == 0
    let hour = localTime(now).minute / 60
    name = try store.settings().name
    sky =
      focus?.phase == .break ? .garden : !hours.open ? .night : extra ? .dusk : spent ? .night : .day
    greeting = withName(hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening", name)
    if !hours.open { mood = "In your block hours" } else if let focus, focus.phase == .round {
      mood = "Closed for focus until \(clockAt(focus.endsAt))"
    } else if extra { mood = "You’re on extra time" } else if spent { mood = "That’s all for today" } else {
      mood = Double(total - left) <= Double(total) * 0.6 ? "You’re having a light day" : "Not much time left"
    }
    blocked = rows.isEmpty ? .empty : counting ? nil : .usage
    if let focus, focus.phase == .round {
      dial = Reading(icon: .moon, label: "Closed for focus until", value: clockAt(focus.endsAt))
    } else if hours.open {
      dial = Reading(
        icon: spent ? .moon : .sun, label: "Still open for", value: String(left), caption: "of \(total) minutes",
        progress: total > 0 ? Double(left) / Double(total) : 0)
    } else if let opensAt = hours.opensAt {
      dial = Reading(icon: .moon, label: "Closed until", value: clockAt(opensAt), caption: "your block hours")
    } else {
      dial = Reading(icon: .moon, label: "Closed all week", value: "0", caption: "minutes open")
    }
  }
}

/// Whole minutes until then, rounded up. 0 when there is no such time.
func minutesLeft(_ until: Int?, _ now: Int) -> Int { until.map { max(0, ($0 - now + minuteMs - 1) / minuteMs) } ?? 0 }
