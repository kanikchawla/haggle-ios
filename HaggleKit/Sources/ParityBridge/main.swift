// Answers ../../../Tools/parity/bridge.mjs, so that the Android app's own tests check HaggleCore.
import Foundation
import HaggleCore

typealias Object = [String: Any]
struct Failure: Error, CustomStringConvertible { let description: String }

enum Pipe {
  nonisolated(unsafe) static let input = open(1, "r")
  nonisolated(unsafe) static let output = open(2, "w")

  private static func open(_ at: Int, _ mode: String) -> UnsafeMutablePointer<FILE> {
    guard CommandLine.arguments.count == 3, let file = fopen(CommandLine.arguments[at], mode) else {
      fatalError("Run it through Tools/parity/run.sh")
    }
    return file
  }

  static func read() -> Object? {
    var line: UnsafeMutablePointer<CChar>?
    var size = 0
    defer { free(line) }
    let count = getline(&line, &size, input)
    guard count > 0, let line else { return nil }
    return try? JSONSerialization.jsonObject(with: Data(bytes: line, count: count)) as? Object
  }

  static func write(_ message: Object) {
    let data = try! JSONSerialization.data(withJSONObject: message)
    _ = data.withUnsafeBytes { fwrite($0.baseAddress, 1, data.count, output) }
    fputc(10, output)
    fflush(output)
  }

  static func question(_ message: Object) throws -> Any {
    write(message)
    guard let answer = read() else { throw Failure(description: "No answer") }
    if let error = answer["error"] as? String { throw Failure(description: error) }
    return answer["value"] ?? NSNull()
  }
}

/// The test's own database, on the other side.
final class RemoteDb: Db {
  let id: Int
  init(_ id: Int) { self.id = id }
  private func plain(_ params: [Value]) -> [Any] {
    params.map { p -> Any in
      switch p {
      case .int(let n): n
      case .text(let s): s
      case .null: NSNull()
      }
    }
  }
  func exec(_ sql: String) throws { _ = try Pipe.question(["ask": "exec", "db": id, "sql": sql]) }
  func run(_ sql: String, _ params: [Value]) throws -> Int {
    try Pipe.question(["ask": "run", "db": id, "sql": sql, "params": plain(params)]) as? Int ?? 0
  }
  func rows(_ sql: String, _ params: [Value]) throws -> [DbRow] {
    let rows = try Pipe.question(["ask": "rows", "db": id, "sql": sql, "params": plain(params)]) as? [Object] ?? []
    return rows.map { row in
      row.mapValues { ($0 as? String).map(Value.text) ?? ($0 as? Int).map { Value.int($0) } ?? .null }
    }
  }
  func transaction(_ work: () throws -> Void) throws {
    _ = try Pipe.question(["ask": "transaction", "db": id])
    var failed: Error?
    do { try work() } catch { failed = error }
    // The end of the work on our side, then the commit or rollback on the other
    _ = try? Pipe.question(failed.map { ["error": "\($0)"] } ?? ["value": NSNull()])
    if let failed { throw failed }
  }
}

var stores: [Int: Store] = [:]

struct Args {
  let list: [Any]
  func raw(_ i: Int) -> Any? { i < list.count && !(list[i] is NSNull) ? list[i] : nil }
  func int(_ i: Int) throws -> Int {
    guard let n = raw(i) as? NSNumber, n.doubleValue == n.doubleValue.rounded() else { throw Failure(description: "Not whole") }
    return n.intValue
  }
  func maybe(_ i: Int) -> Int? { (raw(i) as? NSNumber)?.intValue }
  func double(_ i: Int) -> Double { (raw(i) as? NSNumber)?.doubleValue ?? .nan }
  func text(_ i: Int) throws -> String {
    guard let s = raw(i) as? String else { throw Failure(description: "Not text") }
    return s
  }
  func get<T: Decodable>(_ i: Int, _ type: T.Type = T.self) throws -> T {
    let data = try JSONSerialization.data(withJSONObject: list[i], options: .fragmentsAllowed)
    return try JSONDecoder().decode(T.self, from: data)
  }
  func option(_ i: Int) throws -> UrgentOption { raw(i) is String ? .day : .minutes(try int(i)) }
  /// What JavaScript would make of an offer: anything that is no number counts as missing
  func offer(_ i: Int) -> OfferInput {
    if raw(i) is String { return .fixed }
    let o = raw(i) as? Object
    return .raw(o.map { RawOffer(minutes: $0["minutes"] as? Double, price: $0["price"] as? Double) })
  }
}

