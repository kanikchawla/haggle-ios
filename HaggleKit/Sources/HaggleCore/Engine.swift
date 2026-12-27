import Foundation

// Every rule of docs/data.md about who is closed and when: the Kotlin Engine.kt and Plan.kt. It has no
// clock of its own: time comes in with each call.

private let warnAhead = 5 * minuteMs
private let keepGrants = 500
private let offersADay = 2
/// Sol asks only while at least this many minutes are left.
private let offerLeast = 10

/// Never covered, so directions are always at hand.
public let mapsApps: Set<String> = ["com.apple.Maps", "com.google.Maps", "com.waze.iphone"]

/// One moment on the phone: the wall clock, time since boot, and which boot that is.
public struct Moment: Sendable {
  public var now: Int
  public var elapsed: Int
  public var boot: Int
  public var zone: TimeZone
  public init(now: Int, elapsed: Int, boot: Int, zone: TimeZone = localZone) {
    (self.now, self.elapsed, self.boot, self.zone) = (now, elapsed, boot, zone)
  }
}

public enum Why: Sendable { case exempt, unlimited, urgent, focus, hours, extra, limit, timeLeft }

public struct Verdict: Equatable, Sendable {
  public var why: Why
  /// The day's limit, nil when the app has none.
  public var limitMs: Int?
  public var closed: Bool { why == .focus || why == .hours || why == .limit }
}

/// What Sol's message says: the minutes left, and the extra minutes tomorrow offered for them.
public struct SellOffer: Equatable, Sendable {
  public var minutes: Int
  public var bonus: Int
}

/// A sale made today: tomorrow's limit (nil = none any more), and the bonus in it that still stands.
public struct SoldToday: Equatable, Sendable {
  public var tomorrow: Int?
  public var bonus: Int
  public init(tomorrow: Int?, bonus: Int) { (self.tomorrow, self.bonus) = (tomorrow, bonus) }
}

struct Grant: Codable, Equatable, Sendable {
  enum Kind: String, Codable, Sendable { case extra, urgent }
  let kind: Kind
  let app: String
  let from: Int
  let until: Int
  var left: Int
  var deadline: Int
  var boot: Int
  var done = false

  func leftByClock(_ now: Int) -> Int { min(max(until - now, 0), max(0, until - from)) }
  func live(_ elapsed: Int, _ onBoot: Int) -> Bool { !done && boot == onBoot && elapsed < deadline }
}

/// A list that leaves out what cannot be read, instead of failing whole.
struct Readable<T: Codable>: Codable {
  var list: [T]
  private struct Skipped: Decodable {}
  init(_ list: [T]) { self.list = list }
  init(from decoder: Decoder) throws {
    var values = try decoder.unkeyedContainer()
    list = []
    while !values.isAtEnd {
      if let value = try? values.decode(T.self) { list.append(value) } else { _ = try values.decode(Skipped.self) }
    }
  }
  func encode(to encoder: Encoder) throws { try list.encode(to: encoder) }
}

extension BlockerPlan {
  /// Nil if nothing can be made of it. Anything wrong further down is read as "not closed", so a bad plan
  /// never locks anyone out.
  func cleaned() -> BlockerPlan? {
    guard Self.isDay(day), Self.isDay(tomorrowDay) else { return nil }
    var out = self
    func whole(_ n: Int?) -> Int? { n.flatMap { $0 >= 0 && $0 <= Int(Int32.max) ? $0 : nil } }
    func span(_ w: Window?) -> Window? { w.flatMap { $0.start >= 0 && $0.start <= $0.end ? $0 : nil } }
    out.apps = apps.filter { !$0.packageName.isEmpty }.map {
      var app = $0
      (app.today, app.tomorrow, app.later) = (whole(app.today), whole(app.tomorrow), whole(app.later))
      (app.extra, app.urgent) = (span(app.extra), span(app.urgent))
      (app.offerCap, app.sold) = (whole(app.offerCap) ?? 0, whole(app.sold))
      return app
    }
    // Empty = closed all day. Any wrong range opens the whole day: dropping only that one would close more.
    let whenOpen = openHours.count == 7 ? openHours : Array(repeating: nil, count: 7)
    out.openHours = whenOpen.map { day in
      day.flatMap { ranges in
        ranges.allSatisfy { $0.start >= 0 && $0.start < 1440 && $0.end > $0.start && $0.end - $0.start <= 1440 }
          ? ranges : nil
      }
    }
    // No round lasts a day: a window that long is a mistake.
    out.focus = focus.filter { $0.start >= 0 && (1...dayMs).contains($0.end - $0.start) }
    return out
  }

