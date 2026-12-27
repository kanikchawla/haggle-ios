import Foundation

// The deal rules, as ../../../../lib/deals.ts has them. No database and no clock: time always comes in.
// See docs/data.md.

/// Minutes a day, nil = not limited.
public typealias Limit = Int?

public struct LimitChange: Codable, Equatable, Sendable {
  public var from: String
  public var minutes: Limit
  public init(from: String, minutes: Limit) { (self.from, self.minutes) = (from, minutes) }
}

public struct Offer: Codable, Equatable, Sendable {
  public var minutes: Int
  public var price: Int
  public init(minutes: Int, price: Int) { (self.minutes, self.price) = (minutes, price) }
}

/// An offer nobody has checked yet: whatever numbers Sol sent.
public struct RawOffer: Codable, Equatable, Sendable {
  public var minutes: Double?
  public var price: Double?
  public init(minutes: Double?, price: Double?) { (self.minutes, self.price) = (minutes, price) }
  public init(_ offer: Offer) { self.init(minutes: Double(offer.minutes), price: Double(offer.price)) }
}

/// Two times, or two minutes of a day: start included, end not. Saved as [start, end].
public struct Window: Codable, Equatable, Hashable, Sendable {
  public var start: Int
  public var end: Int
  public init(_ start: Int, _ end: Int) { (self.start, self.end) = (start, end) }
  public init(from decoder: Decoder) throws {
    var list = try decoder.unkeyedContainer()
    self.init(try list.decode(Int.self), try list.decode(Int.self))
  }
  public func encode(to encoder: Encoder) throws {
    var list = encoder.unkeyedContainer()
    try list.encode(start)
    try list.encode(end)
  }
}

public enum UrgentOption: Equatable, Hashable, Sendable {
  case minutes(Int)
  case day
}

public enum AskKind: String, Codable, Sendable {
  case deal, left, notnow, urgent
}

public struct HoursRule: Codable, Equatable, Sendable {
  public var name: String
  /// Bit mask of weekdays, bit 0 = Sunday.
  public var days: Int
  /// Minutes from midnight. An end at or before the start runs into the next day.
  public var start: Int
  public var end: Int
  public var enabled: Bool
  /// A range the person added: its name and days can change, and it can be removed.
  public var extra: Bool
  public init(name: String, days: Int, start: Int, end: Int, enabled: Bool, extra: Bool) {
    (self.name, self.days, self.start, self.end) = (name, days, start, end)
    (self.enabled, self.extra) = (enabled, extra)
  }
}

public let waitMs = 5 * minuteMs
/// The fixed deal when Sol can't be reached: 5 minutes for 5.
public let offlineDeal = Offer(minutes: 5, price: 5)

/// Minutes off tomorrow for `minutes` extra now. Firmness 1 to 5 is the price of 10 minutes.
public func priceFor(_ minutes: Int, _ firmness: Int) -> Int { ceilDiv(minutes * firmness, 10) }

public func limitOn(_ changes: [LimitChange], _ day: String) -> Limit {
  changes.filter { $0.from <= day }.max { $0.from < $1.from }?.minutes
}

/// The day whose limits apply. A date set back can't reach behind the last change made (the day before
/// it starts), or behind the first limit.
public func limitDay(_ changes: [LimitChange], _ day: String) -> String {
  let from = changes.map(\.from).sorted()
  guard let first = from.first, let last = from.last else { return day }
  return max(day, first, addDays(last, -1))
}

/// The day a new limit starts: a lower one now, a raise tomorrow. `current` is today's limit.
public func changeStartsOn(_ current: Limit, _ next: Limit, _ today: String, _ raiseTomorrow: Bool) -> String {
  guard let current else { return today }
  let raise = next.map { $0 > current } ?? true
  return raise && raiseTomorrow ? addDays(today, 1) : today
}

public func afterDeals(_ limit: Limit, _ owed: Int) -> Limit { limit.map { max(0, $0 - owed) } }

/// A limit with what a sale the day before added.
public func withBonus(_ limit: Limit, _ bonus: Int) -> Limit { limit.map { min(1440, $0 + bonus) } }

/// Under this many minutes left, there is nothing to sell.
public let saleLeast = 5

