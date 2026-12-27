import Foundation
import Testing

@testable import HaggleCore

struct Seeded: RandomNumberGenerator {
  var state: UInt64
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}

/// The slow, obvious answer: every whole minute and every grant or focus end, in order.
private func walk(_ engine: Engine, _ t: Moment, _ used: Int, _ edges: [Int], _ horizon: Int) -> Int? {
  var copy = engine
  let closed = copy.verdict(ig, t, used).closed
  let day = localTime(t.now, t.zone).day
  var at = t.now
  while true {
    let minute = (floorDiv(at, oneMin) + 1) * oneMin
    at = min(minute, edges.filter { $0 > at }.min() ?? minute)
    if at - t.now > horizon { return nil }
    var then = t
    (then.now, then.elapsed) = (at, t.elapsed + at - t.now)
    if copy.verdict(ig, then, localTime(at, t.zone).day == day ? used : 0).closed != closed { return at }
  }
}

@Suite struct ChangesAtTests {
  // Zones with whole-hour, half-hour and midnight clock changes, and the days they make them.
  static let zones: [(String, [String])] = [
    ("Asia/Kolkata", ["2026-12-26"]), ("Asia/Kathmandu", ["2026-06-30"]),
    ("America/New_York", ["2026-03-08", "2026-11-01"]), ("America/Santiago", ["2026-04-05", "2026-09-06"]),
    ("Australia/Lord_Howe", ["2026-04-05", "2026-10-04"]), ("America/Havana", ["2026-03-08", "2026-11-01"]),
  ]

  @Test(arguments: 0..<8) func theSameAnswerAsWalkingEveryMinute(part: Int) {
    for run in stride(from: part, to: 400, by: 8) {
      var random = Seeded(state: UInt64(run))
      func int(_ range: Range<Int>) -> Int { Int.random(in: range, using: &random) }
      let (id, days) = Self.zones[run % Self.zones.count]
      let zone = TimeZone(identifier: id)!
      let now = ms("\(days[int(0..<days.count)])T12:00", zone) + int(-48 * oneHour..<48 * oneHour)
      let t = Moment(now: now, elapsed: 1_000_000, boot: 1, zone: zone)
      func window() -> Window {
        let start = int(0..<2) == 0 ? int(0..<1440) : int(0..<240)
        return Window(start, start + (int(0..<2) == 0 ? int(1..<1441) : int(1..<180)))
      }
      let hours: [[Window]?] =
        int(0..<4) == 0 ? openAlways : (0..<7).map { _ in int(0..<4) == 0 ? nil : (0..<int(0..<3)).map { _ in window() } }
      let focus = (0..<int(0..<3)).map { _ in
        let from = now + int(-oneHour..<30 * oneHour)
        return Window(from, from + int(1..<3 * oneHour))
      }
      let deal = int(0..<3) == 0 ? Window(now - int(0..<oneHour), now + int(1..<5 * oneHour)) : nil
      func limit() -> Int { [0, 5, 30][int(0..<3)] }
      let date = localTime(now + int(-48 * oneHour..<48 * oneHour), zone).day
      var engine = Engine()
      engine.setPlan(
        plan(
          [app(ig, limit(), tomorrow: limit(), later: limit(), extra: deal)], day: date, tomorrowDay: addDays(date, 1),
          openHours: hours, focus: focus), t)
      let used = int(0..<40 * oneMin)
      let edges = focus.flatMap { [$0.start, $0.end] } + (deal.map { [$0.end] } ?? [])
      let horizon = run % 5 == 0 ? 5 * oneMin : 8 * 24 * oneHour
      let fast = engine.changesAt(ig, t, used, horizon)
      let slow = walk(engine, t, used, edges, horizon)
      #expect(fast == slow, "run \(run) \(id) now=\(now) used=\(used)")
    }
  }
}
