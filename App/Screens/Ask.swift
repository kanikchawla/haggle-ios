import HaggleCore
import SwiftUI

struct AskStart: View {
  @Environment(Model.self) private var model
  let id: String
  @State private var minutes: Int?
  @State private var reason = ""
  @State private var text = ""
  @State private var problem: String?
  @FocusState private var typing: Bool

  var body: some View {
    let app = model.limited(id)
    Screen(.sol, top: 66, bottom: 30) {
      SolHeader(
        subtitle: "\(app?.label ?? ""), \(app?.sold != nil ? "sold today" : "limit reached")",
        onClose: { model.leave(id, minutes ?? 0, reason) }, onUrgent: { model.push(.urgent(id)) })
      Spacer(minLength: 0)
      Orb(size: typing ? 150 : 270, breathe: true) { Text("Hi again").type(.sans, 34, 44, tracking: -1) }
      if let refusal = refusal(app) {
        Text(refusal).type(.sans, 17, 22).foregroundStyle(Color.slate).multilineTextAlignment(.center).padding(.horizontal, 28.u)
        Spacer(minLength: 16.u)
        Pill("Leave it for today", .quiet) { model.leave(id) }.padding(.horizontal, 20.u)
      } else {
        Headline(lead: "How long,", italic: "and what for?", size: 36).multilineTextAlignment(.center).padding(.horizontal, 24.u)
        Spacer(minLength: 16.u)
        Flow(gap: 10.u, center: true) {
          ForEach([5, 10, 15], id: \.self) { value in
            Choice(label: "\(value) min", selected: minutes == value) { minutes = minutes == value ? nil : value }
          }
          ForEach(["Reply to someone", "Look something up", "Just bored"], id: \.self) { value in
            Choice(label: value, selected: reason == value) { reason = reason == value ? "" : value }
          }
        }
        .padding(.horizontal, 20.u).padding(.bottom, 22.u)
      }
    } footer: {
      if refusal(app) == nil { Composer(text: $text, hint: "My cousin posted her wedding", typing: $typing, onSend: send) }
    }
    .task { problem = await model.usageProblem() }
  }

  /// Say so before anyone bargains for nothing. Urgent stays in the header.
  private func refusal(_ app: AppState?) -> String? {
    if app?.sold != nil { return noDeal(.sold) }
    if let problem { return problem }
    let probe = model.read { try $0.quote(id, .raw(RawOffer(minutes: 1, price: 1)), 1, $1) }
    if case .no(let why)? = probe, [.focus, .hours, .tomorrow].contains(why) { return noDeal(why) }
    return nil
  }

  private func send() {
    let words = [reason, text.trimmed].filter { !$0.isEmpty }.joined(separator: ". ")
    let message = (minutes.map { "\($0) more minutes? \(words)" } ?? words).trimmed
    if message.isEmpty { return }
    model.handoff.hand(
      id,
      Opening(
        message: message, asked: minutes.map(String.init), reason: String((reason.isEmpty ? text.trimmed : reason).prefix(80)),
        typed: !text.trimmed.isEmpty))
    model.replace(.chat(id))
  }
}

struct Moon: View {
  var body: some View {
    Circle()
      .fill(
        RadialGradient(
          stops: [
            .init(color: .white, location: 0), .init(color: Color(0xDCE8FF), location: 0.38), .init(color: Color(0x9DB8EE), location: 0.78),
            .init(color: Color(0x7F9FE2), location: 1),
          ], center: UnitPoint(x: 0.38, y: 0.34), startRadius: 0, endRadius: 190.u)
      )
      .overlay {
        Canvas { context, size in
          // Craters: centre, radius, opacity
          for (x, y, r, opacity) in [(135.0, 69.0, 17.0, 0.25), (84, 138, 26, 0.2), (149, 143, 11, 0.28)] {
            let k = size.width / 210
            context.fill(
              Path(ellipseIn: CGRect(x: (x - r) * k, y: (y - r) * k, width: 2 * r * k, height: 2 * r * k)), with: .color(Color(0x6082CD, opacity)))
          }
        }
      }
      .frame(width: 210.u, height: 210.u).shadow(color: Color(0x7DA3F0, 0.6), radius: 50.u).accessibilityHidden(true)
  }
}

