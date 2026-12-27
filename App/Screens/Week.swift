import HaggleCore
import SwiftUI

private let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
private let letters = ["M", "T", "W", "T", "F", "S", "S"]
private let plot = 176.0
private let lineAt = 162.0

struct WeekScreen: View {
  @Environment(Model.self) private var model
  var body: some View {
    if let (week, today) = model.read({ (try $0.week($1), dayOf($1)) }) {
      let words = week.firstDay ? ("Your first day", "is still going") : headline(week.average, week.limit)
      Screen(top: 76, bottom: underMenu) {
        VStack(alignment: .leading, spacing: 8.u) {
          Text("Your week").type(.sans, 17, 22).foregroundStyle(Color.slate).accessibilityAddTraits(.isHeader)
          Headline(lead: words.0, italic: words.1, size: week.firstDay ? 42 : 40)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24.u).padding(.bottom, 28.u)
        if week.firstDay { first } else { usual(week, today) }
      }
    } else {
      LoadFailed()
    }
  }

  @ViewBuilder private var first: some View {
    HStack(spacing: 8.u) {
      ForEach(0..<7, id: \.self) { _ in RoundedRectangle(cornerRadius: 20.u).dashed().frame(height: plot.u) }
    }
    .padding(.horizontal, 16.u).padding(.vertical, 20.u).background(Color(0xF1F5FB), in: .rect(cornerRadius: 30.u))
    .padding(.horizontal, 16.u).accessibilityElement().accessibilityLabel("Seven empty days")
    VStack(alignment: .leading, spacing: 20.u) {
      Text("Come back tomorrow morning and today’s minutes will be here.").type(.serif, 18, 26)
      Pill("See today so far", .dashed) { model.home() }
    }
    .padding(.horizontal, 24.u).padding(.top, 26.u)
  }

