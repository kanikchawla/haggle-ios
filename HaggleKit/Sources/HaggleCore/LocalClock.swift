import Foundation

// Local days and times. All times are whole milliseconds since 1970; a day is 'YYYY-MM-DD'.

public let minuteMs = 60_000
let dayMs = 86_400_000

/// The phone's zone. Tests set another one.
nonisolated(unsafe) public var localZone: TimeZone = .autoupdatingCurrent

public func nowMs() -> Int { Int((Date().timeIntervalSince1970 * 1000).rounded(.down)) }
public func date(_ ms: Int) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

func floorDiv(_ a: Int, _ b: Int) -> Int { a >= 0 ? a / b : -((-a + b - 1) / b) }
func floorMod(_ a: Int, _ b: Int) -> Int { a - floorDiv(a, b) * b }
/// For amounts that are 0 or more.
func ceilDiv(_ a: Int, _ b: Int) -> Int { a > 0 ? (a + b - 1) / b : 0 }

public struct LocalTime: Equatable, Sendable {
  public let day: String
  /// 0 = Sunday
  public let weekday: Int
  /// Minutes from midnight
  public let minute: Int
}

func offset(_ ms: Int, _ zone: TimeZone) -> Int { zone.secondsFromGMT(for: date(ms)) * 1000 }

/// Days since 1970 to a calendar date, and back (Howard Hinnant's algorithms).
func civil(_ days: Int) -> (y: Int, m: Int, d: Int) {
  let z = days + 719_468
  let era = floorDiv(z, 146_097)
  let doe = z - era * 146_097
  let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let m = mp < 10 ? mp + 3 : mp - 9
  return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
}

func dayNumber(_ y: Int, _ m: Int, _ d: Int) -> Int {
  let year = m <= 2 ? y - 1 : y
  let era = floorDiv(year, 400)
  let yoe = year - era * 400
  let doy = (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1
  return era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
}

private func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

func dayName(_ days: Int) -> String {
  let (y, m, d) = civil(days)
  return "\(String(repeating: "0", count: max(0, 4 - "\(y)".count)))\(y)-\(two(m))-\(two(d))"
}

public func dayNumber(_ day: String) -> Int {
  let parts = day.split(separator: "-").compactMap { Int($0) }
  return parts.count == 3 ? dayNumber(parts[0], parts[1], parts[2]) : 0
}

public func localTime(_ ms: Int, _ zone: TimeZone = localZone) -> LocalTime {
  let wall = ms + offset(ms, zone)
  let days = floorDiv(wall, dayMs)
  // 1970 began on a Thursday
  return LocalTime(day: dayName(days), weekday: floorMod(days + 4, 7), minute: floorMod(wall, dayMs) / minuteMs)
}

/// The moment a local wall time stands for. A time the clocks skip is read with the offset before the
/// jump, and one they show twice means the first: as JavaScript does.
func moment(days: Int, minute: Int, _ zone: TimeZone) -> Int {
  let wall = days * dayMs + minute * minuteMs
  let before = offset(wall - dayMs, zone)
  let first = wall - before
  let after = offset(first, zone)
  if after == before { return first }
  let second = wall - after
  return offset(second, zone) == after ? second : first
}

/// Local midnight `days` days from the date of `ms`.
public func midnight(_ ms: Int, _ zone: TimeZone = localZone, days: Int = 0) -> Int {
  moment(days: floorDiv(ms + offset(ms, zone), dayMs) + days, minute: 0, zone)
}

public func dayOf(_ ms: Int) -> String { localTime(ms).day }
public func addDays(_ day: String, _ n: Int) -> String { dayName(dayNumber(day) + n) }

/// 2026-12-26T19:12:00+05:30
public func localISO(_ ms: Int, _ zone: TimeZone = localZone) -> String {
  let shift = offset(ms, zone) / 60_000
  let wall = ms + shift * 60_000
  let second = floorMod(wall, dayMs) / 1000
  let time = "\(two(second / 3600)):\(two(second / 60 % 60)):\(two(second % 60))"
  let sign = shift < 0 ? "-" : "+"
  return "\(dayName(floorDiv(wall, dayMs)))T\(time)\(sign)\(two(abs(shift) / 60)):\(two(abs(shift) % 60))"
}
