import Foundation

// Talking to Sol. The request and the reply are the contract with ../../../../server, shared with the
// Android app: change all sides together.

public struct SolRequest: Codable, Equatable, Sendable {
  public struct Turn: Codable, Equatable, Sendable {
    public enum Side: String, Codable, Sendable { case you, sol }
    public var from: Side
    public var text: String
    public init(from: Side, text: String) { (self.from, self.text) = (from, text) }
  }
  public struct App: Codable, Equatable, Sendable {
    public var name: String
    public var limit: Int
    public init(name: String, limit: Int) { (self.name, self.limit) = (name, limit) }
  }
  /// Set when Sol is buying what is left of today instead: the minutes left, the most Sol may pay in
  /// extra minutes tomorrow, and the offer on the table.
  public struct Selling: Codable, Equatable, Sendable {
    public var left: Int
    public var cap: Int
    public var current: Int
    public init(left: Int, cap: Int, current: Int) { (self.left, self.cap, self.current) = (left, cap, current) }
  }
  public var message: String
  public var history: [Turn]
  public var app: App
  /// Local time with its offset, e.g. 2026-12-26T19:12:00+05:30
  public var time: String
  public var goal: String?
  public var notes: [String]
  public var manner: Manner
  public var firmness: Int
  public var selling: Selling?

  public init(
    message: String, history: [Turn], app: App, time: String, goal: String?, notes: [String], manner: Manner,
    firmness: Int, selling: Selling? = nil
  ) {
    (self.message, self.history, self.app, self.time) = (message, history, app, time)
    (self.goal, self.notes, self.manner, self.firmness, self.selling) = (goal, notes, manner, firmness, selling)
  }

  public func encode(to encoder: Encoder) throws {
    var out = encoder.container(keyedBy: CodingKeys.self)
    try out.encode(message, forKey: .message)
    try out.encode(history, forKey: .history)
    try out.encode(app, forKey: .app)
    try out.encode(time, forKey: .time)
    // The server wants the key even when there is no goal
    try out.encode(goal, forKey: .goal)
    try out.encode(notes, forKey: .notes)
    try out.encode(manner, forKey: .manner)
    try out.encode(firmness, forKey: .firmness)
    try out.encodeIfPresent(selling, forKey: .selling)
  }
}

public struct SolReply: Equatable, Sendable {
  public enum Kind: String, Sendable { case offer, notNow = "not_now", chat, danger }
  public var kind: Kind
  public var text: String
  public var offer: RawOffer?
  /// Answering `selling` only: the extra minutes offered, or nil for plain talk.
  public var bonus: Int?
}

public struct SolError: Error, CustomStringConvertible { public let description: String }

/// Fixed words, so a danger reply can never bargain, joke or make up a phone number.
public let dangerReply = SolReply(
  kind: .danger, text: "I’m glad you told me. Please reach out to someone who can help you right now.")

/// How Sol opens a chat that nobody has typed into yet.
public func opening(_ manner: Manner, _ name: String) -> String {
  let you = name.isEmpty ? "" : ", \(name)"
  return switch manner {
  case .warm: "Hi again\(you). How long, and what for?"
  case .straight: "Limit reached\(you). What do you need?"
  case .playful: "Look who’s back before sundown\(you)."
  }
}

