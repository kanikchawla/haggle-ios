import Foundation

// iPhone only. Android looks at the app in front every second. Here nothing of ours runs by itself: iOS
// wakes an extension when a timer starts or an app reaches some minutes of use, and never more often. So
// everything that can close or open an app is planned ahead, and each wake-up plans again.

public struct Timer: Equatable, Sendable {
  /// iOS refuses more timers than this for one app, and shorter ones.
  public static let most = 20
  public static let shortest = 15 * minuteMs

  public struct Event: Equatable, Hashable, Sendable {
    public enum Kind: String, Sendable { case limit, warn, offer, closing }
    public var kind: Kind
    public var app: String
    /// Fires once the app was used this long inside the timer.
    public var minutes: Int
    public init(_ kind: Kind, _ app: String, _ minutes: Int) { (self.kind, self.app, self.minutes) = (kind, app, minutes) }

    public var name: String { "\(kind.rawValue)|\(minutes)|\(app)" }
    public init?(name: String) {
      let parts = name.split(separator: "|", maxSplits: 2).map(String.init)
      guard parts.count == 3, let kind = Kind(rawValue: parts[0]), let minutes = Int(parts[1]) else { return nil }
      self.init(kind, parts[2], minutes)
    }
  }

  public var name: String
  public var start: Int
  public var end: Int
  public var events: [Event] = []
  /// A day's timer counts from midnight, also when it is started late.
  public var wholeDay: Bool { name.hasPrefix("day.") }
  /// The day whose minutes its events count, for a whole-day timer.
  public static func day(of name: String) -> String? { name.hasPrefix("day.") ? String(name.dropFirst(4)) : nil }
  /// Changes exactly when the timer has to be started again.
  public var signature: String { "\(start)-\(end) " + events.map(\.name).sorted().joined(separator: ",") }
}

extension Engine {
  private static let days = 3
  private static let edgesAhead = 8

  /// Everything iOS has to wake us for, from now on.
  public mutating func timers(_ t: Moment) -> [Timer] {
    tick(t)
    guard hasPlan else { return [] }
    let apps = apps.filter { !mapsApps.contains($0) }
    var out: [Timer] = []

    // Minutes used. A few days ahead, so that a phone left alone still closes apps after midnight.
    for n in 0..<Self.days {
      let start = midnight(t.now, t.zone, days: n)
      let events = apps.flatMap { app -> [Timer.Event] in
        guard let limit = limit(app, t, days: n), limit > 0 else { return [] }
        var events = [Timer.Event(.limit, app, limit)]
        // At five minutes or less it is due from the first one
        if warns(app), limit > 1 { events.append(.init(.warn, app, max(1, limit - 5))) }
        if offers(app), limit >= 20 { events.append(.init(.offer, app, (limit + 1) / 2)) }
        return events
      }
      let day = localTime(start, t.zone).day
      out.append(Timer(name: "day.\(day)", start: start, end: midnight(t.now, t.zone, days: n + 1) - 1000, events: events))
    }

    // Moments of the clock. A timer lasts at least 15 minutes, but its start is on time: so a five
    // minute deal ends at the start of the next timer.
    var edges = Set<Int>()
    var closings: [Int: [Timer.Event]] = [:]
    for app in apps {
      for at in self.edges(app, t, Self.days * dayMs) {
        // Whatever is used by then: nothing, or all of it
        guard [0, Int.max].contains(where: { judge(app, t, at - 1, $0) != judge(app, t, at, $0) }) else { continue }
        edges.insert(at)
        if warns(app), judge(app, t, at - 1, 0).why == .timeLeft, judge(app, t, at, 0).why == .hours {
          closings[at, default: []].append(.init(.closing, app, 1))
        }
      }
    }
    // Midnight has a day's timer already
    let midnights = Set((0...Self.days).map { midnight(t.now, t.zone, days: $0) })
    for at in edges.subtracting(midnights).sorted().prefix(Self.edgesAhead) {
      out.append(Timer(name: "edge.\(at)", start: at, end: at + Timer.shortest + minuteMs))
    }
    // "Closes soon", for whoever is still in the app five minutes before
    for (at, events) in closings.sorted(by: { $0.key < $1.key }).prefix(2) {
      let start = at - 5 * minuteMs
      out.append(Timer(name: "closing.\(at)", start: start, end: start + Timer.shortest + minuteMs, events: events))
    }
    return out
  }
}