struct Closed: View {
  @Environment(Model.self) private var model
  let id: String
  var body: some View {
    let app = model.limited(id)
    let name = app?.label ?? ""
    let sold = app?.sold
    // What an urgent open would take back
    let extra = sold.map { $0.voided ? 0 : $0.bonus } ?? 0
    Screen(.night, top: 128, bottom: 22) {
      Moon()
      VStack(spacing: 16.u) {
        Headline(lead: sold == nil ? "\(name) has" : "You sold today.", italic: sold == nil ? "set for today" : "Back tomorrow.")
        Text(line(app, name)).type(.serif, 18, 23)
      }
      .multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 32.u).padding(.top, 52.u)
      Spacer(minLength: 24.u)
      VStack(spacing: 10.u) {
        Pill("Leave it for today", .white) { model.leave(id) }
        if sold == nil { Pill("Ask Sol for more time", .dashedSky) { model.replace(.ask(id)) } }
        UrgentLink(id: id)
        if extra > 0 {
          Text("Free, but your \(extra) extra \(extra == 1 ? "minute goes" : "minutes go").").type(.sans, 15, 20).foregroundStyle(.white)
        }
      }
      .padding(.horizontal, 20.u)
    }
  }
  private func line(_ app: AppState?, _ name: String) -> String {
    guard app?.sold != nil else {
      let used = app?.used ?? 0
      return "\(used) \(minutesWord(used)) used.\(backAt().map { " Back \($0)." } ?? "")"
    }
    return app?.tomorrow.map { "\(name) comes back with \($0) \(minutesWord($0))." } ?? "\(name) is back tomorrow."
  }
  /// "tomorrow", "at 9:00 on Monday"; nil when block hours never let the app back.
  private func backAt() -> String? {
    guard let opensAt = model.read({ openState(try $0.hours(), midnight($1, days: 1)).opensAt }) ?? nil else { return nil }
    let tomorrow = midnight(nowMs(), days: 1)
    // Block hours can take whole days
    let day = dayOf(opensAt) == dayOf(tomorrow) ? "tomorrow" : "on \(weekday(opensAt))"
    return clockAt(opensAt) == "0:00" ? day : "at \(clockAt(opensAt)) \(day)"
  }
}

struct DealScreen: View {
  @Environment(Model.self) private var model
  let id: String
  @State private var failed = false
  var body: some View {
    Clocked { now in
      if let deal = model.runningDeal(id) {
        let app = model.limited(id)
        // Past midnight, a deal made yesterday comes off today, not tomorrow
        let overnight = deal.day != dayOf(now)
        let left = max(0, deal.until - now)
        Screen(.dusk, top: 78) {
          VStack(spacing: 10.u) {
            Headline(lead: "Enjoy", italic: "your time", size: 38, inline: true)
            Text("\(deal.label) is open until \(clockAt(deal.until))").type(.serif, 17, 22)
          }
          .multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 24.u).padding(.bottom, 36.u)
          Dial(
            progress: Double(left) / Double(max(1, deal.until - deal.at)), size: 280, color: Color(0xFFE3B8), label: "Closes in",
            value: countdown(left), caption: "of \(deal.minutes) \(minutesWord(deal.minutes))", valueSize: 82)
          Spacer(minLength: 24.u)
          Sheet(gap: 0, side: 22, top: 20) {
            FactRow(label: overnight ? "Your deal" : "Today’s deal", value: "\(deal.minutes) \(minutesWord(deal.minutes))")
            if let limit = overnight ? app?.today : app?.tomorrow {
              FactRow(label: overnight ? "Today’s limit" : "Tomorrow’s limit", value: "\(limit) \(minutesWord(limit))")
            }
            VStack(spacing: 6.u) {
              if failed { Text(openFailed).type() }
              Pill("Open \(deal.label)") {
                Task {
                  failed = await !model.openApp(id)
                  if failed { announce(openFailed) }
                }
              }
              Pill("Finish early, pay less", .quiet) { finish(deal) }
            }
            .padding(.top, 18.u)
          }
        }
      } else {
        Sky(.dusk)
      }
    }
  }
  private func finish(_ deal: Ask) {
    var done: Ask?
    guard model.save({ store, now in done = try store.finishEarly(deal.id, now) }) else { return }
    // Already paid for less: a blocker that fails now gets the plan at the next refresh
    do { try model.sync.send() } catch { log(error) }
    model.replace(.kept(off: done?.price ?? 0, day: deal.day))
  }
}

