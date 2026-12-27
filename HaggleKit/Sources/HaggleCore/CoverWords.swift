import Foundation

/// The cover's headline (plain part, then italic) and the line under it. `sold` = today's time was sold, so
/// there is nothing to ask for; `note` is what an urgent open would then cost.
public struct CoverWords: Equatable, Sendable {
  public var lead: String
  public var italic: String
  public var body: String
  public var sold = false
  public var note: String?
}

/// The title and text of Sol's offer.
public func offerWords(_ label: String, _ offer: SellOffer) -> (title: String, body: String) {
  ("Sell me your \(minutes(offer.minutes))?", "Stop \(label) now and get \(offer.bonus) extra tomorrow.")
}

public func warningWords(_ label: String) -> (title: String, body: String) {
  ("The sun’s going down", "\(label) closes soon. Finish what you came for.")
}

private func minutes(_ n: Int) -> String { "\(n) \(minutesWord(n))" }

private let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

/// " Back at 9:00 tomorrow." and the like, or "" when there is no time to give.
private func back(_ at: Int?, _ now: Int, _ zone: TimeZone) -> String {
  guard let at else { return "" }
  let then = localTime(at, zone)
  let clock = "at \(clockText(then.minute))"
  let atMidnight = then.minute == 0 && midnight(at, zone) == at
  switch then.day {
  case localTime(now, zone).day: return " Back \(clock)."
  case localTime(midnight(now, zone, days: 1), zone).day: return " Back \(atMidnight ? "" : "\(clock) ")tomorrow."
  default: return " Back on \(dayNames[then.weekday])\(atMidnight ? "" : " \(clock)")."
  }
}

/// For a closed verdict. `backAt` is Engine.changesAt.
public func coverWords(
  _ label: String, _ why: Why, used: Int, limit: Int, backAt: Int?, now: Int, zone: TimeZone = localZone,
  sold: SoldToday? = nil
) -> CoverWords {
  let note = sold.flatMap {
    $0.bonus > 0 ? "Free, but your \($0.bonus) extra \($0.bonus == 1 ? "minute goes" : "minutes go")." : nil
  }
  if let sold, why == .limit {
    let comesBack = sold.tomorrow.map { "\(label) comes back with \(minutes($0))." } ?? "\(label) is open again tomorrow."
    return CoverWords(lead: "You sold today.", italic: "Back tomorrow.", body: comesBack, sold: true, note: note)
  }
  let then = back(backAt, now, zone)
  switch why {
  case .focus: return CoverWords(lead: "\(label) is", italic: "closed for focus", body: "A focus round is on.\(then)", note: note)
  case .hours:
    return CoverWords(lead: "\(label) is", italic: "closed for now", body: "It’s in your block hours.\(then)", note: note)
  default:
    let line = limit == 0 ? "No minutes today." : "\(minutes(used / minuteMs)) used."
    return CoverWords(lead: "\(label) has", italic: "set for today", body: line + then, note: note)
  }
}