/// Whole minutes that can still be used today: what the limit leaves, and no further than closing
/// time, the next focus round or midnight. Nobody sells minutes they could never use.
public func sellableMinutes(_ unused: Int, _ now: Int, _ ends: [Int?]) -> Int {
  let until = ends.compactMap { $0 }.filter { $0 > now }.reduce(urgentEnd(.day, now), min)
  return max(0, min(unused, floorDiv(until - now, minuteMs)))
}

public enum SaleTerms: Equatable, Sendable {
  case early, short
  case terms(cap: Int, opening: Int)
}

/// What Sol may pay for `left` minutes, as extra minutes tomorrow. `limit` is today's, `next` is
/// tomorrow's as set, without deals or bonuses, so bonuses can't build on each other. The blocker
/// works it out the same way (Engine.takeOffer).
public func saleTerms(_ left: Int, _ used: Int, _ limit: Int, _ next: Int) -> SaleTerms {
  if used * 2 < limit { return .early }
  let cap = min(floorDiv(left * 2, 5), next / 5, 1440 - next)
  if left < saleLeast || cap < 1 { return .short }
  return .terms(cap: cap, opening: min(cap, max(1, left / 5)))
}

private func count(_ n: Double?) -> Int? {
  guard let n, n > 0, n < 1e9, n == n.rounded() else { return nil }
  return Int(n)
}

/// Makes an untrusted offer obey the rules: at most what was asked and what tomorrow can pay
/// (`room`), a price from the rule price up to a minute per minute. Nil = nothing usable.
public func checkOffer(_ raw: RawOffer?, _ asked: Int, _ firmness: Int, _ room: Int) -> Offer? {
  guard let minutes = count(raw?.minutes), asked > 0 else { return nil }
  let m = min(minutes, asked, floorDiv(room * 10, firmness))
  if m < 1 { return nil }
  let floor = priceFor(m, firmness)
  // Fewer minutes than Sol priced: the price shrinks with them
  let scaled = count(raw?.price).map { ceilDiv($0 * m, minutes) } ?? floor
  return Offer(minutes: m, price: max(floor, min(scaled, m, room)))
}

/// Sol's sentence, unless the card has other figures: then the card's, so the two never differ.
public func wordsFor(_ text: String, _ offer: RawOffer, _ card: Offer) -> String {
  offer == RawOffer(card) ? text : "\(card.minutes) minutes, for \(card.price) off tomorrow."
}

/// What a deal costs when finished early: its share of the price for the minutes used.
public func chargeFor(_ deal: Offer, _ startedAt: Int, _ now: Int) -> Offer {
  let elapsed = now - startedAt
  // A clock moved back gets no discount.
  let used = elapsed < 0 ? deal.minutes : min(deal.minutes, ceilDiv(elapsed, minuteMs))
  return Offer(minutes: used, price: ceilDiv(deal.price * used, max(1, deal.minutes)))
}

public func waitLeft(_ notNowAt: Int, _ now: Int) -> Int {
  let left = notNowAt + waitMs - now
  return left > 0 && left <= waitMs ? left : 0
}

public func urgentEnd(_ option: UrgentOption, _ now: Int) -> Int {
  switch option {
  case .minutes(let n): now + n * minuteMs
  case .day: midnight(now, days: 1)
  }
}

/// What the block hours leave open on a weekday (0 = Sunday), in minutes from its midnight.
/// Nil = open all day, empty = blocked all day. All ranges add up.
public func windowsOn(_ rules: [HoursRule], _ weekday: Int) -> [Window]? {
  var blocked: [Window] = []
  for r in rules where r.enabled {
    let overnight = r.end <= r.start
    if r.days & (1 << weekday) != 0 { blocked.append(Window(r.start, overnight ? 1440 : r.end)) }
    // Yesterday's range that runs past midnight
    if overnight && r.days & (1 << ((weekday + 6) % 7)) != 0 { blocked.append(Window(0, r.end)) }
  }
  var open: [Window] = []
  var from = 0
  for w in blocked.sorted(by: { $0.start < $1.start }) {
    if w.start > from { open.append(Window(from, w.start)) }
    from = max(from, w.end)
  }
  if from < 1440 { open.append(Window(from, 1440)) }
  return open.first == Window(0, 1440) ? nil : open
}

