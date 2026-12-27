import Foundation

// The one way between the store and the blocker: ../../../../lib/blocker.ts and take.ts.

/// Something that happened on the cover while Haggle was closed.
public struct BlockerEvent: Codable, Equatable, Sendable {
  public enum Kind: String, Codable, Sendable { case left, urgent }
  public var id: Int
  public var packageName: String
  public var at: Int
  public var kind: Kind
  /// Urgent only: minutes, 0 = the rest of the day.
  public var minutes: Int?
  public init(id: Int, packageName: String, at: Int, kind: Kind, minutes: Int? = nil) {
    (self.id, self.packageName, self.at, self.kind, self.minutes) = (id, packageName, at, kind, minutes)
  }
  public var option: UrgentOption { minutes.map { $0 == 0 ? .day : .minutes($0) } ?? .day }
}

public struct Permissions: Equatable, Sendable {
  /// Screen Time is allowed: needed to close apps.
  public var screenTime: Bool
  /// Names and minutes can be read: needed to count.
  public var data: Bool
  public var notifications: Bool
  public init(screenTime: Bool, data: Bool, notifications: Bool) {
    (self.screenTime, self.data, self.notifications) = (screenTime, data, notifications)
  }
}

/// The phone side of blocking. The app has the real one; tests and previews bring their own.
@MainActor public protocol Blocker: AnyObject {
  func permissions() async -> Permissions
  /// Minutes per app since midnight.
  func todayUsage() async throws -> [String: Double]
  /// Minutes per app for each finished day from `since` on.
  func dailyUsage(since day: String) async throws -> [String: [String: Double]]
  func setPlan(_ plan: BlockerPlan) throws
  func readEvents() throws -> [BlockerEvent]
  func ackEvents(upTo id: Int) throws
  /// False when this phone can't open that app from here.
  @discardableResult func openApp(_ id: String) async -> Bool
  func start() throws
  func stop() throws
  func clear() throws
}

public func log(_ error: Error) { NSLog("Haggle: %@", String(describing: error)) }

public actor OneAtATime {
  private var last: Task<Void, Never>?
  public init() {}
  /// Runs `work` after everything asked for before it.
  public func run<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
    let before = last
    let task = Task {
      await before?.value
      return try await work()
    }
    last = Task { _ = try? await task.value }
    return try await task.value
  }
}

@MainActor
public final class BlockerSync {
  private let store: Store
  private let blocker: Blocker
  private let clock: () -> Int
  private let queue = OneAtATime()

  public init(store: Store, blocker: Blocker, clock: @escaping () -> Int = nowMs) {
    (self.store, self.blocker, self.clock) = (store, blocker, clock)
  }

  /// Always built from the clock at this moment: an older one could take back a newer deal.
  public func send() throws { try blocker.setPlan(store.blockerPlan(clock())) }

  /// Acknowledged only once saved, so nothing is lost if the app dies in between.
  private func saveEvents() throws {
    let events = try blocker.readEvents()
    for e in events {
      switch e.kind {
      case .left: try store.recordLeft(e.packageName, 0, "", e.at)
      case .urgent: try store.openUrgent(e.packageName, e.option, e.at)
      }
    }
    if let last = events.last { try blocker.ackEvents(upTo: last.id) }
  }

  private func saveFinishedDays() async throws {
    let days = try await blocker.dailyUsage(since: addDays(dayOf(clock()), -7))
    let now = clock()
    for (day, totals) in days where day < dayOf(now) { try store.saveUsage(day, totals, now) }
  }

  /// False = no usage access, which is not the same as nothing used.
  private func saveToday() async throws -> Bool {
    guard await blocker.permissions().data else { return false }
    // Taken before the read: midnight may pass during it, and that must not complete the day
    let at = clock()
    try store.saveUsage(dayOf(at), try await blocker.todayUsage(), at)
    return true
  }

  private func run() async throws -> Bool {
    do { try saveEvents() } catch { log(error) }
    do { try await saveFinishedDays() } catch { log(error) }
    let counting: Result<Bool, Error>
    do { counting = .success(try await saveToday()) } catch { counting = .failure(error) }
    // Whatever failed, the plan still goes
    try send()
    return try counting.get()
  }

  /// Events, finished days, today, then the plan. One at a time, in the order asked for.
  @discardableResult public func refresh() async throws -> Bool { try await queue.run { try await self.run() } }

  /// Sends the plan first, so the app is open when it arrives. False = the person must go there.
  public func launch(_ id: String) async throws -> Bool {
    try send()
    return await blocker.openApp(id)
  }

  public func clear() throws {
    try blocker.stop()
    try blocker.clear()
  }
}

public let notOpened = "That didn’t open, and nothing was charged. Try again."
public let notSold = "That didn’t go through, and nothing was sold. Try again."
public let noAccess = "Screen Time access is off, so there’s no deal. Urgent still works."
public let unreadable = "Today’s use can’t be read, so there’s no deal. Urgent still works."

/// Why nothing can be sold, or nil. `refresh` is false without usage access, throws if unread.
@MainActor public func usageProblem(_ refresh: () async throws -> Bool) async -> String? {
  do { return try await refresh() ? nil : noAccess } catch {
    log(error)
    return unreadable
  }
}

public enum DealResult: Equatable, Sendable {
  case yes(Ask)
  case no(Refusal)
  /// The blocker could not be told, and the deal was undone.
  case blocker
}

public enum SaleResult: Equatable, Sendable {
  case yes
  case no(NoSale)
  case blocker
}

/// Takes the deal and sends the plan. A plan that fails undoes the deal: at `now` it costs 0.
public func takeDeal(
  _ store: Store, _ send: () throws -> Void, _ pkg: String, _ offer: OfferInput, _ asked: Int, _ reason: String, _ now: Int
) throws -> DealResult {
  switch try store.acceptDeal(pkg, offer, asked, reason, now) {
  case .no(let why): return .no(why)
  case .yes(let deal): return try sent(send) { try store.finishEarly(deal.id, now) } ? .yes(deal) : .blocker
  }
}

/// The same for selling what is left of today.
public func takeSale(_ store: Store, _ send: () throws -> Void, _ pkg: String, _ bonus: Int, _ now: Int) throws -> SaleResult {
  if let why = try store.acceptSale(pkg, bonus, now) { return .no(why) }
  return try sent(send) { try store.undoSale(pkg, now) } ? .yes : .blocker
}

/// False = the plan could not be sent, and `undo` has run.
private func sent(_ send: () throws -> Void, undo: () throws -> Void) throws -> Bool {
  do {
    try send()
    return true
  } catch {
    log(error)
    try undo()
    // The blocker may hold half a plan: tell it once more how things stand
    do { try send() } catch { log(error) }
    return false
  }
}
