import Foundation

// Small words and numbers shared by the screens: lib/duration.ts, focus.ts, scale.ts, avatar.ts and
// components/time.ts of the Android app.

/// Minutes as the design writes them: "45 min", "2 h", "1 h 20"
public func duration(_ minutes: Double) -> String {
  let total = Int((minutes + 0.5).rounded(.down))
  let (h, m) = (total / 60, total % 60)
  if h == 0 { return "\(m) min" }
  return m == 0 ? "\(h) h" : "\(h) h \(m)"
}
public func duration(_ minutes: Int) -> String { duration(Double(minutes)) }

public func minutesWord(_ n: Int) -> String { n == 1 ? "minute" : "minutes" }

/// "Good evening" and the name, when there is one
public func withName(_ words: String, _ name: String) -> String { name.isEmpty ? words : "\(words), \(name)" }

/// How much to shrink or grow the design (412 x 892) so it fills this window the way it filled its own.
public func fitScale(_ width: Double, _ height: Double) -> Double {
  let scale = min(width / 412, height / 892)
  // Below 0.8 text gets hard to read, so the screen scrolls instead. Above 1.25 a tablet looks silly.
  return min(1.25, max(0.8, scale == 0 ? 1 : scale))
}

// ---- Focus: worked out from the stored rounds and the clock, so it is right after a restart. ----

public struct RoundState: Equatable, Sendable {
  public enum Phase: String, Sendable { case round, `break`, done }
  public var phase: Phase
  /// 1-based: the round running, or the one just finished
  public var round = 0
  public var endsAt = 0
  /// ms left of this round or break
  public var left = 0
  /// left as a share of the whole round or break, for the dial
  public var share = 0.0
  public init(phase: Phase, round: Int = 0, endsAt: Int = 0, left: Int = 0, share: Double = 0) {
    (self.phase, self.round, self.endsAt, self.left, self.share) = (phase, round, endsAt, left, share)
  }
}

public func focusState(_ rounds: [Window], _ now: Int) -> RoundState {
  guard let i = rounds.firstIndex(where: { now < $0.end }) else { return RoundState(phase: .done) }
  // A clock moved back before the first round counts as its beginning
  let resting = i > 0 && now < rounds[i].start
  let from = resting ? rounds[i - 1].end : rounds[i].start
  let endsAt = resting ? rounds[i].start : rounds[i].end
  let left = min(endsAt - now, endsAt - from)
  return RoundState(
    phase: resting ? .break : .round, round: resting ? i : i + 1, endsAt: endsAt, left: left,
    share: Double(left) / Double(endsAt - from)
  )
}

private func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

/// 18:04. Rounds up, so 0:00 only shows once the time is up.
public func countdown(_ ms: Int) -> String {
  let s = ceilDiv(max(0, ms), 1000)
  return "\(s / 60):\(two(s % 60))"
}

/// 15:25, the way the focus and deals screens write times.
public func clock(_ ms: Int) -> String {
  let minute = localTime(ms).minute
  return "\(two(minute / 60)):\(two(minute % 60))"
}

// ---- Clock words ----

public let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
public let months = [
  "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
  "December",
]

public func weekday(_ ms: Int) -> String { weekdays[localTime(ms).weekday] }

/// "26 December"
public func dayMonth(_ day: String) -> String {
  let (_, m, d) = civil(dayNumber(day))
  return "\(d) \(months[m - 1])"
}
public func dayMonth(_ ms: Int) -> String { dayMonth(dayOf(ms)) }

/// Minutes from midnight as "8:00". Past midnight wraps.
public func clockText(_ minutes: Int) -> String { "\(minutes / 60 % 24):\(two(minutes % 60))" }
public func clockAt(_ ms: Int) -> String { clockText(localTime(ms).minute) }

/// "8:30", "8.30", "830" or "8" to minutes from midnight. Nil = not a time.
public func parseTime(_ text: String) -> Int? {
  let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
  guard let found = trimmed.wholeMatch(of: #/([0-9]{1,2})(?:[:.]?([0-9]{2}))?/#) else { return nil }
  guard let hours = Int(found.1), let minutes = Int(found.2 ?? "0") else { return nil }
  return hours < 24 && minutes < 60 ? hours * 60 + minutes : nil
}

/// The block hours row: "Blocked until 8:00, from 22:30 today"
public func todayHours(_ rules: [HoursRule], _ now: Int) -> String {
  guard let open = windowsOn(rules, localTime(now).weekday) else { return "Nothing blocked today" }
  if open.isEmpty { return "Blocked all day today" }
  // Blocked is what lies between the open stretches
  let edges = [0] + open.flatMap { [$0.start, $0.end] } + [1440]
  let blocked = stride(from: 0, to: edges.count, by: 2).compactMap { i -> String? in
    let (start, end) = (edges[i], edges[i + 1])
    if end <= start { return nil }
    if start == 0 { return "until \(clockText(end))" }
    return end == 1440 ? "from \(clockText(start))" : "\(clockText(start)) to \(clockText(end))"
  }
  return "Blocked \(blocked.joined(separator: ", ")) today"
}

// ---- The face ----

/// The "beam" face of Boring Avatars 2.0.4.
/// MIT License, Copyright (c) 2021 boringdesigners, https://github.com/boringdesigners/boring-avatars
public struct Beam: Equatable, Sendable {
  public struct Move: Equatable, Sendable {
    public var x: Double, y: Double, degrees: Double
    public var scale = 1.0
  }
  public var back: String, body: String
  public var bodyRadius: Double
  public var bodyMove: Move, faceMove: Move
  public var open: Bool
  public var mouth: Int
  public var eyes: [Int]
}

private let faceColors = ["#FFD0A6", "#6CC7AC", "#F3BFA9", "#A583CF", "#FFF1E8"]

/// The same name always gets the same face.
public func beam(_ name: String) -> Beam {
  var hash: Int32 = 0
  for c in name.utf16 { hash = (hash &<< 5) &- hash &+ Int32(c) }
  let n = abs(Int(hash))
  func digit(_ at: Int) -> Int { n / [1, 10, 100, 1000][at] % 10 }
  func unit(_ range: Int, _ at: Int? = nil) -> Int { at.map { digit($0) % 2 == 0 } == true ? -(n % range) : n % range }
  func shift(_ at: Int) -> Double { Double(unit(10, at)) + (unit(10, at) < 5 ? 4 : 0) }
  let (x, y) = (shift(1), shift(2))
  // All five colours are light, so the face is always dark
  return Beam(
    back: faceColors[(n + 13) % 5], body: faceColors[n % 5],
    bodyRadius: digit(1) % 2 == 0 ? 36 : 6,
    bodyMove: .init(x: x, y: y, degrees: Double(unit(360)), scale: 1 + Double(unit(3)) / 10),
    faceMove: .init(
      x: x > 6 ? x / 2 : Double(unit(8, 1)), y: y > 6 ? y / 2 : Double(unit(7, 2)), degrees: Double(unit(10, 3))),
    open: digit(2) % 2 == 0, mouth: 19 + unit(3), eyes: [14 - unit(5), 20 + unit(5)]
  )
}