  private static func isDay(_ s: String) -> Bool {
    let marks = Array(s.utf8)
    return marks.count == 10
      && marks.enumerated().allSatisfy { i, c in i == 4 || i == 7 ? c == 45 : (48...57).contains(c) }
  }
}

/// The blocker's memory: plan, grants, events, warnings and offers sent.
public struct Engine: Codable, Equatable, Sendable {
  private(set) var plan: BlockerPlan?
  private(set) var grants: [Grant] = []
  private var events: [BlockerEvent] = []
  private var warned: [String: String] = [:]
  private var offered: [String: String] = [:]
  private var nextId = 1

  public init() {}

  private enum Key: String, CodingKey { case plan, grants, events, warned, offered, nextId }

  /// Whatever cannot be read is left out.
  public init(from decoder: Decoder) throws {
    guard let c = try? decoder.container(keyedBy: Key.self) else { return }
    plan = (try? c.decode(BlockerPlan.self, forKey: .plan))?.cleaned()
    grants = (try? c.decode(Readable<Grant>.self, forKey: .grants))?.list ?? []
    events = (try? c.decode(Readable<BlockerEvent>.self, forKey: .events))?.list ?? []
    warned = (try? c.decode([String: String].self, forKey: .warned)) ?? [:]
    offered = (try? c.decode([String: String].self, forKey: .offered)) ?? [:]
    nextId = max((try? c.decode(Int.self, forKey: .nextId)) ?? 1, (events.map(\.id).max() ?? 0) + 1)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: Key.self)
    try c.encodeIfPresent(plan, forKey: .plan)
    try c.encode(grants, forKey: .grants)
    try c.encode(events, forKey: .events)
    try c.encode(warned, forKey: .warned)
    try c.encode(offered, forKey: .offered)
    try c.encode(nextId, forKey: .nextId)
  }

  public var hasPlan: Bool { plan != nil }
  public var apps: [String] { plan?.apps.map(\.packageName) ?? [] }

  private func app(_ id: String) -> BlockerPlan.App? { plan?.apps.last { $0.packageName == id } }

  /// False = that is no plan at all, and the old one stays.
  @discardableResult public mutating func setPlan(_ value: BlockerPlan, _ t: Moment) -> Bool {
    guard let next = value.cleaned() else { return false }
    plan = next
    tick(t)
    for app in next.apps {
      if let extra = app.extra { grant(.extra, app.packageName, extra, t) }
      if let urgent = app.urgent { grant(.urgent, app.packageName, urgent, t) }
    }
    return true
  }

  private mutating func grant(_ kind: Grant.Kind, _ app: String, _ span: Window, _ t: Moment) {
    if let i = grants.firstIndex(where: { $0.kind == kind && $0.app == app && $0.from == span.start }) {
      // Never longer, never back from the dead. A deal with an earlier end was finished early; an urgent
      // open only ends earlier because "all day" moved with the time zone.
      if !grants[i].done && kind == .extra && span.end < grants[i].until { finish(i) }
      return
    }
    let left = min(max(span.end - t.now, 0), span.end - span.start)
    if left == 0 { return }
    grants.append(
      Grant(kind: kind, app: app, from: span.start, until: span.end, left: left, deadline: t.elapsed + left, boot: t.boot))
    if grants.count > keepGrants { grants.removeFirst(grants.count - keepGrants) }
  }

  private mutating func finish(_ i: Int) { (grants[i].done, grants[i].left) = (true, 0) }

  /// Counts the grants down.
  public mutating func tick(_ t: Moment) {
    for i in grants.indices where !grants[i].done {
      if grants[i].boot != t.boot {
        // Time used before the restart never comes back.
        grants[i].left = min(grants[i].left, grants[i].leftByClock(t.now))
        grants[i].deadline = t.elapsed + grants[i].left
        grants[i].boot = t.boot
      }
      if t.elapsed >= grants[i].deadline { finish(i) } else { grants[i].left = grants[i].deadline - t.elapsed }
    }
  }

  /// Open or closed, and why. `used` is today's time in the app, in ms.
  public mutating func verdict(_ id: String, _ t: Moment, _ used: Int) -> Verdict {
    tick(t)
    return judge(id, t, t.now, used)
  }

  /// The verdict at `at`, which is now or later, if nothing is pressed or sent in between.
  func judge(_ id: String, _ t: Moment, _ at: Int, _ used: Int) -> Verdict {
    if mapsApps.contains(id) { return Verdict(why: .exempt) }
    guard let plan, let app = app(id) else { return Verdict(why: .unlimited) }
    let local = localTime(at, t.zone)
    guard let minutes = limit(app, on: local.day) else { return Verdict(why: .unlimited) }
    let limit = minutes * minuteMs
    let elapsed = t.elapsed + (at - t.now)
    func granted(_ kind: Grant.Kind) -> Bool {
      grants.contains { $0.kind == kind && $0.app == id && $0.live(elapsed, t.boot) }
    }
    let why: Why =
      if granted(.urgent) { .urgent }
      else if plan.focus.contains(where: { at >= $0.start && at < $0.end }) { .focus }
      else if !withinHours(plan, local) { .hours }
      else if granted(.extra) { .extra }
      else if used >= limit { .limit }
      else { .timeLeft }
    return Verdict(why: why, limitMs: limit)
  }

  private func limit(_ app: BlockerPlan.App, on day: String) -> Int? {
    guard let plan else { return nil }
    return day == plan.tomorrowDay ? app.tomorrow : day > plan.tomorrowDay ? app.later : app.today
  }

  private func withinHours(_ plan: BlockerPlan, _ local: LocalTime) -> Bool {
    guard let today = plan.openHours[local.weekday] else { return true }
    let yesterday = plan.openHours[(local.weekday + 6) % 7] ?? []
    return today.contains { local.minute >= $0.start && local.minute < $0.end }
      || yesterday.contains { local.minute < $0.end - 1440 }
  }

  /// When a closed app next opens, or an open one next closes by the clock (not by being used). Nil = not
  /// within `horizon`.
  public mutating func changesAt(_ id: String, _ t: Moment, _ used: Int, _ horizon: Int = 8 * 86_400_000) -> Int? {
    let closed = verdict(id, t, used).closed
    let day = localTime(t.now, t.zone).day
    // A later day starts with nothing used.
    return edges(id, t, horizon).first {
      judge(id, t, $0, localTime($0, t.zone).day == day ? used : 0).closed != closed
    }
  }

  /// In order, every moment up to `horizon` at which the verdict can change. One that changes nothing does
  /// no harm; a missing one would.
  func edges(_ id: String, _ t: Moment, _ horizon: Int) -> [Int] {
    let (zone, last) = (t.zone, t.now + horizon)
    var out = Set<Int>()
    for round in plan?.focus ?? [] { out.formUnion([round.start, round.end]) }
    for g in grants where g.app == id && g.live(t.elapsed, t.boot) { out.insert(t.now + g.deadline - t.elapsed) }

    // Midnight and the ends of the open stretches, read with the offset before and after: the clocks may
    // show such a time twice. Days are counted from 1970, a Thursday.
    let today = floorDiv(t.now + offset(t.now, zone), dayMs)
    for date in today - 1...today + horizon / dayMs + 2 {
      let windows = plan?.openHours[floorMod(date + 4, 7)] ?? []
      for minute in windows.flatMap({ [$0.start, $0.end] }) + [0] {
        let wall = date * dayMs + minute * minuteMs
        out.insert(wall - offset(wall - dayMs, zone))
        out.insert(wall - offset(wall + dayMs, zone))
      }
    }

    // And the moments the clocks jump, which is what a time they skip means.
    var from = t.now
    while from < last {
      var to = from + dayMs
      if offset(from, zone) != offset(to, zone) {
        var low = from
        while to - low > 1 {
          let middle = (low + to) / 2
          if offset(middle, zone) == offset(low, zone) { low = middle } else { to = middle }
        }
        out.insert(to)
      }
      from += dayMs
    }
    return out.filter { $0 > t.now && $0 <= last }.sorted()
  }

  /// True once per app per day, when the app (in front) is five minutes from closing by its limit or closing
  /// hour.
  public mutating func takeWarning(_ id: String, _ t: Moment, _ used: Int) -> Bool {
    guard app(id)?.warn == true else { return false }
    let verdict = verdict(id, t, used)
    let day = localTime(t.now, t.zone).day
    guard verdict.why == .timeLeft, let limit = verdict.limitMs, warned[id] != day else { return false }
    let byLimit = limit - used <= warnAhead
    guard byLimit || changesAt(id, t, used, warnAhead).map({ judge(id, t, $0, used).why == .hours }) == true else {
      return false
    }
    warned[id] = day
    return true
  }

  /// Sol's offer to buy what is left of the app in front, at most once an app and twice in all a day. An
  /// answer means it is counted as sent, so only ask when it can be shown. The same rules as Deals.swift.
  public mutating func takeOffer(_ id: String, _ t: Moment, _ used: Int) -> SellOffer? {
    guard let plan, let app = app(id), app.offerCap >= 1 else { return nil }
    let day = localTime(t.now, t.zone).day
    if day <= plan.day && !app.offerToday { return nil }
    if offered[id] == day || offered.values.filter({ $0 == day }).count >= offersADay { return nil }
    let verdict = verdict(id, t, used)
    guard verdict.why == .timeLeft, let limitMs = verdict.limitMs else { return nil }
    let (limit, spent) = (limitMs / minuteMs, used / minuteMs)
    if spent * 2 < limit { return nil }
    // Also an urgent open from the cover that Haggle has not heard of yet
    if grantedToday(id, day, t.zone) { return nil }
    // No further than closing time, the next focus round or midnight
    let tonight = midnight(t.now, t.zone, days: 1)
    let end = changesAt(id, t, used, tonight - t.now) ?? tonight
    let left = min(limit - spent, (end - t.now) / minuteMs)
    // Ten or more is over five minutes from any closing, so never along with the warning
    if left < offerLeast { return nil }
    offered[id] = day
    return SellOffer(minutes: left, bonus: min(left / 5, left * 2 / 5, app.offerCap))
  }

  private func grantedToday(_ id: String, _ day: String, _ zone: TimeZone, _ kind: Grant.Kind? = nil) -> Bool {
    grants.contains { $0.app == id && (kind == nil || $0.kind == kind) && localTime($0.from, zone).day == day }
  }

  /// Nil unless today's time was sold. An urgent open since takes the bonus back.
  public func soldToday(_ id: String, _ t: Moment) -> SoldToday? {
    let day = localTime(t.now, t.zone).day
    guard let plan, let app = app(id), day == plan.day, let bonus = app.sold else { return nil }
    guard let tomorrow = app.tomorrow else { return SoldToday(tomorrow: nil, bonus: 0) }
    // A sale needs no urgent open that day, so any there is came after it
    return grantedToday(id, day, t.zone, .urgent)
      ? SoldToday(tomorrow: tomorrow - bonus, bonus: 0) : SoldToday(tomorrow: tomorrow, bonus: bonus)
  }

  /// "Leave it for today" on the cover.
  public mutating func left(_ id: String, _ t: Moment) { event(.left, id, t.now, nil) }

  /// A choice under "It's urgent": the grant and the event share one time.
  public mutating func urgent(_ id: String, _ option: UrgentOption, _ t: Moment) {
    tick(t)
    let (until, minutes): (Int, Int) =
      switch option {
      case .minutes(let m): (t.now + m * minuteMs, m)
      case .day: (midnight(t.now, t.zone, days: 1), 0)
      }
    grant(.urgent, id, Window(t.now, until), t)
    event(.urgent, id, t.now, minutes)
  }

  private mutating func event(_ kind: BlockerEvent.Kind, _ id: String, _ at: Int, _ minutes: Int?) {
    events.append(BlockerEvent(id: nextId, packageName: id, at: at, kind: kind, minutes: minutes))
    nextId += 1
  }

  /// Oldest first.
  public func readEvents() -> [BlockerEvent] { events }
  public mutating func ack(_ upTo: Int) { events.removeAll { $0.id <= upTo } }

  /// The app's limit in minutes `days` from today.
  func limit(_ id: String, _ t: Moment, days: Int = 0) -> Int? {
    app(id).flatMap { limit($0, on: localTime(midnight(t.now, t.zone, days: days), t.zone).day) }
  }
  func warns(_ id: String) -> Bool { app(id)?.warn == true }
  func offers(_ id: String) -> Bool { (app(id)?.offerCap ?? 0) > 0 }

  /// "Delete my data". Ids keep counting, so none is ever used twice.
  public mutating func clear() {
    let next = nextId
    self = Engine()
    nextId = next
  }
}
