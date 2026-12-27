import Foundation

// Everything Haggle stores, all on the phone. Rules live in Deals.swift; this file only keeps records.
// The tables and the rules are those of ../../../../lib/db-store.ts. Only the app opens it: the
// extensions work from the plan it sends.

public enum Manner: String, Codable, Sendable, CaseIterable { case warm, straight, playful }

public struct Settings: Codable, Equatable, Sendable {
  /// What Haggle and Sol call them. "" until they say.
  public var name = ""
  /// The chips picked on the Goal screen.
  public internal(set) var goals: [String] = []
  /// "In your own words".
  public internal(set) var goal = ""
  public var manner = Manner.warm
  public var firmness = 3
  public var warnings = true
  public var raiseTomorrow = true
  public var solOn = true
  /// Sol may send a message offering to buy what is left of today.
  public var offers = true
  public var setupDone = false
  /// Random per install, so Sol's server can cap calls. "" until made.
  public var installId = ""
  /// End of the last finished focus session whose "done" screen was shown.
  public var focusSeen = 0
  /// Day the first app was limited.
  public internal(set) var startedDay: String?

  public init() {}
  public init(from decoder: Decoder) throws {
    let saved = try decoder.container(keyedBy: CodingKeys.self)
    func read<T: Decodable>(_ key: CodingKeys, _ standard: T) throws -> T {
      try saved.decodeIfPresent(T.self, forKey: key) ?? standard
    }
    name = try read(.name, name)
    goals = try read(.goals, goals)
    goal = try read(.goal, goal)
    manner = try read(.manner, manner)
    firmness = try read(.firmness, firmness)
    warnings = try read(.warnings, warnings)
    raiseTomorrow = try read(.raiseTomorrow, raiseTomorrow)
    solOn = try read(.solOn, solOn)
    offers = try read(.offers, offers)
    setupDone = try read(.setupDone, setupDone)
    installId = try read(.installId, installId)
    focusSeen = try read(.focusSeen, focusSeen)
    startedDay = try saved.decodeIfPresent(String.self, forKey: .startedDay)
  }
}

public struct AppState: Equatable, Sendable {
  public struct Sold: Equatable, Sendable {
    public var minutes: Int
    public var bonus: Int
    /// An urgent open took it back
    public var voided: Bool
  }
  public var packageName: String
  public var label: String
  /// This app's own "warn me" switch.
  public var warn: Bool
  /// The limit the user set that applies today, before any deal price.
  public var limit: Limit
  /// Today's limit after yesterday's deals, and tomorrow's after today's.
  public var today: Limit
  public var tomorrow: Limit
  /// The daily limit from tomorrow, before deals: what the stepper shows. Nil = stopping.
  public var set: Limit
  /// Minutes last saved for today.
  public var used: Int
  public var extraUntil: Int?
  public var urgentUntil: Int?
  /// "Not now": asking opens again at this time.
  public var waitUntil: Int?
  public var sold: Sold?
}

/// One line of "Asks and answers".
public struct Ask: Equatable, Sendable, Identifiable {
  public var id: Int
  public var kind: AskKind
  public var app: String
  public var label: String
  public var at: Int
  public var day: String
  /// What it was for, in the user's words.
  public var reason: String
  /// Sol's short reason for "not now".
  public var why: String
  /// Deal: minutes granted (used, if finished early). Left/not now: asked. Urgent: 0 = all day.
  public var minutes: Int
  /// Minutes off tomorrow.
  public var price: Int
  /// End of the extra time, the urgent open or the wait.
  public var until: Int
}

public enum Refusal: String, Sendable { case wait, open, focus, hours, tomorrow, offer, sold }

public struct Terms: Equatable, Sendable {
  public var minutes: Int
  public var price: Int
  public var until: Int
  /// `tomorrow` instead of `was`: "27 min, not 30".
  public var tomorrow: Int
  public var was: Int
  public init(minutes: Int, price: Int, until: Int, tomorrow: Int, was: Int) {
    (self.minutes, self.price, self.until, self.tomorrow, self.was) = (minutes, price, until, tomorrow, was)
  }
  /// Everything a deal card says, so nobody pays terms they were not shown.
  public func sameCard(_ b: Terms) -> Bool {
    minutes == b.minutes && price == b.price && tomorrow == b.tomorrow && was == b.was
  }
}

public enum Quote: Equatable, Sendable {
  case no(Refusal)
  case yes(Terms)
}

/// What is on the table: whatever Sol sent, or the fixed deal of the Offline screen.
public enum OfferInput: Sendable {
  case fixed
  case raw(RawOffer?)
}

/// Why Sol can't buy. `used` = a deal or urgent open today, `early` = under half used.
public enum NoSale: String, Sendable { case sold, used, focus, hours, tomorrow, early, short }

public struct Sale: Equatable, Sendable {
  /// `minutes` given up today for `bonus` more tomorrow: "48 min, not 40" is `tomorrow`, `was`.
  public var minutes: Int
  public var bonus: Int
  public var cap: Int
  public var tomorrow: Int
  public var was: Int
}

public enum SaleQuote: Equatable, Sendable {
  case no(NoSale)
  case yes(Sale)
}