public struct OpenState: Codable, Equatable, Sendable {
  public var open: Bool
  /// Now when open, and nil when every day is blocked whole.
  public var opensAt: Int?
  /// Nil when closed, or when nothing closes it within a week.
  public var closesAt: Int?
}

public func openState(_ rules: [HoursRule], _ now: Int) -> OpenState {
  let zone = localZone
  let today = floorDiv(now + offset(now, zone), dayMs)
  func at(_ day: Int, _ minute: Int) -> Int {
    var t = moment(days: today + day, minute: minute, zone)
    // A time the clocks skip over means the moment they jump.
    if localTime(t, zone).minute != minute % 1440 {
      let after = offset(t, zone)
      while offset(t - minuteMs, zone) == after { t -= minuteMs }
    }
    return t
  }
  var spans: [Window] = []
  for i in 0...7 {
    for w in windowsOn(rules, floorMod(today + i + 4, 7)) ?? [Window(0, 1440)] {
      let span = Window(at(i, w.start), at(i, w.end))
      if span.start < span.end { spans.append(span) }
    }
  }
  var merged: [Window] = []
  for s in spans.sorted(by: { $0.start < $1.start }) {
    if let last = merged.last, s.start <= last.end {
      merged[merged.count - 1].end = max(last.end, s.end)
    } else {
      merged.append(s)
    }
  }
  guard let next = merged.first(where: { $0.end > now }) else {
    return OpenState(open: false, opensAt: nil, closesAt: nil)
  }
  let open = next.start <= now
  return OpenState(open: open, opensAt: max(now, next.start), closesAt: open && next.end <= at(7, 0) ? next.end : nil)
}

public func focusWindows(_ start: Int, _ roundMinutes: Int, _ rounds: Int, breakMinutes: Int = 5) -> [Window] {
  (0..<rounds).map { i in
    let from = start + i * (roundMinutes + breakMinutes) * minuteMs
    return Window(from, from + roundMinutes * minuteMs)
  }
}

/// "Start the next round now": during a break, the remaining rounds move forward.
public func skipBreak(_ windows: [Window], _ now: Int) -> [Window] {
  guard let next = windows.firstIndex(where: { $0.start > now }), next >= 1, windows[next - 1].end <= now
  else { return windows }
  let shift = windows[next].start - now
  return windows.enumerated().map { i, w in i < next ? w : Window(w.start - shift, w.end - shift) }
}

public func cutFocus(_ windows: [Window], _ now: Int) -> [Window] {
  windows.filter { $0.start < now }.map { Window($0.start, min($0.end, now)) }
}

public func focusedMinutes(_ windows: [Window], _ now: Int) -> Int {
  windows.reduce(0) { $0 + max(0, min($1.end, now) - $1.start) } / minuteMs
}

/// Everything the blocker needs to stay right past midnight without Haggle being opened.
public struct BlockerPlan: Codable, Equatable, Sendable {
  public struct App: Codable, Equatable, Sendable {
    public var packageName: String
    public var today: Limit
    public var tomorrow: Limit
    public var later: Limit
    /// The latest deal: open between these times even when the limit is used up. Sent after it is over
    /// too, so that only an earlier end means it was finished early.
    public var extra: Window?
    public var urgent: Window?
    public var warn = false
    /// The most Sol's message may ever offer. 0 = never message.
    public var offerCap = 0
    /// False = no message on `day`. Later days go by `offerCap` alone.
    public var offerToday = false
    /// Set when today's time was sold on `day`: the bonus still standing, 0 if it is void.
    public var sold: Int?
    public init(
      packageName: String, today: Limit, tomorrow: Limit, later: Limit, extra: Window? = nil, urgent: Window? = nil,
      warn: Bool = false, offerCap: Int = 0, offerToday: Bool = false, sold: Int? = nil
    ) {
      (self.packageName, self.today, self.tomorrow, self.later) = (packageName, today, tomorrow, later)
      (self.extra, self.urgent, self.warn) = (extra, urgent, warn)
      (self.offerCap, self.offerToday, self.sold) = (offerCap, offerToday, sold)
    }
  }
  /// The day `today` is for; `tomorrow` is for `tomorrowDay`, `later` for every day after.
  public var day: String
  public var tomorrowDay: String
  public var apps: [App]
  /// The open stretches by weekday, 0 = Sunday, as `windowsOn`.
  public var openHours: [[Window]?]
  /// Times when limited apps are closed for focus.
  public var focus: [Window]
  public init(day: String, tomorrowDay: String, apps: [App], openHours: [[Window]?], focus: [Window]) {
    (self.day, self.tomorrowDay, self.apps) = (day, tomorrowDay, apps)
    (self.openHours, self.focus) = (openHours, focus)
  }
}

