import Foundation
import Testing

@testable import HaggleCore

// iPhone only: nothing of ours runs unless a timer planned earlier wakes it.

@Suite final class TimerTests {
  var phone = Phone("2026-12-26T10:00")
  let state = Held(BlockerState())

  func send(_ apps: BlockerPlan.App..., openHours: [[Window]?] = openAlways, focus: [Window] = []) {
    state.it.engine.setPlan(plan(apps, openHours: openHours, focus: focus), phone.t)
  }
  func timers() -> [HaggleCore.Timer] { state.it.engine.timers(phone.t) }
  func edges() -> [Int] { timers().filter { $0.name.hasPrefix("edge.") }.map(\.start) }
  func fire(_ kind: HaggleCore.Timer.Event.Kind, _ minutes: Int, day: String = "2026-12-26") -> BlockerState.Message? {
    state.fired(.init(kind, ig, minutes), timer: "day.\(day)", phone.t)
  }

  @Test func eachDayHasItsOwnLimit() {
    send(app(ig, 30, tomorrow: 0, later: 40, offerCap: 8))
    let days = timers().filter(\.wholeDay)
    #expect(days.map(\.name) == ["day.2026-12-26", "day.2026-12-27", "day.2026-12-28"])
    #expect(days[0].start == ms("2026-12-26T00:00") && days[0].end == ms("2026-12-27T00:00") - 1000)
    #expect(days[0].events == [.init(.limit, ig, 30), .init(.warn, ig, 25), .init(.offer, ig, 15)])
    // No time at all needs no event: it is closed from the start
    #expect(days[1].events.isEmpty)
    #expect(days[2].events.first == .init(.limit, ig, 40))
  }

  @Test func aFiveMinuteDealEndsOnTime() {
    let end = phone.now + 5 * oneMin
    send(app(extra: Window(phone.now, end)))
    let edge = timers().first { $0.name.hasPrefix("edge.") }!
    #expect(edge.start == end)
    #expect(edge.end - edge.start >= HaggleCore.Timer.shortest)
  }

  @Test func neverMoreTimersThanIosAllowsNorShorter() {
    let now = phone.now
    let apps = (0..<30).map { i in
      app("app\(i)", 30, extra: Window(now, now + (i + 1) * oneMin), urgent: Window(now, now + (i + 40) * oneMin))
    }
    let focus = (0..<8).map { Window(now + $0 * 30 * oneMin, now + ($0 * 30 + 25) * oneMin) }
    state.it.engine.setPlan(plan(apps, openHours: daily(540, 1000), focus: focus), phone.t)
    let all = timers()
    #expect(all.count <= HaggleCore.Timer.most)
    #expect(Set(all.map(\.name)).count == all.count)
    #expect(all.allSatisfy { $0.end - $0.start >= HaggleCore.Timer.shortest })
    // The first ones, so that each wake-up can plan the next. The deals end under an urgent open: no change
    let edge = edges()
    #expect(edge == edge.sorted() && edge.first == now + 40 * oneMin)
  }

  @Test func theSamePlanAsksForTheSameTimers() {
    send(app(extra: Window(phone.now, phone.now + 10 * oneMin)), openHours: daily(540, 1020))
    let before = timers()
    phone.pass(oneMin)
    #expect(timers() == before)
  }

  @Test func aThresholdCountsBeforeTheTotalCatchesUp() {
    send(app())
    state.it.sawUse(ig, 24.6, on: "2026-12-26")
    #expect(state.closed(phone.t).isEmpty)
    #expect(fire(.limit, 30) == nil)
    #expect(state.closed(phone.t) == [ig])
    // A total read a moment later is still behind
    state.it.sawUse(ig, 29.4, on: "2026-12-26")
    #expect(state.closed(phone.t) == [ig])
  }