public enum Taken: Equatable, Sendable {
  case yes(Ask)
  case no(Refusal)
}

public struct Note: Equatable, Sendable, Identifiable {
  public enum Source: String, Sendable { case goal, chat, you }
  public var id: Int
  public var text: String
  public var source: Source
  public var at: Int
}

public struct Focus: Equatable, Sendable {
  public var id: Int
  public var windows: [Window]
  public var note: String
  public var endedEarly: Bool
  public var running: Bool
  /// Focused minutes so far.
  public var minutes: Int
}

public struct WeekDay: Equatable, Sendable {
  public var day: String
  /// Nil unless the day is complete, or is today (so far).
  public var used: Int?
  public var limit: Limit
  /// True once a total has been saved after the day ended.
  public var complete: Bool
}

public struct Week: Equatable, Sendable {
  public var days: [WeekDay]
  public var limit: Limit
  public var average: Int?
  /// Lightest complete day.
  public var lightest: WeekDay?
  public var left: Int
  public var deals: Int
  public var urgent: Int
  public var notNow: Int
  public var firstDay: Bool
}

public struct Kept: Equatable, Sendable {
  public struct Point: Equatable, Sendable {
    public var day: String
    public var total: Int
  }
  public var total: Int
  public var since: String?
  public var series: [Point]
}

/// A record this far ahead of today means the date was set back. Further = the clock was wrong.
private let aheadDays = 31

/// Append only: a released migration is never edited. The first four are the Android app's.
private let migrations = [
  """
  CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
  CREATE TABLE apps (pkg TEXT PRIMARY KEY, label TEXT NOT NULL, warn INTEGER NOT NULL DEFAULT 1);
  CREATE TABLE limits (
    pkg TEXT NOT NULL REFERENCES apps, from_day TEXT NOT NULL,
    minutes INTEGER CHECK (minutes BETWEEN 0 AND 1440), PRIMARY KEY (pkg, from_day));
  CREATE TABLE hours (
    id INTEGER PRIMARY KEY, name TEXT NOT NULL,
    days INTEGER NOT NULL CHECK (days BETWEEN 0 AND 127),
    start_min INTEGER NOT NULL CHECK (start_min BETWEEN 0 AND 1439),
    end_min INTEGER NOT NULL CHECK (end_min BETWEEN 0 AND 1440),
    enabled INTEGER NOT NULL, extra INTEGER NOT NULL);
  CREATE TABLE asks (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN ('deal', 'left', 'notnow', 'urgent')),
    app TEXT NOT NULL, at INTEGER NOT NULL, day TEXT NOT NULL,
    reason TEXT NOT NULL, why TEXT NOT NULL,
    minutes INTEGER NOT NULL CHECK (minutes >= 0), price INTEGER NOT NULL CHECK (price >= 0),
    until INTEGER NOT NULL);
  CREATE INDEX asks_by_day ON asks (day);
  CREATE TABLE notes (
    id INTEGER PRIMARY KEY, text TEXT NOT NULL,
    source TEXT NOT NULL CHECK (source IN ('goal', 'chat', 'you')), at INTEGER NOT NULL);
  CREATE TABLE focus (
    id INTEGER PRIMARY KEY, windows TEXT NOT NULL,
    ended_early INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '');
  CREATE TABLE usage (day TEXT NOT NULL, pkg TEXT NOT NULL, minutes INTEGER NOT NULL,
    PRIMARY KEY (day, pkg));
  """,
  // When each total was saved.
  "ALTER TABLE usage ADD COLUMN at INTEGER NOT NULL DEFAULT 0;",
  // What was left of a day, sold to Sol for extra minutes the day after.
  """
  CREATE TABLE sold (
    app TEXT NOT NULL, day TEXT NOT NULL, at INTEGER NOT NULL,
    minutes INTEGER NOT NULL CHECK (minutes > 0), bonus INTEGER NOT NULL CHECK (bonus >= 0),
    PRIMARY KEY (app, day));
  """,
  // Open hours became block hours. No iPhone ever had open hours, but the steps stay the same.
  """
  UPDATE hours SET
    enabled = CASE WHEN end_min % 1440 = start_min THEN 0 ELSE enabled END,
    start_min = CASE WHEN end_min % 1440 <> start_min THEN end_min % 1440
      WHEN days = 65 THEN 1410 ELSE 1350 END,
    end_min = CASE WHEN end_min % 1440 <> start_min THEN start_min
      WHEN days = 65 THEN 540 ELSE 480 END
  WHERE extra = 0;
  UPDATE hours SET enabled = 0, start_min = 780, end_min = 840
  WHERE extra = 1 AND end_min % 1440 = start_min;
  """,
]

/// Block hours arrive switched off: nobody's apps close at night until they ask for it.
private let seedHours = [
  HoursRule(name: "Weekdays", days: 0b0111110, start: 1350, end: 480, enabled: false, extra: false),
  HoursRule(name: "Weekends", days: 0b1000001, start: 1410, end: 540, enabled: false, extra: false),
]

public struct BadInput: Error, CustomStringConvertible {
  public let description: String
}