func plain<T: Encodable>(_ value: T) throws -> Any {
  try JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: .fragmentsAllowed)
}
func orNull(_ value: Any?) -> Any { value ?? NSNull() }
func pairs(_ list: [Window]) -> Any { list.map { [$0.start, $0.end] } }
func object(_ a: Ask) -> Object {
  [
    "id": a.id, "kind": a.kind.rawValue, "app": a.app, "label": a.label, "at": a.at, "day": a.day, "reason": a.reason,
    "why": a.why, "minutes": a.minutes, "price": a.price, "until": a.until,
  ]
}
func object(_ f: Focus) -> Object {
  [
    "id": f.id, "windows": pairs(f.windows), "note": f.note, "endedEarly": f.endedEarly, "running": f.running,
    "minutes": f.minutes,
  ]
}
func object(_ d: WeekDay) -> Object {
  ["day": d.day, "used": orNull(d.used), "limit": orNull(d.limit), "complete": d.complete]
}
func object(_ r: SolReply) -> Object {
  let offer: Object? = r.offer.map { ["minutes": orNull($0.minutes), "price": orNull($0.price)] }
  return ["kind": r.kind.rawValue, "text": r.text, "offer": orNull(offer), "bonus": orNull(r.bonus)]
}
func object(_ p: BlockerPlan) -> Object {
  let apps = p.apps.map { a -> Object in
    [
      "packageName": a.packageName, "today": orNull(a.today), "tomorrow": orNull(a.tomorrow), "later": orNull(a.later),
      "extra": orNull(a.extra.map { [$0.start, $0.end] }), "urgent": orNull(a.urgent.map { [$0.start, $0.end] }),
      "warn": a.warn, "offerCap": a.offerCap, "offerToday": a.offerToday, "sold": orNull(a.sold),
    ]
  }
  return [
    "day": p.day, "tomorrowDay": p.tomorrowDay, "apps": apps, "openHours": p.openHours.map { orNull($0.map(pairs)) },
    "focus": pairs(p.focus),
  ]
}
func settings(_ s: Settings) throws -> Object {
  var out = try plain(s) as! Object
  out["startedDay"] = orNull(s.startedDay)
  return out
}
func terms(_ q: Quote) -> Object {
  switch q {
  case .no(let why): ["ok": false, "why": why.rawValue]
  case .yes(let t): ["ok": true, "minutes": t.minutes, "price": t.price, "until": t.until, "tomorrow": t.tomorrow, "was": t.was]
  }
}