struct KeptScreen: View {
  @Environment(Model.self) private var model
  /// Minutes this leaves on tomorrow, after finishing a deal early
  let off: Int
  let day: String?
  var body: some View {
    let now = nowMs()
    // A deal from before midnight comes off today
    let when = day != nil && day != dayOf(now) ? "today" : "tomorrow"
    let kept = model.read { try $0.kept($1) }
    Screen(.kept, top: 92, bottom: 22) {
      VStack(spacing: 14.u) {
        Headline(lead: "\(withName("You left it", model.settings.name)).", italic: "That’s time kept.", size: 42)
        Text(off > 0 ? "\(off) \(off == 1 ? "minute comes" : "minutes come") off \(when)." : "Nothing comes off \(when).").type(.serif, 18, 23)
      }
      .multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 24.u).padding(.bottom, 72.u)
      if let kept {
        HStack(spacing: 16.u) {
          Text(duration(kept.total)).type(.number, 58, 58, tracking: -1.74).lineLimit(1).minimumScaleFactor(0.6)
          Text("kept since you started").type(.serif, 17, 22).frame(maxWidth: 110.u, alignment: .leading)
          Spacer(minLength: 0)
        }
        .foregroundStyle(.white).padding(.horizontal, 24.u).accessibilityElement(children: .combine)
        chart(kept, dayOf(now)).padding(.top, -24.u)
      }
      Spacer(minLength: 24.u)
      VStack(spacing: 4.u) {
        Pill("Put the phone down") { model.home() }
        Pill("Back to today", .quiet) { model.home() }
      }
      .padding(.horizontal, 20.u)
    }
  }

  /// The running total from the first day to today, on a 412 x 280 picture.
  @ViewBuilder private func chart(_ kept: Kept, _ today: String) -> some View {
    let start = kept.since ?? kept.series.first?.day ?? today
    let span = dayNumber(today) - dayNumber(start)
    if kept.total > 0, span > 0 {
      let at = { (day: String, total: Int) in
        CGPoint(x: 24 + 364 * Double(dayNumber(day) - dayNumber(start)) / Double(span), y: 236 - 202 * Double(total) / Double(kept.total))
      }
      let line = [at(start, 0)] + kept.series.map { at($0.day, $0.total) } + (kept.series.last?.day == today ? [] : [at(today, kept.total)])
      ZStack(alignment: .bottom) {
        Canvas { context, size in
          context.scaleBy(x: size.width / 412, y: size.width / 412)
          var path = Path()
          path.addLines(line)
          var area = path
          area.addLine(to: CGPoint(x: 388, y: 240))
          area.addLine(to: CGPoint(x: 24, y: 240))
          area.closeSubpath()
          context.fill(
            area, with: .linearGradient(Gradient(colors: [.mint, .mint.opacity(0.3)]), startPoint: CGPoint(x: 0, y: 34), endPoint: CGPoint(x: 0, y: 240)))
          context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
          var end = Path()
          end.move(to: CGPoint(x: 388, y: 34))
          end.addLine(to: CGPoint(x: 388, y: 240))
          context.stroke(end, with: .color(.white), style: StrokeStyle(lineWidth: 1.5, dash: [3, 5]))
          for (r, opacity) in [(11.0, 0.3), (5.5, 1.0)] {
            context.fill(Path(ellipseIn: CGRect(x: 388 - r, y: 34 - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(opacity)))
          }
        }
        HStack {
          Text(short(start))
          Spacer()
          Text(short(addDays(start, span / 2)))
          Spacer()
          Text("Today")
        }
        .type(.sans, 15).padding(.horizontal, 24.u).padding(.bottom, 6.u)
      }
      .aspectRatio(412.0 / 280, contentMode: .fit)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Time kept, rising to \(duration(kept.total)) since \(short(start))")
    }
  }
  private func short(_ day: String) -> String {
    let parts = dayMonth(day).split(separator: " ")
    return "\(parts[0]) \(parts[1].prefix(3))"
  }
}