extension DbRow {
  fileprivate func int(_ key: String) -> Int { if case .int(let n)? = self[key] { n } else { 0 } }
  fileprivate func maybe(_ key: String) -> Int? { if case .int(let n)? = self[key] { n } else { nil } }
  fileprivate func text(_ key: String) -> String { if case .text(let s)? = self[key] { s } else { "" } }
}

private func json<T: Encodable>(_ value: T) throws -> String {
  String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
}

public final class Store {
  private let db: Db

  public init(_ db: Db) throws {
    self.db = db
    try db.exec("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA secure_delete = ON;")
    let version = try first("PRAGMA user_version")?.int("user_version") ?? 0
    for v in version..<max(version, migrations.count) {
      try db.transaction {
        try db.exec(migrations[v])
        // Only a new phone has none here. Seeded after the swap to block hours, not before.
        if v == 3, try first("SELECT 1 FROM hours") == nil { try insertHours(seedHours) }
        try db.exec("PRAGMA user_version = \(v + 1)")
      }
    }
  }

  @discardableResult private func run(_ sql: String, _ params: Value...) throws -> Int { try db.run(sql, params) }
  private func first(_ sql: String, _ params: Value...) throws -> DbRow? { try db.rows(sql, params).first }
  private func all(_ sql: String, _ params: Value...) throws -> [DbRow] { try db.rows(sql, params) }
  /// All or nothing. Don't nest.
  private func tx<T>(_ work: () throws -> T) throws -> T {
    var out: T?
    try db.transaction { out = try work() }
    return out!
  }

  // ---- Settings ----

  public func settings() throws -> Settings {
    let saved = try all("SELECT key, value FROM settings").map { "\"\($0.text("key"))\":\($0.text("value"))" }
    return try JSONDecoder().decode(Settings.self, from: Data("{\(saved.joined(separator: ","))}".utf8))
  }

  private func put<T: Encodable>(_ key: String, _ value: T) throws {
    try run(
      "INSERT INTO settings VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
      .text(key), .text(json(value)))
  }

  public func saveSettings(_ edit: (inout Settings) -> Void) throws {
    let old = try settings()
    var new = old
    edit(&new)
    guard (1...5).contains(new.firmness) else { throw BadInput(description: "Firmness is 1 to 5") }
    func save<T: Encodable & Equatable>(_ key: String, _ path: KeyPath<Settings, T>) throws {
      if new[keyPath: path] != old[keyPath: path] { try put(key, new[keyPath: path]) }
    }
    try tx {
      try save("name", \.name)
      try save("manner", \.manner)
      try save("firmness", \.firmness)
      try save("warnings", \.warnings)
      try save("raiseTomorrow", \.raiseTomorrow)
      try save("solOn", \.solOn)
      try save("offers", \.offers)
      try save("setupDone", \.setupDone)
      try save("installId", \.installId)
      try save("focusSeen", \.focusSeen)
    }
  }

  public func setGoal(_ goals: [String], _ goal: String, _ now: Int) throws {
    try tx {
      try put("goals", goals)
      try put("goal", goal)
      try run("DELETE FROM notes WHERE source = 'goal'")
      let own = goal.trimmingCharacters(in: .whitespacesAndNewlines)
      let text = own.isEmpty ? goals.joined(separator: ", ") : own
      if !text.isEmpty { try run("INSERT INTO notes (text, source, at) VALUES (?, 'goal', ?)", .text(text), .int(now)) }
    }
  }

  // ---- Apps and limits ----

  private func changes(_ pkg: String) throws -> [LimitChange] {
    try all("SELECT from_day AS \"from\", minutes FROM limits WHERE pkg = ?", .text(pkg))
      .map { LimitChange(from: $0.text("from"), minutes: $0.maybe("minutes")) }
  }

  private func appRows() throws -> [(pkg: String, label: String, warn: Bool)] {
    try all("SELECT pkg, label, warn FROM apps ORDER BY rowid")
      .map { ($0.text("pkg"), $0.text("label"), $0.int("warn") != 0) }
  }

  private func applyLimit(_ pkg: String, _ minutes: Limit, _ now: Int) throws {
    let before = try changes(pkg)
    let today = limitDay(before, dayOf(now))
    let saved = try settings()
    let from = saved.setupDone ? changeStartsOn(limitOn(before, today), minutes, today, saved.raiseTomorrow) : today
    try run("DELETE FROM limits WHERE pkg = ? AND from_day >= ?", .text(pkg), .text(from))
    try run("INSERT INTO limits VALUES (?, ?, ?)", .text(pkg), .text(from), Value(minutes))
  }

  private func checkMinutes(_ minutes: Int) throws {
    guard (0...1440).contains(minutes) else { throw BadInput(description: "Not a daily limit: \(minutes)") }
  }

  /// Adds an app or, for one already limited, changes its limit.
  public func addApp(_ pkg: String, _ label: String, _ minutes: Int, _ now: Int) throws {
    try checkMinutes(minutes)
    try tx {
      try run(
        "INSERT INTO apps (pkg, label) VALUES (?, ?) ON CONFLICT (pkg) DO UPDATE SET label = excluded.label",
        .text(pkg), .text(label))
      try applyLimit(pkg, minutes, now)
      if try settings().startedDay == nil { try put("startedDay", dayOf(now)) }
    }
  }