func answer(_ fn: String, _ a: Args) throws -> Any {
  switch fn {
  case "addDays": return addDays(try a.text(0), try a.int(1))
  case "afterDeals": return orNull(afterDeals(a.maybe(0), try a.int(1)))
  case "blockerPlan": return object(blockerPlan(try a.get(0)))
  case "changeStartsOn":
    return changeStartsOn(a.maybe(0), a.maybe(1), try a.text(2), a.raw(3) as? Bool ?? false)
  case "chargeFor": return try plain(chargeFor(try a.get(0), try a.int(1), try a.int(2)))
  case "checkOffer":
    guard case .raw(let raw) = a.offer(0) else { return NSNull() }
    return try checkOffer(raw, a.int(1), a.int(2), a.int(3)).map(plain) ?? NSNull()
  case "cutFocus": return pairs(cutFocus(try a.get(0), try a.int(1)))
  case "dayOf": return dayOf(try a.int(0))
  case "focusedMinutes": return focusedMinutes(try a.get(0), try a.int(1))
  case "focusWindows": return pairs(focusWindows(try a.int(0), try a.int(1), try a.int(2), breakMinutes: a.maybe(3) ?? 5))
  case "limitDay": return limitDay(try a.get(0), try a.text(1))
  case "limitOn": return orNull(limitOn(try a.get(0), try a.text(1)))
  case "openState":
    let s = openState(try a.get(0), try a.int(1))
    return ["open": s.open, "opensAt": orNull(s.opensAt), "closesAt": orNull(s.closesAt)]
  case "priceFor": return priceFor(try a.int(0), try a.int(1))
  case "saleTerms":
    switch saleTerms(try a.int(0), try a.int(1), try a.int(2), try a.int(3)) {
    case .early: return "early"
    case .short: return "short"
    case .terms(let cap, let opening): return ["cap": cap, "opening": opening]
    }
  case "sellableMinutes": return sellableMinutes(try a.int(0), try a.int(1), try a.get(2))
  case "skipBreak": return pairs(skipBreak(try a.get(0), try a.int(1)))
  case "urgentEnd": return urgentEnd(try a.option(0), try a.int(1))
  case "waitLeft": return waitLeft(try a.int(0), try a.int(1))
  case "windowsOn": return orNull(windowsOn(try a.get(0), try a.int(1)).map(pairs))
  case "wordsFor":
    guard case .raw(let raw) = a.offer(1) else { return NSNull() }
    return wordsFor(try a.text(0), raw ?? RawOffer(minutes: nil, price: nil), try a.get(2))
  case "beam":
    let b = beam(try a.text(0))
    func n(_ x: Double) -> String { x == x.rounded() ? "\(Int(x))" : "\(x)" }
    return [
      "back": b.back, "body": b.body, "bodyRadius": b.bodyRadius,
      "bodyMove":
        "translate(\(n(b.bodyMove.x)) \(n(b.bodyMove.y))) rotate(\(n(b.bodyMove.degrees)) 18 18) scale(\(n(b.bodyMove.scale)))",
      "faceMove": "translate(\(n(b.faceMove.x)) \(n(b.faceMove.y))) rotate(\(n(b.faceMove.degrees)) 18 18)",
      "open": b.open, "mouth": b.mouth, "eyes": b.eyes,
    ]
  case "isDanger": return isDanger(try a.text(0))
  case "needs": return orNull(needs(try a.text(0)))
  case "unmatchable": return unmatchable()
  case "warmUp":
    warmUp()
    return NSNull()
  case "duration": return duration(a.double(0))
  case "countdown": return countdown(try a.int(0))
  case "focusState":
    let s = focusState(try a.get(0), try a.int(1))
    if s.phase == .done { return ["phase": "done"] }
    return ["phase": s.phase.rawValue, "round": s.round, "endsAt": s.endsAt, "left": s.left, "share": s.share]
  case "fitScale": return fitScale(a.double(0), a.double(1))
  case "clockText": return clockText(try a.int(0))
  case "parseTime": return orNull(parseTime(try a.text(0)))
  case "todayHours": return todayHours(try a.get(0), try a.int(1))
  case "fit": return try plain(fit(a.get(0)))
  case "localHelp": return try plain(localHelp(a.text(0)))
  case "minutesIn": return orNull(minutesIn(try a.text(0)))
  case "parseReply":
    let data = try JSONSerialization.data(withJSONObject: a.list[0], options: .fragmentsAllowed)
    return object(try parseReply(data, selling: a.raw(1) as? Bool ?? false))
  case "sameTerms":
    func card(_ i: Int) throws -> Terms {
      let c: [String: Int] = try a.get(i)
      return Terms(minutes: c["minutes"]!, price: c["price"]!, until: 0, tomorrow: c["tomorrow"]!, was: c["was"]!)
    }
    return try card(0).sameCard(card(1))
  case "store.new":
    stores[try a.int(0)] = try Store(RemoteDb(try a.int(0)))
    return NSNull()
  default:
    guard fn.hasPrefix("store."), let store = stores[try a.int(0)] else { throw Failure(description: "No \(fn)") }
    return try answer(store, String(fn.dropFirst(6)), a)
  }
}