struct NotNow: View {
  @Environment(Model.self) private var model
  let id: String
  var body: some View {
    Clocked { now in
      if let ask = model.waiting(id) {
        let left = waitLeft(ask.at, now)
        Screen(.night, top: 92, bottom: 22) {
          VStack(spacing: 18.u) {
            Headline(lead: "Not", italic: "right now", size: 46, inline: true)
            Text("“\(ask.why)”").type(.serif, 20, 29)
          }
          .multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 28.u).padding(.bottom, 48.u)
          Dial(
            progress: Double(left) / Double(waitMs), size: 236, color: Color(0xB9CDFF), label: "Ask again in", value: countdown(left), valueSize: 68,
            light: true)
          Spacer(minLength: 24.u)
          VStack(spacing: 8.u) {
            Pill("Good night", .white) { model.leave(id, ask.minutes, ask.reason) }
            UrgentLink(id: id)
          }
          .padding(.horizontal, 20.u)
        }
      } else {
        Sky(.night)
      }
    }
  }
}

/// No Sol, by choice or for want of a connection: the fixed deal.
struct Offline: View {
  @Environment(Model.self) private var model
  @Environment(\.page) private var page
  let id: String
  let asked: Int
  let reason: String
  /// Something the person typed went unanswered. A word list misses things, so they can reach help.
  let typed: Bool
  /// Nil while reading
  @State private var problem: String??
  @State private var notice: String?
  @State private var taking = false
  @State private var changedAt = 0