  public func setLimit(_ pkg: String, _ minutes: Int, _ now: Int) throws {
    try checkMinutes(minutes)
    try tx { try applyLimit(pkg, minutes, now) }
  }

  /// "Stop limiting": counts as a raise, so normally from tomorrow.
  public func removeApp(_ pkg: String, _ now: Int) throws { try tx { try applyLimit(pkg, nil, now) } }

  public func setWarn(_ pkg: String, _ on: Bool) throws {
    try run("UPDATE apps SET warn = ? WHERE pkg = ?", .int(on ? 1 : 0), .text(pkg))
  }

  /// Apps limited today or tomorrow.
  public func apps(_ now: Int) throws -> [AppState] {
    let today = dayOf(now)
    let rows = try appRows()
    return try blockerPlan(now).apps.filter { $0.today != nil || $0.tomorrow != nil }.map { a in
      let row = rows.first { $0.pkg == a.packageName }!
      let wait = try latest(.notnow, a.packageName, now).map { waitLeft($0.at, now) } ?? 0
      let history = try changes(a.packageName)
      let on = limitDay(history, today)
      return AppState(
        packageName: a.packageName, label: row.label, warn: row.warn, limit: limitOn(history, on), today: a.today,
        tomorrow: a.tomorrow, set: limitOn(history, addDays(on, 1)), used: try usage(a.packageName, today)?.minutes ?? 0,
        extraUntil: a.extra.flatMap { $0.end > now ? $0.end : nil }, urgentUntil: a.urgent?.end,
        waitUntil: wait > 0 ? now + wait : nil,
        sold: try saleOn(a.packageName, on).map { .init(minutes: $0.minutes, bonus: $0.bonus, voided: $0.voided) }
      )
    }
  }

  // ---- Block hours ----

  private func insertHours(_ rules: [HoursRule]) throws {
    for r in rules {
      try run(
        "INSERT INTO hours (name, days, start_min, end_min, enabled, extra) VALUES (?, ?, ?, ?, ?, ?)",
        .text(r.name), .int(r.days), .int(r.start), .int(r.end), .int(r.enabled ? 1 : 0), .int(r.extra ? 1 : 0))
    }
  }

  public func hours() throws -> [HoursRule] {
    try all("SELECT name, days, start_min AS start, end_min AS \"end\", enabled, extra FROM hours ORDER BY id").map {
      HoursRule(
        name: $0.text("name"), days: $0.int("days"), start: $0.int("start"), end: $0.int("end"),
        enabled: $0.int("enabled") != 0, extra: $0.int("extra") != 0)
    }
  }

  /// Replaces all block-hour ranges.
  public func saveHours(_ rules: [HoursRule], _ now: Int) throws {
    for r in rules {
      // Start = end would block for 24 hours
      let times = (0...1439).contains(r.start) && (0...1440).contains(r.end) && r.start != r.end
      guard (0...127).contains(r.days), times else { throw BadInput(description: "Not block hours: \(r)") }
    }
    try tx {
      try run("DELETE FROM hours")
      try insertHours(rules)
      // Closed now: the extra time cannot be used, so only what was used is charged
      if !openState(rules, now).open { try settleRunning(now) }
    }
  }

  // ---- Asks ----

  private let askSQL = "SELECT a.*, COALESCE(p.label, a.app) AS label FROM asks a LEFT JOIN apps p ON p.pkg = a.app"

  private func ask(_ row: DbRow) -> Ask {
    Ask(
      id: row.int("id"), kind: AskKind(rawValue: row.text("kind")) ?? .left, app: row.text("app"),
      label: row.text("label"), at: row.int("at"), day: row.text("day"), reason: row.text("reason"),
      why: row.text("why"), minutes: row.int("minutes"), price: row.int("price"), until: row.int("until"))
  }
  private func askById(_ id: Int) throws -> Ask? { try first("\(askSQL) WHERE a.id = ?", .int(id)).map(ask) }
  private func latest(_ kind: AskKind, _ app: String, _ now: Int) throws -> Ask? {
    try first(
      "\(askSQL) WHERE a.kind = ? AND a.app = ? AND a.at <= ? ORDER BY a.at DESC, a.id DESC",
      .text(kind.rawValue), .text(app), .int(now)
    ).map(ask)
  }
  private func running(_ app: String, _ kind: AskKind, _ now: Int) throws -> Ask? {
    try first(
      "\(askSQL) WHERE a.kind = ? AND a.app = ? AND a.at <= ? AND a.until > ? ORDER BY a.until DESC",
      .text(kind.rawValue), .text(app), .int(now), .int(now)
    ).map(ask)
  }

  private func insertAsk(
    _ kind: AskKind, _ app: String, at: Int, reason: String, why: String = "", minutes: Int, price: Int = 0, until: Int
  ) throws -> Ask {
    let id = try run(
      "INSERT INTO asks (kind, app, at, day, reason, why, minutes, price, until) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
      .text(kind.rawValue), .text(app), .int(at), .text(dayOf(at)), .text(reason), .text(why), .int(minutes),
      .int(price), .int(until))
    guard let saved = try askById(id) else { throw DbError("The ask was not saved") }
    return saved
  }