public struct PlanInput: Codable {
  public struct App: Codable {
    var packageName: String
    var warn: Bool
    var changes: [LimitChange]
  }
  public struct Asked: Codable {
    var kind: AskKind
    var app: String
    var day: String
    var at: Int
    var until: Int
    var price: Int
  }
  public struct Sale: Codable {
    var app: String
    var day: String
    var bonus: Int
    var voided: Bool
  }
  var now: Int
  var apps: [App]
  /// At least the deals of yesterday and today, and anything still running.
  var asks: [Asked]
  var hours: [HoursRule]
  var focus: [Window]
  /// At least yesterday's and today's sales.
  var sales: [Sale]?
  /// Sol may send messages offering to buy.
  var offers: Bool?
}

public func blockerPlan(_ input: PlanInput) -> BlockerPlan {
  let (now, asks, sales, offers) = (input.now, input.asks, input.sales ?? [], input.offers ?? false)
  let day = dayOf(now)
  func owed(_ app: String, _ on: String) -> Int {
    asks.reduce(0) { $0 + ($1.kind == .deal && $1.app == app && $1.day == on ? $1.price : 0) }
  }
  func saleOn(_ app: String, _ on: String) -> PlanInput.Sale? { sales.first { $0.app == app && $0.day == on } }
  func bonusOn(_ app: String, _ on: String) -> Int {
    saleOn(app, on).map { $0.voided ? 0 : $0.bonus } ?? 0
  }
  func latest(_ list: [PlanInput.Asked], by key: (PlanInput.Asked) -> Int) -> Window? {
    // The first of equals, as a stable sort would give
    var found: PlanInput.Asked?
    for a in list where found.map({ key(a) > key($0) }) ?? true { found = a }
    return found.map { Window($0.at, $0.until) }
  }
  return BlockerPlan(
    day: day,
    tomorrowDay: addDays(day, 1),
    apps: input.apps.map { app in
      let (pkg, changes) = (app.packageName, app.changes)
      let on = limitDay(changes, day)
      let sold = saleOn(pkg, on)
      let yesterday = addDays(on, -1)
      let limit = withBonus(afterDeals(limitOn(changes, on), owed(pkg, yesterday)), bonusOn(pkg, yesterday))
      let next = limitOn(changes, addDays(on, 1))
      // A deal or an urgent open, made today or still open
      let asked = asks.contains {
        $0.app == pkg && ($0.kind == .deal || $0.kind == .urgent) && ($0.day == on || ($0.at <= now && now < $0.until))
      }
      return BlockerPlan.App(
        packageName: pkg,
        // Sold: nothing left today
        today: sold != nil && limit != nil ? 0 : limit,
        tomorrow: withBonus(afterDeals(next, owed(pkg, on)), bonusOn(pkg, on)),
        later: limitOn(changes, addDays(on, 2)),
        extra: latest(asks.filter { $0.app == pkg && $0.kind == .deal && $0.at <= now }) { $0.at },
        urgent: latest(asks.filter { $0.app == pkg && $0.kind == .urgent && $0.at <= now && now < $0.until }) { $0.until },
        warn: app.warn,
        offerCap: offers ? next.map { max(0, min($0 / 5, 1440 - $0)) } ?? 0 : 0,
        offerToday: sold == nil && !asked && next != nil,
        sold: sold == nil ? nil : bonusOn(pkg, on)
      )
    }.filter { $0.today != nil || $0.tomorrow != nil || $0.later != nil },
    openHours: (0..<7).map { windowsOn(input.hours, $0) },
    focus: input.focus.filter { $0.end > now }
  )
}
