// What the ask, sell and setup screens say: ../../../../lib/ask.ts and setup.ts.

public let defaultLimit = 30
/// The practice chat: saves nothing, costs nothing.
public let practice = "practice"
public let openFailed = "That didn’t open. Try again."
public let termsChanged = "The terms changed. Check them, then tap again."

/// Why there is no deal, in plain words. Waiting and already open have screens of their own.
public func noDeal(_ why: Refusal) -> String {
  switch why {
  case .focus: "A focus round is running, so there’s no deal until it ends."
  case .hours: "It’s in your block hours, so there’s no deal."
  case .tomorrow: "Tomorrow has no time left to pay with."
  case .wait: "Not right now."
  case .open: "This app is already open."
  case .offer: "There’s no offer to take."
  case .sold: "You sold today’s time, so there’s no deal. Urgent still works."
  }
}

/// Why Sol can't buy what is left.
public func noSale(_ why: NoSale) -> String {
  switch why {
  case .sold: "You’ve already sold today’s time."
  case .used: "You’ve had a deal or an urgent open here today, so there’s nothing to sell."
  case .focus: "A focus round is running, so there’s nothing to sell until it ends."
  case .hours: "It’s in your block hours, so there’s nothing to sell."
  case .tomorrow: "Tomorrow can’t take extra minutes, so there’s nothing to sell."
  case .early: "Less than half of today’s limit is used, so there’s no offer yet."
  case .short: "There isn’t enough time left to sell."
  }
}

/// What the chat opens with. Held in memory, never in a link, so that a link from outside (any web page can
/// open haggle://) cannot send a message in the person's name.
public struct Opening: Equatable, Sendable {
  public var message: String?
  public var asked: String?
  public var reason: String?
  /// The message has the person's own words, not only chips
  public var typed = false
  /// A danger reply arrived after the chat was left
  public var danger = false
  public init(message: String? = nil, asked: String? = nil, reason: String? = nil, typed: Bool = false, danger: Bool = false) {
    (self.message, self.asked, self.reason, self.typed, self.danger) = (message, asked, reason, typed, danger)
  }
}

public struct Handoff: Sendable {
  private var waiting: (app: String, opening: Opening)?
  public init() {}
  public mutating func hand(_ app: String, _ opening: Opening) { waiting = (app, opening) }
  /// Does not remove it, so a render can ask twice. The chat drops it once shown.
  public func peek(_ app: String) -> Opening { waiting?.app == app ? waiting!.opening : Opening() }
  public mutating func drop() { waiting = nil }
}