  /// Ends a running deal now and charges only for the minutes used.
  private func settle(_ deal: Ask, _ now: Int) throws {
    let charge = chargeFor(Offer(minutes: deal.minutes, price: deal.price), deal.at, now)
    try run(
      "UPDATE asks SET minutes = ?, price = ?, until = ? WHERE id = ?",
      .int(charge.minutes), .int(charge.price), .int(now), .int(deal.id))
  }

  /// Extra time that is about to be blocked is paid for only as far as it was used.
  private func settleRunning(_ now: Int) throws {
    for deal in try all("SELECT * FROM asks WHERE kind = 'deal' AND at <= ? AND until > ?", .int(now), .int(now)) {
      try settle(ask(deal), now)
    }
  }

  // ---- Selling ----

  private struct SaleRow { var app: String, day: String, minutes: Int, bonus: Int, voided: Bool }

  /// An urgent open after a sale takes the bonus back. Worked out on reading, never stored.
  private let saleSQL = """
    SELECT s.*, EXISTS (SELECT 1 FROM asks a WHERE a.kind = 'urgent' AND a.app = s.app AND a.day = s.day) AS voided
    FROM sold s
    """
  private func sale(_ row: DbRow) -> SaleRow {
    SaleRow(
      app: row.text("app"), day: row.text("day"), minutes: row.int("minutes"), bonus: row.int("bonus"),
      voided: row.int("voided") != 0)
  }
  private func saleOn(_ pkg: String, _ day: String) throws -> SaleRow? {
    try first("\(saleSQL) WHERE s.app = ? AND s.day = ?", .text(pkg), .text(day)).map(sale)
  }
  private func bonusOn(_ pkg: String, _ day: String) throws -> Int {
    guard let sale = try saleOn(pkg, day), !sale.voided else { return 0 }
    return sale.bonus
  }

  /// Something is on record after today: the date was set back.
  private func recordAhead(_ day: String) throws -> Bool {
    let (from, to) = (Value.text(day), Value.text(addDays(day, aheadDays)))
    return try first(
      """
      SELECT day FROM asks WHERE day > ? AND day <= ?
      UNION ALL SELECT day FROM usage WHERE day > ? AND day <= ?
      UNION ALL SELECT day FROM sold WHERE day > ? AND day <= ? LIMIT 1
      """, from, to, from, to, from, to) != nil
  }

  private func owedOn(_ pkg: String, _ day: String) throws -> Int {
    try first(
      "SELECT COALESCE(SUM(price), 0) AS owed FROM asks WHERE kind = 'deal' AND app = ? AND day = ?",
      .text(pkg), .text(day))?.int("owed") ?? 0
  }

  private func usage(_ pkg: String, _ day: String) throws -> (minutes: Int, at: Int)? {
    try first("SELECT minutes, at FROM usage WHERE day = ? AND pkg = ?", .text(day), .text(pkg))
      .map { ($0.int("minutes"), $0.int("at")) }
  }

  /// The one place a sale is priced. `bonus` nil = the opening offer.
  public func quoteSale(_ pkg: String, _ bonus: Int?, _ now: Int) throws -> SaleQuote {
    let day = dayOf(now)
    if try saleOn(pkg, day) != nil { return .no(.sold) }
    let asked = try first(
      """
      SELECT id FROM asks WHERE app = ? AND kind IN ('deal', 'urgent') AND (day = ? OR (at <= ? AND until > ?))
      """, .text(pkg), .text(day), .int(now), .int(now))
    if asked != nil { return .no(.used) }
    let focusing = try focus(now)?.windows ?? []
    if focusing.contains(where: { $0.start <= now && now < $0.end }) { return .no(.focus) }
    let open = openState(try hours(), now)
    if !open.open { return .no(.hours) }
    if try recordAhead(day) { return .no(.tomorrow) }

    let history = try changes(pkg)
    let today = limitDay(history, day)
    guard let limit = limitOn(history, today), let next = limitOn(history, addDays(today, 1)) else {
      return .no(.tomorrow)
    }
    // Today's limit as the blocker has it: yesterday's deals off, yesterday's bonus on
    let yesterday = addDays(today, -1)
    let allowed = withBonus(afterDeals(limit, try owedOn(pkg, yesterday)), try bonusOn(pkg, yesterday)) ?? 0
    let used = try usage(pkg, day)?.minutes ?? 0
    let minutes = sellableMinutes(allowed - used, now, [open.closesAt] + focusing.map(\.start))
    switch saleTerms(minutes, used, allowed, next) {
    case .early: return .no(.early)
    case .short: return .no(.short)
    case .terms(let cap, let opening):
      let paid = max(1, min(bonus ?? opening, cap))
      return .yes(Sale(minutes: minutes, bonus: paid, cap: cap, tomorrow: next + paid, was: next))
    }
  }