func answer(_ s: Store, _ fn: String, _ a: Args) throws -> Any {
  switch fn {
  case "settings": return try settings(s.settings())
  case "saveSettings":
    let patch: Object = a.raw(1) as? Object ?? [:]
    if let m = patch["manner"] as? String, Manner(rawValue: m) == nil { throw Failure(description: "Unknown manner") }
    let bools: [(String, WritableKeyPath<Settings, Bool>)] = [
      ("warnings", \.warnings), ("raiseTomorrow", \.raiseTomorrow), ("solOn", \.solOn), ("offers", \.offers),
      ("setupDone", \.setupDone),
    ]
    try s.saveSettings { x in
      if let v = patch["name"] as? String { x.name = v }
      if let v = patch["installId"] as? String { x.installId = v }
      if let v = (patch["manner"] as? String).flatMap(Manner.init) { x.manner = v }
      if let v = patch["firmness"] as? Double { x.firmness = v == v.rounded() ? Int(v) : 0 }
      if let v = patch["focusSeen"] as? Int { x.focusSeen = v }
      for (key, path) in bools { if let v = patch[key] as? Bool { x[keyPath: path] = v } }
    }
  case "setGoal": try s.setGoal(a.get(1), a.text(2), a.int(3))
  case "addApp": try s.addApp(a.text(1), a.text(2), a.int(3), a.int(4))
  case "setLimit": try s.setLimit(a.text(1), a.int(2), a.int(3))
  case "removeApp": try s.removeApp(a.text(1), a.int(2))
  case "setWarn": try s.setWarn(a.text(1), a.raw(2) as? Bool ?? false)
  case "apps":
    return try s.apps(a.int(1)).map { x -> Object in
      let sold: Object? = x.sold.map { ["minutes": $0.minutes, "bonus": $0.bonus, "voided": $0.voided] }
      return [
        "packageName": x.packageName, "label": x.label, "warn": x.warn, "limit": orNull(x.limit),
        "today": orNull(x.today), "tomorrow": orNull(x.tomorrow), "set": orNull(x.set), "used": x.used,
        "extraUntil": orNull(x.extraUntil), "urgentUntil": orNull(x.urgentUntil), "waitUntil": orNull(x.waitUntil),
        "sold": orNull(sold),
      ]
    }
  case "hours": return try plain(s.hours())
  case "saveHours": try s.saveHours(a.get(1), a.int(2))
  case "quote": return terms(try s.quote(a.text(1), a.offer(2), a.int(3), a.int(4)))
  case "acceptDeal":
    switch try s.acceptDeal(a.text(1), a.offer(2), a.int(3), a.text(4), a.int(5)) {
    case .yes(let deal): return ["ok": true, "deal": object(deal)]
    case .no(let why): return ["ok": false, "why": why.rawValue]
    }
  case "quoteSale":
    switch try s.quoteSale(a.text(1), a.maybe(2), a.int(3)) {
    case .no(let why): return ["ok": false, "why": why.rawValue]
    case .yes(let q):
      return ["ok": true, "minutes": q.minutes, "bonus": q.bonus, "cap": q.cap, "tomorrow": q.tomorrow, "was": q.was]
    }
  case "acceptSale":
    let why = try s.acceptSale(a.text(1), a.int(2), a.int(3))
    return why.map { ["ok": false, "why": $0.rawValue] as Object } ?? ["ok": true]
  case "undoSale": try s.undoSale(a.text(1), a.int(2))
  case "finishEarly": return orNull(try s.finishEarly(a.int(1), a.int(2)).map(object))
  case "recordLeft": return object(try s.recordLeft(a.text(1), a.int(2), a.text(3), a.int(4)))
  case "recordNotNow": return object(try s.recordNotNow(a.text(1), a.int(2), a.text(3), a.text(4), a.int(5)))
  case "openUrgent":
    return object(try s.openUrgent(a.text(1), a.option(2), a.int(3), reason: a.raw(4) as? String ?? ""))
  case "history": return try s.history(a.text(1)).map { object($0) }
  case "kept":
    let k = try s.kept(a.int(1))
    return ["total": k.total, "since": orNull(k.since), "series": k.series.map { ["day": $0.day, "total": $0.total] as Object }]
  case "saveUsage": try s.saveUsage(a.text(1), a.get(2), a.int(3))
  case "week":
    let w = try s.week(a.int(1))
    return [
      "days": w.days.map { object($0) }, "limit": orNull(w.limit), "average": orNull(w.average),
      "lightest": orNull(w.lightest.map { object($0) }), "left": w.left, "deals": w.deals, "urgent": w.urgent,
      "notNow": w.notNow, "firstDay": w.firstDay,
    ]
  case "notes":
    return try s.notes().map { ["id": $0.id, "text": $0.text, "source": $0.source.rawValue, "at": $0.at] as Object }
  case "addNote": try s.addNote(a.text(1), .init(rawValue: a.text(2)) ?? .you, a.int(3))
  case "removeNote": try s.removeNote(a.int(1))
  case "forgetNotes": try s.forgetNotes()
  case "focus": return orNull(try s.focus(a.int(1)).map { object($0) })
  case "startFocus": return object(try s.startFocus(a.int(1), a.int(2), a.int(3)))
  case "skipBreak": try s.skipBreak(a.int(1))
  case "endFocus": try s.endFocus(a.int(1))
  case "saveFocusNote": try s.saveFocusNote(a.int(1), a.text(2))
  case "blockerPlan": return object(try s.blockerPlan(a.int(1)))
  case "exportData":
    var out = try JSONSerialization.jsonObject(with: s.exportData()) as! Object
    out["settings"] = try settings(s.settings())
    return out
  case "deleteAll": try s.deleteAll()
  default: throw Failure(description: "No store.\(fn)")
  }
  return NSNull()
}