extension String {
  /// At most `n` UTF-16 units, as the server counts, without cutting a character in half.
  func cut(_ n: Int) -> String {
    if utf16.count <= n { return self }
    var (out, length) = ("", 0)
    for c in self {
      length += c.utf16.count
      if length > n { break }
      out.append(c)
    }
    return out
  }
  public var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

private let maxBytes = 48_000

/// Cut to the server's caps (server/src/sol.ts).
public func fit(_ r: SolRequest) -> SolRequest {
  var sent = r
  sent.message = r.message.trimmed.cut(500)
  sent.history = r.history.suffix(12).map { .init(from: $0.from, text: $0.text.cut(500)) }
  sent.app.name = r.app.name.cut(60)
  sent.goal = r.goal?.cut(200)
  sent.notes = r.notes.suffix(20).map { $0.cut(200) }
  // The server also caps the whole body: the oldest goes first
  func tooBig() -> Bool { ((try? JSONEncoder().encode(sent).count) ?? 0) > maxBytes }
  while !sent.history.isEmpty, tooBig() { sent.history.removeFirst() }
  while !sent.notes.isEmpty, tooBig() { sent.notes.removeFirst() }
  return sent
}

public struct Help: Equatable, Sendable, Codable {
  public let name: String
  public let number: String
}

/// Local help, for India only: where the numbers come from is in ../../../../lib/sol.ts.
/// By time zone, not language: many phones in India are set to English (US). Elsewhere, none.
public func localHelp(_ timeZone: String) -> [Help] {
  guard timeZone == "Asia/Kolkata" || timeZone == "Asia/Calcutta" else { return [] }
  return [
    Help(name: "Emergency", number: "112"),
    Help(name: "Tele-MANAS, free mental health support, 24 hours", number: "14416"),
  ]
}

private let asks = #"\b(?:need|want|give me|gimme|get|make it)(?:\s+(?:just|only|like|about|another|maybe))*\s+"#
private let unit = #"\s*(?:more\s+)?(?:minutes?|mins?|m)\b"#
private let half = #"(?:an?\s+)?\bhalf(?:\s+an?)?[\s-]*hour\b"#
/// "in 5 minutes" is usually when something happens, not what is wanted
private let untilThen = JSRegex(#"\bin\s+(?:\d{1,3}\#(unit)|\#(half))"#, ignoreCase: true)
/// Best reading first. A bare number under 5 is more likely a price: "make it 2"
private let wanted = [
  #"\#(asks)(\d{1,3})\#(unit)"#,
  #"\#(asks)([5-9]|[1-9]\d{1,2})(?=(?:\s+more)?\s*(?:$|[.,!?;]|(?:please|pls|plz|for|to)\b))"#,
  asks + half,
  #"\b(\d{1,3})\#(unit)"#,
  half,
].map { JSRegex($0, ignoreCase: true) }

/// The minutes someone asked for in their own words: "15 more minutes" is 15.
public func minutesIn(_ text: String) -> Int? {
  let now = untilThen.replace(text, with: "")
  // The fallback: only a time "in 5 minutes" was said, as in "I'll be done in 5 minutes"
  guard let found = wanted.lazy.compactMap({ $0.first(now) }).first ?? wanted[3].first(text) else { return nil }
  // No group = half an hour
  let minutes = found.count > 1 ? found[1].flatMap { Int($0) } ?? 30 : 30
  return minutes == 0 ? nil : minutes
}

/// Throws unless the reply is well formed. The price is checked later, by the deal rules.
/// `selling`: a server that does not know about selling answers without `bonus`, and is refused.
public func parseReply(_ data: Data, selling: Bool = false) throws -> SolReply {
  let raw = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? [String: Any] ?? [:]
  let kind = (raw["kind"] as? String).flatMap(SolReply.Kind.init)
  let words = (raw["text"] as? String)?.trimmed.cut(600) ?? ""
  // Never lose a danger flag over a badly formed rest
  if kind == .danger { return SolReply(kind: .danger, text: words) }
  guard let kind, !words.isEmpty else { throw SolError(description: "Sol sent a bad reply") }
  func number(_ value: Any?) -> Double? {
    guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
    return n.doubleValue
  }
  func whole(_ value: Any?) -> Double? { number(value).flatMap { $0 >= 1 && $0 == $0.rounded() && $0 < 1e9 ? $0 : nil } }
  if selling {
    if kind == .chat, raw["bonus"] is NSNull { return SolReply(kind: kind, text: words) }
    if kind == .offer, let bonus = whole(raw["bonus"]) { return SolReply(kind: kind, text: words, bonus: Int(bonus)) }
    throw SolError(description: "Sol sent a bad reply")
  }
  if kind != .offer { return SolReply(kind: kind, text: words) }
  let offer = raw["offer"] as? [String: Any] ?? [:]
  guard let minutes = whole(offer["minutes"]), let price = number(offer["price"]) else {
    throw SolError(description: "Sol sent a bad offer")
  }
  return SolReply(kind: kind, text: words, offer: RawOffer(minutes: minutes, price: price))
}

public struct Sol: Sendable {
  public typealias Send = @Sendable (URLRequest) async throws -> (Data, URLResponse)
  /// Where the server is, or nil when this build has none.
  let server: URL?
  /// Made-up replies when there is no server. Never in a release: that shows Offline instead.
  let standIns: Bool
  let send: Send

  public init(server: URL?, standIns: Bool, send: @escaping Send = Sol.network) {
    (self.server, self.standIns, self.send) = (server, standIns, send)
  }

  private static let session: URLSession = {
    let settings = URLSessionConfiguration.ephemeral
    settings.timeoutIntervalForRequest = 12
    settings.timeoutIntervalForResource = 12
    settings.waitsForConnectivity = false
    return URLSession(configuration: settings)
  }()
  public static let network: Send = { try await session.data(for: $0) }

  /// Throws on any failure, and the screen then shows Offline.
  public func ask(_ request: SolRequest, installId: String) async throws -> SolReply {
    if isDanger(request.message) { return dangerReply }
    guard let server else {
      if !standIns { throw SolError(description: "No Sol server") }
      return standIn(request)
    }
    var post = URLRequest(url: server.appending(path: "sol"))
    post.httpMethod = "POST"
    post.setValue("application/json", forHTTPHeaderField: "content-type")
    post.setValue(installId, forHTTPHeaderField: "x-install-id")
    post.httpBody = try JSONEncoder().encode(fit(request))
    let (data, response) = try await send(post)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw SolError(description: "Sol answered \(status)") }
    return try parseReply(data, selling: request.selling != nil)
  }
}

// ---- STAND-IN replies, not an AI. Used only in test builds without a server address. ----

private func standIn(_ r: SolRequest) -> SolReply {
  if let selling = r.selling {
    // Halfway to the most there is, each time
    let bonus = (selling.current + selling.cap + 1) / 2
    return SolReply(
      kind: .offer, text: bonus == selling.cap ? "\(bonus). That’s my last word." : "I can do \(bonus).", bonus: bonus)
  }
  let hour = Int(r.time.dropFirst(11).prefix(2)) ?? 12
  if hour >= 23 || hour < 5 {
    let text =
      switch r.manner {
      case .warm: (r.goal ?? "").isEmpty ? "It’s late. Go on, rest." : "You told me: \(r.goal ?? ""). Go on, rest."
      case .straight: "No. Ask again in 5 minutes."
      case .playful: "The reels are asleep. So should you be."
      }
    return SolReply(kind: .notNow, text: text)
  }
  let earlier = r.history.last { $0.from == .you && minutesIn($0.text) != nil }.flatMap { minutesIn($0.text) }
  let asked = minutesIn(r.message) ?? earlier ?? 10
  let minutes = min(asked, 10)
  let price = priceFor(minutes, r.firmness)
  let bargaining = JSRegex(#"\boff\b"#, ignoreCase: true).matches(r.message)
  let text =
    switch r.manner {
    case .warm: bargaining ? "Make it \(price) and we’re good." : "Okay, go on. \(minutes) should do it."
    case .straight: bargaining ? "\(price) off tomorrow. That’s the price." : "\(minutes) now, \(price) off tomorrow."
    case .playful:
      bargaining
        ? "Nice try. \(price) and it’s a deal."
        : asked > minutes ? "\(asked)? Bold. I’ll give you \(minutes)." : "\(minutes)? Fine, it’s yours."
    }
  return SolReply(kind: .offer, text: text, offer: RawOffer(Offer(minutes: minutes, price: price)))
}