  /// Sells it. Sold already today: nothing changes, so a double tap sells once. Nil = sold.
  public func acceptSale(_ pkg: String, _ bonus: Int, _ now: Int) throws -> NoSale? {
    try tx {
      if try saleOn(pkg, dayOf(now)) != nil { return nil }
      switch try quoteSale(pkg, bonus, now) {
      case .no(let why): return why
      case .yes(let q):
        try run(
          "INSERT INTO sold VALUES (?, ?, ?, ?, ?)",
          .text(pkg), .text(dayOf(now)), .int(now), .int(q.minutes), .int(q.bonus))
        return nil
      }
    }
  }

  /// Takes back the sale made at `now`, when the blocker could not be told.
  public func undoSale(_ pkg: String, _ now: Int) throws {
    try run("DELETE FROM sold WHERE app = ? AND day = ? AND at = ?", .text(pkg), .text(dayOf(now)), .int(now))
  }

  // ---- Deals ----

  /// The one place a deal is priced, for both showing it and taking it.
  public func quote(_ pkg: String, _ offer: OfferInput, _ asked: Int, _ now: Int) throws -> Quote {
    let day = dayOf(now)
    if try saleOn(pkg, day) != nil { return .no(.sold) }
    if let notNow = try latest(.notnow, pkg, now), waitLeft(notNow.at, now) > 0 { return .no(.wait) }
    if try running(pkg, .deal, now) != nil || running(pkg, .urgent, now) != nil { return .no(.open) }
    let focusing = try focus(now)?.windows ?? []
    if focusing.contains(where: { $0.start <= now && now < $0.end }) { return .no(.focus) }
    let open = openState(try hours(), now)
    if !open.open { return .no(.hours) }
    // With the date set back, a deal would come off a day that has already gone by.
    if try recordAhead(day) { return .no(.tomorrow) }

    let history = try changes(pkg)
    let today = limitDay(history, day)
    let limit = limitOn(history, today)
    let yesterday = addDays(today, -1)
    // Nothing to sell while the app is still open. Time has passed since the total was saved, so
    // only refuse if minutes are left even had all of it been spent in this app.
    if let usage = try usage(pkg, day), now >= usage.at,
      let allowed = withBonus(afterDeals(limit, try owedOn(pkg, yesterday)), try bonusOn(pkg, yesterday)),
      // +1: the saved total is rounded down.
      (usage.minutes + 1) * minuteMs + (now - usage.at) <= allowed * minuteMs
    {
      return .no(.open)
    }

    let next = limitOn(history, addDays(today, 1))
    let debt = try owedOn(pkg, day)
    // Sold against the smaller of the two limits, so a raise can't be bought against and undone.
    let room = limit.flatMap { l in next.map { max(0, min(l, $0) - debt) } } ?? 0
    let was = afterDeals(next, debt) ?? 0
    // Extra time is only sold if tomorrow can pay for it.
    let checked: Offer?
    switch offer {
    case .fixed:
      if room < offlineDeal.price { return .no(.tomorrow) }
      checked = offlineDeal
    case .raw(let raw):
      if room < 1 { return .no(.tomorrow) }
      checked = checkOffer(raw, asked, try settings().firmness, room)
    }
    guard let checked else { return .no(.offer) }

    // Extra time stops where block hours or the next focus round begin, and costs that much less.
    let closes = ([open.closesAt].compactMap { $0 } + focusing.map(\.start).filter { $0 > now }).min() ?? .max
    let paid = chargeFor(checked, now, min(now + checked.minutes * minuteMs, closes))
    return .yes(
      Terms(
        minutes: paid.minutes, price: paid.price, until: min(now + paid.minutes * minuteMs, closes),
        tomorrow: was - paid.price, was: was))
  }

  /// Takes a deal. While one is running it is returned again, so a double tap charges once.
  public func acceptDeal(_ pkg: String, _ offer: OfferInput, _ asked: Int, _ reason: String, _ now: Int) throws -> Taken {
    try tx {
      if let current = try running(pkg, .deal, now) { return .yes(current) }
      switch try quote(pkg, offer, asked, now) {
      case .no(let why): return .no(why)
      case .yes(let q):
        return .yes(
          try insertAsk(.deal, pkg, at: now, reason: reason, minutes: q.minutes, price: q.price, until: q.until))
      }
    }
  }

  /// "Finish early, pay less". Does nothing to a deal that is over. Nil = no such deal.
  @discardableResult public func finishEarly(_ id: Int, _ now: Int) throws -> Ask? {
    try tx {
      guard let deal = try askById(id), deal.kind == .deal else { return nil }
      if deal.at > now || now >= deal.until { return deal }
      try settle(deal, now)
      return try askById(id)
    }
  }

  /// Left without a deal: costs nothing. `asked` is 0 if they never asked.
  @discardableResult public func recordLeft(_ app: String, _ asked: Int, _ reason: String, _ now: Int) throws -> Ask {
    try tx {
      if let last = try latest(.left, app, now), now - last.at < minuteMs {
        if asked <= last.minutes { return last }
        try run("UPDATE asks SET minutes = ?, reason = ? WHERE id = ?", .int(asked), .text(reason), .int(last.id))
        return try askById(last.id) ?? last
      }
      return try insertAsk(.left, app, at: now, reason: reason, minutes: asked, until: now)
    }
  }

