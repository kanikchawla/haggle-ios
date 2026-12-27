import Foundation

@testable import HaggleCore

let oneMin = 60_000
let oneHour = 60 * oneMin
let ig = "com.burbn.instagram"
let kolkata = TimeZone(identifier: "Asia/Kolkata")!
let newYork = TimeZone(identifier: "America/New_York")!

/// "2026-12-26T10:00" as wall time in `zone`.
func ms(_ local: String, _ zone: TimeZone = kolkata) -> Int {
  let parts = local.split(separator: "T")
  let time = parts[1].split(separator: ":").map { Int($0)! }
  return moment(days: dayNumber(String(parts[0])), minute: time[0] * 60 + time[1], zone) + (time.count > 2 ? time[2] * 1000 : 0)
}

/// A phone: wall clock and uptime move together unless a test moves one on its own.
struct Phone {
  let zone: TimeZone
  var now: Int
  var elapsed = 1_000_000
  var boot = 1
  init(_ start: String, _ zone: TimeZone = kolkata) { (self.zone, now) = (zone, ms(start, zone)) }
  var t: Moment { Moment(now: now, elapsed: elapsed, boot: boot, zone: zone) }
  mutating func pass(_ millis: Int) {
    now += millis
    elapsed += millis
  }
  mutating func reboot(_ off: Int) {
    boot += 1
    now += off
    elapsed = 5_000
  }
}

func app(
  _ id: String = ig, _ today: Int? = 30, tomorrow: Int?? = .none, later: Int?? = .none, extra: Window? = nil,
  urgent: Window? = nil, warn: Bool = true, offerCap: Int = 0, offerToday: Bool = false, sold: Int? = nil
) -> BlockerPlan.App {
  let next = tomorrow ?? today
  return .init(
    packageName: id, today: today, tomorrow: next, later: later ?? next, extra: extra, urgent: urgent, warn: warn,
    offerCap: offerCap, offerToday: offerToday, sold: sold)
}

let openAlways: [[Window]?] = Array(repeating: nil, count: 7)
/// The same open range every day, in minutes.
func daily(_ start: Int, _ end: Int) -> [[Window]?] { Array(repeating: [Window(start, end)], count: 7) }

func plan(
  _ apps: [BlockerPlan.App] = [app()], day: String = "2026-12-26", tomorrowDay: String = "2026-12-27",
  openHours: [[Window]?] = openAlways, focus: [Window] = []
) -> BlockerPlan {
  BlockerPlan(day: day, tomorrowDay: tomorrowDay, apps: apps, openHours: openHours, focus: focus)
}

func saved<T: Codable>(_ value: T) throws -> T { try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value)) }

/// The engine and shared state change as they are asked, which `#expect` allows only through a reference.
final class Held<T> {
  var it: T
  init(_ it: T) { self.it = it }
}
extension Held where T == Engine {
  func verdict(_ id: String, _ t: Moment, _ used: Int) -> Verdict { it.verdict(id, t, used) }
  func changesAt(_ id: String, _ t: Moment, _ used: Int, _ horizon: Int = 8 * 24 * oneHour) -> Int? { it.changesAt(id, t, used, horizon) }
  func takeWarning(_ id: String, _ t: Moment, _ used: Int) -> Bool { it.takeWarning(id, t, used) }
}
extension Held where T == BlockerState {
  func closed(_ t: Moment) -> Set<String> { it.closed(t) }
  func cover(_ id: String, _ t: Moment) -> CoverWords? { it.cover(id, t)?.words }
  func fired(_ e: HaggleCore.Timer.Event, timer: String, _ t: Moment) -> BlockerState.Message? { it.fired(e, timer: timer, t) }
  func moment(now: Int, elapsed: Int, bootId: String) -> Moment { it.moment(now: now, elapsed: elapsed, bootId: bootId) }
}