  var body: some View {
    let on = model.settings.solOn
    let quote = model.read { try $0.quote(id, .fixed, offlineDeal.minutes, $1) } ?? .no(.offer)
    let terms: Terms? = if case .yes(let terms) = quote { terms } else { nil }
    Screen(.offline, top: 66, bottom: 28) {
      SolHeader(subtitle: on ? "No connection" : "Switched off", onClose: { model.leave(id, asked, reason) }, onUrgent: { model.push(.urgent(id)) })
      Spacer(minLength: 24.u)
      VStack(spacing: 12.u) {
        Headline(lead: "Sol is", italic: on ? "out of reach" : "switched off", size: 38, inline: true)
        Text(words(on, quote)).type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .multilineTextAlignment(.center).padding(.horizontal, 28.u).padding(.bottom, 26.u)
      if let terms, problem == .some(nil) {
        OfferCard(
          minutes: terms.minutes, color: Color(0x4B5568), size: 64, shadow: Color(0x0C0D10, 0.12), busy: taking,
          decline: on ? ("Try again", { model.replace(.ask(id)) }) : ("No thanks", { model.leave(id, asked, reason) }),
          accept: ("Take \(terms.minutes)", { Task { await take(terms) } })
        ) {
          Text("Tomorrow").type(.sans, 15, 20).foregroundStyle(Color.slate)
          Spacer()
          Text("\(terms.tomorrow) min, not \(terms.was)").type(.serif, 18, 23)
        }
      }
      Spacer(minLength: 24.u)
      if typed { HelpLink() }
      Pill("Leave it for today", .quiet) { model.leave(id, asked, reason) }.padding(.horizontal, 20.u)
    }
    .task { problem = .some(await model.usageProblem()) }
  }

  private func words(_ on: Bool, _ quote: Quote) -> String {
    if case .some(.some(let problem)) = problem { return problem }
    if case .no(let why) = quote { return noDeal(why) }
    if let notice { return notice }
    return on
      ? "You’re offline, so there’s no one to talk to. You can still take the fixed deal."
      : "There’s no one to talk to. You can still take the fixed deal."
  }
  private func refuse(_ text: String) {
    notice = text
    announce(text)
  }
  private func take(_ shown: Terms) async {
    if taking || nowMs() - changedAt < 1000 { return }
    taking = true
    defer { taking = false }
    let unread = await model.usageProblem()
    guard model.isTop(page) else { return }
    if let unread { return refuse(unread) }
    // Priced again: time has passed since this was drawn
    switch model.read({ try $0.quote(id, .fixed, offlineDeal.minutes, $1) }) ?? .no(.offer) {
    case .yes(let fresh) where fresh.sameCard(shown): break
    case .yes:
      changedAt = nowMs()
      return refuse(termsChanged)
    case .no(let why): return refuse(noDeal(why))
    }
    switch model.take(id, .fixed, offlineDeal.minutes, reason) {
    case .yes: model.replace(.deal(id))
    case .blocker: refuse(notOpened)
    case .no(let why): refuse(noDeal(why))
    }
  }
}

struct Urgent: View {
  @Environment(Model.self) private var model
  let id: String
  @State private var chosen = 0
  @State private var failed = ""
  private static let options: [(UrgentOption, String, String)] = [
    (.minutes(30), "30 min", "for 30 min"), (.minutes(120), "2 h", "for 2 h"), (.day, "All day", "all day"),
  ]
  var body: some View {
    let app = model.limited(id)
    let name = app?.label ?? ""
    let extra = app?.sold.map { $0.voided ? 0 : $0.bonus } ?? 0
    Screen(.dawn, top: 66, bottom: 28) {
      Header(fill: .white)
      Orb(size: 230, color: .peach) { Icon(.key, 64, stroke: 1.3).foregroundStyle(Color.ink) }
      VStack(spacing: 14.u) {
        Headline(lead: "Open it,", italic: "no questions", size: 46)
        Text(
          "For when it really can’t wait. "
            + (extra > 0 ? "It’s free, but your \(extra) extra \(extra == 1 ? "minute goes" : "minutes go")" : "It costs nothing tomorrow")
            + ", and we note it in your week so you can see how often it happens."
        ).type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .multilineTextAlignment(.center).padding(.horizontal, 28.u).padding(.top, 4.u)
      HStack(spacing: 8.u) {
        ForEach(0..<3, id: \.self) { i in Choice(label: Self.options[i].1, selected: chosen == i, wide: true) { chosen = i } }
      }
      .padding(.horizontal, 20.u).padding(.top, 32.u)
      Spacer(minLength: 0)
      HelpLink()
      VStack(spacing: 4.u) {
        if !failed.isEmpty { Text(failed).type(.sans, 17).multilineTextAlignment(.center).padding(.bottom, 8.u) }
        Pill("Open \(name) \(Self.options[chosen].2)") { open(name) }
        Pill("Never mind", .quiet) { model.leave(id) }
      }
      .padding(.horizontal, 20.u)
    }
  }
  /// Free, at once, and nothing may stand in the way of it
  private func open(_ name: String) {
    do { _ = try model.store.openUrgent(id, Self.options[chosen].0, nowMs()) } catch {
      log(error)
      // The cover's own button does not need this database
      return fail("That couldn’t be saved. Open \(name) and choose “Open for 30 minutes” on the cover.")
    }
    Task { if await !model.openApp(id) { fail(openFailed) } }
  }
  private func fail(_ text: String) {
    failed = text
    announce(text)
  }
}

struct Sold: View {
  @Environment(Model.self) private var model
  let id: String
  var body: some View {
    if let app = model.limited(id), let sold = app.sold {
      // An urgent open since the sale takes the bonus back
      let bonus = sold.voided ? 0 : sold.bonus
      let gone = sold.minutes - bonus
      Screen(.kept, top: 78) {
        Headline(lead: "Sold.", italic: "Off you go.", size: 42).multilineTextAlignment(.center).foregroundStyle(.white).padding(.bottom, 40.u)
        Dial(
          progress: Double(gone) / Double(max(1, sold.minutes)), size: 280, label: "Gone for good", value: String(gone), caption: minutesWord(gone),
          captionSize: 17, valueSize: 96)
        Spacer(minLength: 24.u)
        Sheet(gap: 0, side: 22, top: 14) {
          FactRow(label: "Sold today", value: "\(sold.minutes) \(minutesWord(sold.minutes))")
          if let tomorrow = app.tomorrow {
            FactRow(label: "\(app.label) tomorrow", value: "\(tomorrow) \(minutesWord(tomorrow))\(bonus > 0 ? ", not \(tomorrow - bonus)" : "")")
          }
          VStack(spacing: 6.u) {
            Pill("Put the phone down") { model.home() }
            Pill("Back to today", .quiet) { model.home() }
          }
          .padding(.top, 18.u)
        }
      }
    } else {
      Sky(.kept).onAppear { model.home() }
    }
  }
}

/// Where the five minute warning leads.
struct FiveLeft: View {
  @Environment(Model.self) private var model
  @Environment(\.bars) private var bars
  let id: String
  var body: some View {
    let warning = model.read { try left($0, $1) } ?? nil
    ZStack(alignment: .bottom) {
      Sky(.warning)
      // Stands in for the app underneath
      Canvas { context, size in
        context.scaleBy(x: size.width / 412, y: size.height / 892)
        for (x, y, r, color) in [(165.0, 553.0, 303.0, 0xD8DCE4 as UInt), (350, 268, 329, 0xAEB6C4), (82, 161, 337, 0xC9CED8)] {
          context.fill(
            Path(CGRect(x: 0, y: 0, width: 412, height: 892)),
            with: .radialGradient(Gradient(colors: [Color(color), Color(color, 0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
        }
      }
      .ignoresSafeArea().accessibilityHidden(true)
      if let (name, minutes) = warning {
        VStack(spacing: 0) {
          Orb(size: 210, color: Color(0x5A54BE)) {
            VStack(spacing: 0) {
              Text("\(minutes)").type(.number, 76, 72, tracking: -2.3).offset(y: -9.u)
              Text(minutesWord(minutes)).type(.serif, 17, 22)
            }
          }
          VStack(spacing: 8.u) {
            Headline(lead: "The sun’s", italic: "going down", size: 34, inline: true)
            Text("\(name) closes soon. Finish what you came for.").type(.sans, 17, 22).foregroundStyle(Color.slate)
          }
          .multilineTextAlignment(.center).padding(.horizontal, 10.u).padding(.bottom, 22.u)
          HStack(spacing: 10.u) {
            Pill("Close it now", .dashed) { model.leave(id) }
            Pill("Got it") { Task { if await !model.openApp(id) { model.home() } } }
          }
        }
        .padding(.horizontal, 20.u).padding(.top, 10.u).padding(.bottom, 22.u)
        .background { RoundedRectangle(cornerRadius: 36.u).fill(.white).shadow(color: Color(0x0C0D10, 0.25), radius: 30.u, y: 20.u) }
        .padding(.horizontal, 12.u).padding(.bottom, max(16.u, bars.bottom + 4))
      } else {
        // Already closed: "closes soon" would be wrong
        Color.clear.onAppear { model.home() }
      }
    }
    .ignoresSafeArea(.container).foregroundStyle(Color.ink)
  }
  private func left(_ store: Store, _ now: Int) throws -> (String, Int)? {
    guard let app = try store.apps(now).first(where: { $0.packageName == id }), let today = app.today, app.sold == nil else { return nil }
    let hours = openState(try store.hours(), now)
    guard hours.open else { return nil }
    let extra = minutesLeft(app.extraUntil, now)
    let left = extra > 0 ? extra : max(0, today - app.used)
    // Block hours can start before the minutes run out
    return (app.label, hours.closesAt.map { min(left, minutesLeft($0, now)) } ?? left)
  }
}