  @discardableResult
  public func recordNotNow(_ app: String, _ asked: Int, _ reason: String, _ why: String, _ now: Int) throws -> Ask {
    try tx {
      if let last = try latest(.notnow, app, now), waitLeft(last.at, now) > 0 { return last }
      return try insertAsk(.notnow, app, at: now, reason: reason, why: why, minutes: asked, until: now + waitMs)
    }
  }

  /// Free, at once, whatever else is going on.
  @discardableResult
  public func openUrgent(_ app: String, _ option: UrgentOption, _ now: Int, reason: String = "") throws -> Ask {
    try tx {
      let minutes = if case .minutes(let n) = option { n } else { 0 }
      if let last = try latest(.urgent, app, now), now - last.at < minuteMs, last.minutes == minutes { return last }
      return try insertAsk(.urgent, app, at: now, reason: reason, minutes: minutes, until: urgentEnd(option, now))
    }
  }

  /// Newest first.
  public func history(_ sinceDay: String) throws -> [Ask] {
    try all("\(askSQL) WHERE a.day >= ? ORDER BY a.at DESC, a.id DESC", .text(sinceDay)).map(ask)
  }

  // ---- Totals ----

  /// "Time kept": minutes asked for and then walked away from, and minutes sold less the bonus,
  /// running total by day. A voided sale counts for nothing.
  public func kept(_ now: Int) throws -> Kept {
    var total = 0
    let series = try all(
      """
      SELECT day, SUM(minutes) AS minutes FROM (
        SELECT day, minutes FROM asks WHERE kind = 'left'
        UNION ALL SELECT day, minutes - bonus FROM (\(saleSQL)) WHERE NOT voided
      ) WHERE day <= ? GROUP BY day ORDER BY day
      """, .text(dayOf(now))
    ).map { row in
      total += row.int("minutes")
      return Kept.Point(day: row.text("day"), total: total)
    }
    return Kept(total: total, since: try settings().startedDay, series: series)
  }

  /// Daily totals from the blocker, so only after they were read successfully: a limited app left
  /// out was not used. Kept for limited apps only; a total never goes down. Saving a day after it
  /// ended completes it.
  public func saveUsage(_ day: String, _ minutesByPackage: [String: Double], _ now: Int) throws {
    try tx {
      for app in try appRows() {
        let minutes = minutesByPackage[app.pkg] ?? 0
        guard minutes >= 0, minutes < 1e6, limitOn(try changes(app.pkg), day) != nil else { continue }
        try run(
          """
          INSERT INTO usage (day, pkg, minutes, at) VALUES (?, ?, ?, ?) ON CONFLICT (day, pkg)
          DO UPDATE SET minutes = MAX(minutes, excluded.minutes), at = excluded.at
          """, .text(day), .text(app.pkg), .int(Int(minutes)), .int(now))
      }
    }
  }

  /// The Week screen, Monday to Sunday.
  public func week(_ now: Int) throws -> Week {
    let today = dayOf(now)
    let monday = addDays(today, -((localTime(now).weekday + 6) % 7))
    let perApp = try appRows().map { try changes($0.pkg) }
    let days = try (0..<7).map { i in
      let day = addDays(monday, i)
      let limits = perApp.compactMap { limitOn($0, day) }
      // `saved` is the oldest save among the day's apps.
      let row = try first("SELECT SUM(minutes) AS used, MIN(at) AS saved FROM usage WHERE day = ?", .text(day))
      let complete = row?.maybe("saved").map { dayOf($0) > day } ?? false
      return WeekDay(
        day: day, used: complete || day == today ? row?.maybe("used") : nil,
        limit: limits.isEmpty ? nil : limits.reduce(0, +), complete: complete)
    }
    let counted = days.filter(\.complete)
    var counts: [String: Int] = [:]
    for row in try all(
      "SELECT kind, COUNT(*) AS n FROM asks WHERE day BETWEEN ? AND ? GROUP BY kind", .text(monday), .text(days[6].day))
    {
      counts[row.text("kind")] = row.int("n")
    }
    let started = try settings().startedDay
    let sum = counted.reduce(0) { $0 + ($1.used ?? 0) }
    return Week(
      days: days, limit: days.first { $0.day == today }?.limit,
      average: counted.isEmpty ? nil : (2 * sum + counted.count) / (2 * counted.count),
      lightest: counted.min { ($0.used ?? 0) < ($1.used ?? 0) },
      left: counts["left"] ?? 0, deals: counts["deal"] ?? 0, urgent: counts["urgent"] ?? 0,
      notNow: counts["notnow"] ?? 0, firstDay: started.map { $0 >= today } ?? true)
  }

  // ---- Notes ----

  public func notes() throws -> [Note] {
    try all("SELECT id, text, source, at FROM notes ORDER BY id").map {
      Note(id: $0.int("id"), text: $0.text("text"), source: .init(rawValue: $0.text("source")) ?? .you, at: $0.int("at"))
    }
  }