/// What the app and its extensions share: the engine, and what is known of today's use.
public struct BlockerState: Codable, Equatable, Sendable {
  public var engine = Engine()
  /// Off until setup is finished, and after "delete my data": the plan is kept, but nothing closes.
  public var on = false
  /// Minutes known to be used, by day and app. A threshold can fire before the total catches up, and an
  /// extension cannot read the total at all.
  public private(set) var used: [String: [String: Double]] = [:]
  /// The timers now running, by name, with their signatures.
  public var running: [String: String] = [:]
  public var labels: [String: String] = [:]
  /// Time since boot when last saved, and a count of boots.
  public private(set) var boot = 0
  public private(set) var bootId = ""
  public private(set) var elapsed = 0
  public var notifications = true
  /// Where the app should go when it next opens, set by the cover.
  public var route: String?
  public var routeAt = 0

  public init() {}

  private enum Key: String, CodingKey {
    case engine, on, used, running, labels, boot, bootId, elapsed, notifications, route, routeAt
  }
  public init(from decoder: Decoder) throws {
    guard let c = try? decoder.container(keyedBy: Key.self) else { return }
    engine = (try? c.decode(Engine.self, forKey: .engine)) ?? Engine()
    on = (try? c.decode(Bool.self, forKey: .on)) ?? false
    used = (try? c.decode([String: [String: Double]].self, forKey: .used)) ?? [:]
    running = (try? c.decode([String: String].self, forKey: .running)) ?? [:]
    labels = (try? c.decode([String: String].self, forKey: .labels)) ?? [:]
    boot = (try? c.decode(Int.self, forKey: .boot)) ?? 0
    bootId = (try? c.decode(String.self, forKey: .bootId)) ?? ""
    elapsed = (try? c.decode(Int.self, forKey: .elapsed)) ?? 0
    notifications = (try? c.decode(Bool.self, forKey: .notifications)) ?? true
    route = try? c.decode(String.self, forKey: .route)
    routeAt = (try? c.decode(Int.self, forKey: .routeAt)) ?? 0
  }

  /// The moment this is, counting a new boot when there was one.
  public mutating func moment(now: Int, elapsed: Int, bootId: String, zone: TimeZone = localZone) -> Moment {
    if boot == 0 || bootId != self.bootId || elapsed < self.elapsed { boot += 1 }
    (self.bootId, self.elapsed) = (bootId, elapsed)
    return Moment(now: now, elapsed: elapsed, boot: boot, zone: zone)
  }

  /// Use only grows within a day, so the larger of two readings is the newer.
  public mutating func sawUse(_ app: String, _ minutes: Double, on day: String) {
    used[day, default: [:]][app] = max(used[day]?[app] ?? 0, minutes)
    for old in used.keys.sorted().dropLast(3) { used[old] = nil }
  }

  /// Today's use in ms.
  public func usedToday(_ app: String, _ t: Moment) -> Int {
    Int((used[localTime(t.now, t.zone).day]?[app] ?? 0) * Double(minuteMs))
  }

  /// Every app that should have the cover now.
  public mutating func closed(_ t: Moment) -> Set<String> {
    engine.tick(t)
    return Set(engine.apps.filter { engine.judge($0, t, t.now, usedToday($0, t)).closed })
  }

  /// The cover's words, or nil for an app that is open.
  public mutating func cover(_ app: String, _ t: Moment) -> (words: CoverWords, why: Why)? {
    let used = usedToday(app, t)
    let verdict = engine.verdict(app, t, used)
    guard verdict.closed, let limit = verdict.limitMs else { return nil }
    let words = coverWords(
      labels[app] ?? "This app", verdict.why, used: used, limit: limit, backAt: engine.changesAt(app, t, used),
      now: t.now, zone: t.zone, sold: engine.soldToday(app, t))
    return (words, verdict.why)
  }

  public enum Message: Equatable, Sendable {
    case warning(app: String)
    case offer(app: String, SellOffer)
  }

  /// A timer's event fired: what to tell the person, if anything.
  public mutating func fired(_ event: Timer.Event, timer: String, _ t: Moment) -> Message? {
    let today = localTime(t.now, t.zone).day
    if let day = Timer.day(of: timer) {
      sawUse(event.app, Double(event.minutes), on: day)
      // Late, for a day that is over
      if day != today { return nil }
    }
    guard notifications else { return nil }
    let used = usedToday(event.app, t)
    switch event.kind {
    case .limit: return nil
    case .warn, .closing: return engine.takeWarning(event.app, t, used) ? .warning(app: event.app) : nil
    case .offer: return engine.takeOffer(event.app, t, used).map { .offer(app: event.app, $0) }
    }
  }

  /// "Delete my data"
  public mutating func clear() {
    engine.clear()
    (used, labels, route) = ([:], [:], nil)
  }
}
