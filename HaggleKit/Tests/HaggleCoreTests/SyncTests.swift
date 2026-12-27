import Foundation
import Testing

@testable import HaggleCore

// lib/blocker.test.ts, take.test.ts and handoff.test.ts, and that every danger pattern compiles.

struct Broken: Error {}

final class FakeBlocker: Blocker {
  var calls: [String] = []
  var sent: BlockerPlan?
  var allowed = true
  var events: [BlockerEvent] = []
  var today: () async throws -> [String: Double] = { ["insta": 5] }
  var days: [String: [String: Double]] = [:]
  var refuses = false

  func permissions() async -> Permissions { Permissions(screenTime: true, data: allowed, notifications: true) }
  func todayUsage() async throws -> [String: Double] { try await today() }
  func dailyUsage(since day: String) async throws -> [String: [String: Double]] { days }
  func setPlan(_ plan: BlockerPlan) throws {
    if refuses { throw Broken() }
    calls.append("setPlan")
    sent = plan
  }
  func readEvents() throws -> [BlockerEvent] { events }
  func ackEvents(upTo id: Int) throws { calls.append("ack \(id)") }
  func openApp(_ id: String) async -> Bool {
    calls.append("openApp \(id)")
    return true
  }
  func start() throws {}
  func stop() throws { calls.append("stop") }
  func clear() throws { calls.append("clear") }
}

@MainActor @Suite struct SyncTests {
  let store: Store
  let blocker = FakeBlocker()
  let sync: BlockerSync

  init() throws {
    store = try Store(SQLiteDb(path: ":memory:"))
    try store.addApp("insta", "Instagram", 30, nowMs() - 2 * 86_400_000)
    try store.saveSettings { $0.setupDone = true }
    sync = BlockerSync(store: store, blocker: blocker)
  }

  func usage() throws -> [[String: Any]] {
    (try JSONSerialization.jsonObject(with: store.exportData()) as! [String: Any])["usage"] as! [[String: Any]]
  }

  @Test func aRefreshSavesTodayAndSendsThePlan() async throws {
    #expect(try await sync.refresh())
    #expect(blocker.sent!.apps[0].today == 30)
    #expect(try store.apps(nowMs())[0].used == 5)
  }

  @Test func anAppNotUsedTodayIsSavedAsZero() async throws {
    blocker.today = { [:] }
    try await sync.refresh()
    #expect(try store.week(nowMs()).days.first { $0.day == dayOf(nowMs()) }!.used == 0)
  }

  @Test func aReadThatFailsOrIsNotAllowedSavesNothing() async throws {
    blocker.today = { throw Broken() }
    await #expect(throws: Broken.self) { try await sync.refresh() }
    #expect(try usage().isEmpty)
    #expect(blocker.sent != nil)
    blocker.allowed = false
    #expect(try await sync.refresh() == false)
    #expect(try usage().isEmpty)
  }

  @Test func eventsAreSavedAcknowledgedAndOnlyThenIsThePlanSent() async throws {
    let at = nowMs() - 1000
    blocker.events = [
      BlockerEvent(id: 4, packageName: "insta", at: at, kind: .left),
      BlockerEvent(id: 7, packageName: "insta", at: at, kind: .urgent, minutes: 30),
    ]
    try await sync.refresh()
    #expect(blocker.calls == ["ack 7", "setPlan"])
    #expect(Set(try store.history("0000-00-00").map(\.kind)) == [.left, .urgent])
    #expect(blocker.sent!.apps[0].urgent == Window(at, at + 30 * 60_000))
  }

  @Test func finishedDaysAreSavedWholeAndTodayIsNotTakenFromThem() async throws {
    let today = dayOf(nowMs())
    let yesterday = addDays(today, -1)
    blocker.days = [yesterday: ["insta": 12], today: ["insta": 99]]
    try await sync.refresh()
    let rows = try usage().sorted { ($0["day"] as! String) < ($1["day"] as! String) }
    #expect(rows.map { $0["day"] as! String } == [yesterday, today])
    #expect(rows.map { ($0["minutes"] as! NSNumber).intValue } == [12, 5])
  }

  @Test func twoRefreshesNeverRunAtOnce() async throws {
    var (running, most) = (0, 0)
    blocker.today = {
      running += 1
      most = max(most, running)
      try await Task.sleep(for: .milliseconds(30))
      running -= 1
      return [:]
    }
    async let first = sync.refresh()
    async let second = sync.refresh()
    // A deal taken meanwhile is in the plan sent
    try await Task.sleep(for: .milliseconds(10))
    guard case .yes = try store.acceptDeal("insta", .raw(RawOffer(minutes: 10, price: 0)), 10, "", nowMs()) else {
      Issue.record("no deal")
      return
    }
    _ = try await (first, second)
    #expect(most == 1)
    #expect(blocker.sent!.apps[0].extra != nil)
  }

  @Test func thePlanIsSentBeforeAnAppIsOpenedAndClearingStops() async throws {
    #expect(try await sync.launch("insta"))
    try sync.clear()
    #expect(blocker.calls == ["setPlan", "openApp insta", "stop", "clear"])
  }

  @Test func aTotalReadAcrossMidnightDoesNotCompleteThatDay() async throws {
    let before = midnight(nowMs(), days: 1) - 1000
    var now = before
    let late = BlockerSync(store: store, blocker: blocker, clock: { now })
    blocker.today = {
      now = before + 2000
      return ["insta": 5]
    }
    try await late.refresh()
    #expect(try store.week(before).days.first { $0.day == dayOf(before) }?.complete == false)
  }

  @Test func aPlanThatCannotBeSentUndoesTheDealForFree() throws {
    let now = nowMs()
    blocker.refuses = true
    let offer = OfferInput.raw(RawOffer(minutes: 5, price: 2))
    #expect(try takeDeal(store, sync.send, "insta", offer, 5, "", now) == .blocker)
    #expect(try store.apps(now)[0].extraUntil == nil)
    #expect(try store.history("0000-00-00").allSatisfy { $0.price == 0 })
    blocker.refuses = false
    guard case .yes = try takeDeal(store, sync.send, "insta", offer, 5, "", now + 1000) else {
      Issue.record("refused")
      return
    }
    #expect(blocker.sent!.apps[0].extra != nil)
  }

  @Test func noDealIsSoldWithoutTodaysUse() async {
    #expect(await usageProblem { true } == nil)
    #expect(await usageProblem { false } == noAccess)
    #expect(await usageProblem { throw Broken() } == unreadable)
  }

  @Test func aChatOpensWithOnlyWhatWasHandedToItOnce() {
    var handoff = Handoff()
    #expect(handoff.peek("practice") == Opening())
    handoff.hand("insta", Opening(message: "15 more minutes?"))
    #expect(handoff.peek("practice") == Opening())
    #expect(handoff.peek("insta").message == "15 more minutes?")
    handoff.drop()
    #expect(handoff.peek("insta") == Opening())
  }

  @Test func everyDangerPatternCompiles() { warmUp() }
}