  public func addNote(_ text: String, _ source: Note.Source, _ now: Int) throws {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return }
    try run(
      "INSERT INTO notes (text, source, at) VALUES (?, ?, ?)", .text(trimmed), .text(source.rawValue), .int(now))
  }

  public func removeNote(_ id: Int) throws {
    try tx {
      if try first("SELECT id FROM notes WHERE id = ? AND source = 'goal'", .int(id)) != nil { try forgetGoal() }
      try run("DELETE FROM notes WHERE id = ?", .int(id))
    }
  }

  public func forgetNotes() throws {
    try tx {
      try forgetGoal()
      try run("DELETE FROM notes")
    }
  }

  private func forgetGoal() throws {
    try put("goals", [String]())
    try put("goal", "")
  }

  // ---- Focus ----

  /// The latest focus session, running or finished.
  public func focus(_ now: Int) throws -> Focus? {
    guard let row = try first("SELECT * FROM focus ORDER BY id DESC LIMIT 1") else { return nil }
    let windows = try JSONDecoder().decode([Window].self, from: Data(row.text("windows").utf8))
    return Focus(
      id: row.int("id"), windows: windows, note: row.text("note"), endedEarly: row.int("ended_early") != 0,
      running: windows.contains { $0.end > now }, minutes: focusedMinutes(windows, now))
  }

  /// Starting focus ends running deals, charging for the minutes used.
  @discardableResult public func startFocus(_ roundMinutes: Int, _ rounds: Int, _ now: Int) throws -> Focus {
    for n in [roundMinutes, rounds] where !(1...180).contains(n) { throw BadInput(description: "Bad focus: \(n)") }
    return try tx {
      if let current = try focus(now), current.running { return current }
      try settleRunning(now)
      try run("INSERT INTO focus (windows) VALUES (?)", .text(json(focusWindows(now, roundMinutes, rounds))))
      guard let started = try focus(now) else { throw DbError("The focus session was not saved") }
      return started
    }
  }

  /// "Start round two now".
  public func skipBreak(_ now: Int) throws {
    try tx {
      guard let current = try focus(now) else { return }
      let windows = HaggleCore.skipBreak(current.windows, now)
      if windows == current.windows { return }  // not in a break
      try settleRunning(now)
      try run("UPDATE focus SET windows = ? WHERE id = ?", .text(json(windows)), .int(current.id))
    }
  }

  public func endFocus(_ now: Int) throws {
    try tx {
      guard let current = try focus(now), current.running else { return }
      try run(
        "UPDATE focus SET windows = ?, ended_early = 1 WHERE id = ?",
        .text(json(cutFocus(current.windows, now))), .int(current.id))
    }
  }

  public func saveFocusNote(_ id: Int, _ note: String) throws {
    try run(
      "UPDATE focus SET note = ? WHERE id = ?", .text(note.trimmingCharacters(in: .whitespacesAndNewlines)), .int(id))
  }

  // ---- The blocker's copy, export and delete ----

  /// The copy the blocker needs. Send it again after any change.
  public func blockerPlan(_ now: Int) throws -> BlockerPlan {
    let saved = try settings()
    let since = addDays(dayOf(now), -1)
    return HaggleCore.blockerPlan(
      PlanInput(
        now: now,
        apps: try appRows().map {
          .init(packageName: $0.pkg, warn: saved.warnings && $0.warn, changes: try changes($0.pkg))
        },
        asks: try all("SELECT * FROM asks WHERE day >= ? OR until > ?", .text(since), .int(now)).map(ask).map {
          .init(kind: $0.kind, app: $0.app, day: $0.day, at: $0.at, until: $0.until, price: $0.price)
        },
        hours: try hours(),
        focus: try focus(now)?.windows ?? [],
        sales: try all("\(saleSQL) WHERE s.day >= ?", .text(since)).map(sale).map {
          .init(app: $0.app, day: $0.day, bonus: $0.bonus, voided: $0.voided)
        },
        offers: saved.offers && saved.solOn))
  }

  /// Everything, as readable JSON.
  public func exportData() throws -> Data {
    func plain(_ rows: [DbRow]) -> [[String: Any]] {
      rows.map { row in
        row.mapValues { value in
          switch value {
          case .int(let n): n
          case .text(let s): s
          case .null: NSNull()
          }
        }
      }
    }
    func object<T: Encodable>(_ value: T) throws -> Any {
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }
    var out: [String: Any] = ["settings": try object(settings()), "hours": try object(hours())]
    out["apps"] = plain(try all("SELECT pkg, label, warn FROM apps ORDER BY rowid"))
    for table in ["limits", "asks", "sold", "notes", "focus", "usage"] { out[table] = plain(try all("SELECT * FROM \(table)")) }
    return try JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
  }

  /// Also clear the blocker's copy.
  public func deleteAll() throws {
    try tx {
      for table in ["limits", "apps", "hours", "asks", "sold", "notes", "focus", "usage", "settings"] {
        try run("DELETE FROM \(table)")
      }
      try insertHours(seedHours)
    }
    // Empties the write-ahead log, which still holds the old rows.
    try db.exec("PRAGMA wal_checkpoint(TRUNCATE)")
  }
}