  @ViewBuilder private func usual(_ week: Week, _ today: String) -> some View {
    VStack(alignment: .leading, spacing: 4.u) {
      if let limit = week.limit { Text("Your \(limitName(limit)) limit").type(.sans, 15, 20).foregroundStyle(Color.slate) }
      chart(week.days, today, week.limit)
    }
    .padding(.horizontal, 16.u).padding(.top, 18.u).padding(.bottom, 14.u)
    .background(Color(0xF1F5FB), in: .rect(cornerRadius: 30.u)).padding(.horizontal, 16.u)
    HStack(spacing: 8.u) {
      tile(week.left, week.left == 1 ? "time you left it" : "times you left it", .left)
      tile(week.deals, week.deals == 1 ? "deal with Sol" : "deals with Sol", .deal)
      tile(week.urgent, week.urgent == 1 ? "urgent open" : "urgent opens", .urgent)
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, 16.u).padding(.top, 10.u)
    if let lightest = week.lightest, let used = lightest.used, let i = week.days.firstIndex(where: { $0.day == lightest.day }) {
      HStack(spacing: 14.u) {
        AppIcon(.glyph(.sun), size: 48)
        VStack(alignment: .leading, spacing: 1.u) {
          Text("\(days[i]) was your lightest day").type(.serif, 18, 23)
          Text("\(used) \(minutesWord(used)) in all").type(.sans, 15, 20).foregroundStyle(Color.slate)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(14.u).background(Color(0xF1F5FB), in: .rect(cornerRadius: 26.u)).padding(.horizontal, 16.u).padding(.top, 10.u)
      .accessibilityElement(children: .combine)
    }
  }

  private func chart(_ list: [WeekDay], _ today: String, _ limit: Int?) -> some View {
    // A day far over the limit squeezes the scale so its bar still fits
    let most = Double(max(0, list.compactMap(\.used).max() ?? 0))
    let base = limit.flatMap { $0 > 0 ? Double($0) : nil } ?? (most > 0 ? most : 1)
    let scale = min(lineAt / base, plot / (most > 0 ? most : 1))
    let spoken = list.enumerated().map { i, d in
      "\(days[i])\(d.day == today ? ", today" : ""): " + (d.used.map { "\($0) minutes" } ?? (d.day > today ? "still to come" : "no data"))
    }
    return HStack(spacing: 8.u) {
      ForEach(Array(list.enumerated()), id: \.offset) { i, d in
        VStack(spacing: 8.u) {
          ZStack(alignment: .bottom) {
            Color.clear
            if let used = d.used {
              RoundedRectangle(cornerRadius: 20.u)
                .fill(
                  LinearGradient(
                    colors: d.day == today ? [Color(0x2560BD), Color(0x7FB0F0)] : [Color(0x9CC3F3), Color(0xD5E6FB)], startPoint: .top,
                    endPoint: .bottom)
                )
                // A stub for zero, so it does not look like a day with no data
                .frame(height: max(6, Double(used) * scale).u)
            } else if d.day < today {
              RoundedRectangle(cornerRadius: 20.u).dashed()
            }
          }
          .frame(height: plot.u)
          Text(letters[i]).type(d.day == today ? .medium : .sans, 15, 18).foregroundStyle(d.day == today ? Color.ink : .slate).capped()
        }
      }
    }
    .overlay(alignment: .top) {
      if let limit { DashedLine(color: Color(0x8A93A3), dash: [3, 2]).offset(y: (plot - Double(limit) * scale).u).zIndex(-1) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(([limit.map { "Minutes each day against a \($0) minute limit" } ?? "Minutes each day"] + spoken).joined(separator: ". "))
  }

  private func tile(_ count: Int, _ label: String, _ tag: Tag) -> some View {
    Button { model.push(.deals) } label: {
      VStack(alignment: .leading, spacing: 8.u) {
        Text("\(count)").type(.sans, 40, 40, tracking: -1.2)
        Spacer(minLength: 0)
        Text(label).type(.serif, 16, 19).multilineTextAlignment(.leading)
      }
      .foregroundStyle(Color.ink).padding(16.u)
      .frame(maxWidth: .infinity, minHeight: 124.u, maxHeight: .infinity, alignment: .leading)
      .background(tag.color, in: .rect(cornerRadius: 24.u))
    }
    .buttonStyle(Press()).accessibilityLabel("\(count) \(label). See asks and answers")
  }

  private func headline(_ average: Int?, _ limit: Int?) -> (String, String) {
    guard let average else { return ("No minutes", "to show yet") }
    let lead = "\(average < 60 ? "\(average) \(minutesWord(average))" : duration(average)) a day,"
    guard let limit else { return (lead, "with no limit set") }
    let by = abs(limit - average)
    if by == 0 { return (lead, "right on your limit") }
    let words = by == 30 ? "half an hour" : by == 60 ? "an hour" : by < 60 ? "\(by) \(minutesWord(by))" : duration(by)
    return (lead, "\(words) \(average < limit ? "under" : "over")")
  }
  private func limitName(_ minutes: Int) -> String {
    minutes < 60 ? "\(minutes) minute" : minutes % 60 > 0 ? duration(minutes) : "\(minutes / 60) hour"
  }
}

struct DealsScreen: View {
  @Environment(Model.self) private var model
  var body: some View {
    if let (asks, week, today) = model.read({ (try $0.history("0000-00-00"), try $0.week($1), dayOf($1)) }) {
      let words = headline(asks.isEmpty, week)
      ZStack(alignment: .bottom) {
      Screen(top: 66, bottom: underMenu) {
        Header("Asks and answers")
        Headline(lead: words.0, italic: words.1, size: 36).frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 22.u).padding(.top, 24.u).padding(.bottom, 15.u)
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(Array(asks.enumerated()), id: \.element.id) { i, ask in
            if i == 0 || asks[i - 1].day != ask.day {
              Text(dayName(ask.day, today)).type(.sans, 16, 21).foregroundStyle(Color.slate).padding(.top, i > 0 ? 21.u : 9.u)
                .accessibilityAddTraits(.isHeader)
            }
            let title = "\(clockAt(ask.at)), \(ask.reason.isEmpty ? "no reason" : ask.reason)"
            let tag = Tag(ask.kind)
            SettingRow(
              title, detail(ask), picture: .app(ask.app), spoken: [ask.label, title, detail(ask), tag.rawValue].joined(separator: ", "), action: nil
            ) { TagView(tag: tag) }
            .padding(.top, 9.u)
          }
        }
        .padding(.horizontal, 18.u)
      }
        TabBar(current: .week)
      }
      .ignoresSafeArea(.container)
    } else {
      LoadFailed()
    }
  }

  private func detail(_ ask: Ask) -> String {
    switch ask.kind {
    case .deal: "\(duration(ask.minutes)), \(ask.price) off tomorrow"
    case .urgent: ask.minutes > 0 ? duration(ask.minutes) : "All day"
    case .notnow where !ask.why.isEmpty: ask.why
    default: ask.minutes > 0 ? "Asked for \(duration(ask.minutes))" : "Didn’t ask for time"
    }
  }
  private func dayName(_ day: String, _ today: String) -> String {
    if day == today { return "Today" }
    if day == addDays(today, -1) { return "Yesterday" }
    // From the day it was counted on: the time can fall elsewhere after a time zone change
    let name = "\(weekdays[(dayNumber(day) % 7 + 11) % 7]), \(dayMonth(day))"
    return day.prefix(4) == today.prefix(4) ? name : "\(name) \(day.prefix(4))"
  }
  /// About this week, the same counts as the Week screen.
  private func headline(_ none: Bool, _ week: Week) -> (String, String) {
    let total = week.left + week.deals + week.urgent + week.notNow
    if none { return ("No asks yet.", "All quiet so far") }
    if total == 0 { return ("Nothing this week.", "Older ones are below") }
    if week.left == 0 { return ("No leaving it yet.", "There’s still time") }
    return (
      "You left it \(week.left == 1 ? "once" : "\(week.left) times").",
      week.left * 2 > total ? "That’s most of them" : "Out of \(total) asks"
    )
  }
}