  @Test func aPhoneAsleepAcrossADealsEndClosesTheAppWhenItWakes() {
    send(app(extra: Window(phone.now, phone.now + 5 * oneMin)))
    state.it.sawUse(ig, 30, on: "2026-12-26")
    #expect(state.closed(phone.t).isEmpty)
    phone.pass(3 * oneHour)
    #expect(state.closed(phone.t) == [ig])
  }

  @Test func midnightWithADealRunning() {
    phone.now = ms("2026-12-26T23:58")
    send(app(ig, 30, tomorrow: 0, extra: Window(phone.now, phone.now + 5 * oneMin)))
    state.it.sawUse(ig, 30, on: "2026-12-26")
    #expect(edges().first == ms("2026-12-27T00:03"))
    phone.pass(3 * oneMin)
    #expect(state.closed(phone.t).isEmpty)
    phone.pass(2 * oneMin)
    #expect(state.closed(phone.t) == [ig])
  }

  @Test func yesterdaysThresholdSaysNothingAboutToday() {
    send(app())
    phone.pass(15 * oneHour)
    #expect(fire(.limit, 30) == nil)
    #expect(fire(.warn, 25) == nil)
    #expect(state.closed(phone.t).isEmpty)
  }

  @Test func warnsAndOffersOnceAndNotWithNotificationsOff() {
    send(app(ig, 40, offerCap: 8, offerToday: true))
    state.it.notifications = false
    #expect(fire(.offer, 20) == nil)
    state.it.notifications = true
    #expect(fire(.offer, 20) == .offer(app: ig, SellOffer(minutes: 20, bonus: 4)))
    #expect(fire(.offer, 20) == nil)
    #expect(fire(.warn, 35) == .warning(app: ig))
    #expect(fire(.warn, 35) == nil)
  }

  @Test func warnsBeforeClosingTimeOnlyWhoeverIsInTheApp() {
    send(app(), app("quiet", 30, warn: false), openHours: daily(9 * 60, 17 * 60))
    let closing = timers().first { $0.name.hasPrefix("closing.") }!
    #expect(closing.start == ms("2026-12-26T16:55"))
    #expect(closing.events == [.init(.closing, ig, 1)])
    phone.now = ms("2026-12-26T16:56")
    #expect(state.fired(closing.events[0], timer: closing.name, phone.t) == .warning(app: ig))
    // One minute there is not a minute of the day
    #expect(state.it.usedToday(ig, phone.t) == 0)
  }

  @Test func theCoverSaysWhy() {
    state.it.labels = [ig: "Instagram"]
    send(app())
    #expect(state.cover(ig, phone.t) == nil)
    state.it.sawUse(ig, 30, on: "2026-12-26")
    #expect(state.cover(ig, phone.t)!.body == "30 minutes used. Back tomorrow.")
  }

  @Test func aRestartIsANewBootEvenWithTheSameId() {
    let s = Held(BlockerState())
    let first = s.moment(now: 1, elapsed: 100, bootId: "a").boot
    #expect(s.moment(now: 2, elapsed: 200, bootId: "a").boot == first)
    #expect(s.moment(now: 3, elapsed: 300, bootId: "b").boot == first + 1)
    #expect(s.moment(now: 4, elapsed: 20, bootId: "b").boot == first + 2)
  }

  @Test func savedStateComesBackAndADamagedPartIsLeftOut() throws {
    send(app())
    state.it.sawUse(ig, 12.5, on: "2026-12-26")
    state.it.running = ["day.2026-12-26": "x"]
    #expect(try saved(state.it) == state.it)
    let broken = try JSONDecoder().decode(BlockerState.self, from: Data(#"{"engine":3,"used":[],"labels":{"a":"A"}}"#.utf8))
    #expect(broken.labels == ["a": "A"] && !broken.engine.hasPlan)
  }

  @Test func eventNamesKeepAppIdsWhole() {
    let e = HaggleCore.Timer.Event(.limit, "a|b.c", 30)
    #expect(HaggleCore.Timer.Event(name: e.name) == e)
    #expect(HaggleCore.Timer.Event(name: "limit|x|a") == nil)
  }
}