func ask(_ a: Args) throws -> Any {
  let request: SolRequest = try a.get(0)
  let sol = Sol(server: (a.raw(2) as? String).flatMap(URL.init), standIns: a.raw(3) as? Bool ?? false) { post in
    let body = String(decoding: post.httpBody ?? Data(), as: UTF8.self)
    let got = try Pipe.question(["ask": "fetch", "url": post.url!.absoluteString, "body": body]) as? Object ?? [:]
    let response = HTTPURLResponse(url: post.url!, statusCode: got["status"] as? Int ?? 0, httpVersion: nil, headerFields: nil)!
    return (Data((got["body"] as? String ?? "").utf8), response)
  }
  let id = try a.text(1)
  nonisolated(unsafe) var result: Result<SolReply, Error> = .failure(Failure(description: "No reply"))
  let done = DispatchSemaphore(value: 0)
  Task.detached {
    do { result = .success(try await sol.ask(request, installId: id)) } catch { result = .failure(error) }
    done.signal()
  }
  done.wait()
  return object(try result.get())
}

// Both ends must be open before either side waits
_ = (Pipe.input, Pipe.output)
while let message = Pipe.read() {
  localZone = (message["tz"] as? String).flatMap(TimeZone.init(identifier:)) ?? .autoupdatingCurrent
  let (fn, args) = (message["fn"] as? String ?? "", Args(list: message["args"] as? [Any] ?? []))
  do { Pipe.write(["value": try fn == "askSol" ? ask(args) : answer(fn, args)]) } catch { Pipe.write(["error": "\(error)"]) }
}
