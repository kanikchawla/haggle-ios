import Foundation
import Testing

@testable import HaggleCore

// The Kotlin EngineTest, PlanTest and WordsTest.

/// A phone with its engine.
final class Rig {
  var phone = Phone("2026-12-26T10:00")
  var engine = Engine()

  func send(_ apps: BlockerPlan.App..., openHours: [[Window]?] = openAlways, focus: [Window] = []) {
    engine.setPlan(plan(apps.isEmpty ? [app()] : apps, openHours: openHours, focus: focus), phone.t)
  }
  func why(_ used: Int = 0, _ id: String = ig) -> Why { engine.verdict(id, phone.t, used).why }
  func changes(_ used: Int = 0) -> Int? { engine.changesAt(ig, phone.t, used) }
  func extra(_ minutes: Int, _ from: Int? = nil) -> BlockerPlan.App {
    let start = from ?? phone.now
    return app(extra: Window(start, start + minutes * oneMin))
  }
  func offer(_ used: Int, _ id: String = ig) -> SellOffer? { engine.takeOffer(id, phone.t, used) }
  func warns(_ used: Int = 0) -> Bool { engine.takeWarning(ig, phone.t, used) }
}

func selling(_ id: String = ig, _ today: Int = 40, cap: Int = 8, offerToday: Bool = true) -> BlockerPlan.App {
  app(id, today, offerCap: cap, offerToday: offerToday)
}

@Suite final class EngineTests {
  var r = Rig()
  let full = 30 * oneMin

  // Which app, which limit

  @Test func openUntilTheLimitIsReached() {
    r.send()
    #expect(r.why(full - 1) == .timeLeft)
    #expect(r.why(full) == .limit)
    #expect(Held(r.engine).verdict(ig, r.phone.t, full).closed)
  }

  @Test func withNoPlanOrNoLimitEverythingIsOpen() {
    #expect(r.why(10 * oneHour) == .unlimited)
    r.send(app(ig, nil), openHours: daily(0, 1), focus: [Window(r.phone.now, r.phone.now + oneHour)])
    #expect(r.why(10 * oneHour) == .unlimited)
    #expect(r.why(10 * oneHour, "com.other") == .unlimited)
  }

  @Test func mapsStayOpen() {
    r.send(app("com.waze.iphone", 0), app("com.apple.Maps", 0), app("com.google.Maps", 0))
    for id in mapsApps { #expect(r.why(0, id) == .exempt) }
  }

  @Test func midnightWithoutHaggleBringsTomorrowsLimitThenLater() {
    r.send(app(tomorrow: 10, later: 40))
    r.phone.pass(14 * oneHour)
    #expect(r.why(10 * oneMin - 1) == .timeLeft)
    #expect(r.why(10 * oneMin) == .limit)
    r.phone.pass(24 * oneHour)
    #expect(r.why(40 * oneMin - 1) == .timeLeft)
    #expect(r.why(40 * oneMin) == .limit)
    r.phone.pass(30 * 24 * oneHour)
    #expect(r.why(40 * oneMin) == .limit)
  }

  @Test func aDateSetBackUsesTodaysLimit() {
    r.send(app(ig, 5, tomorrow: 60))
    r.phone.now = ms("2026-11-01T10:00")
    #expect(r.why(5 * oneMin) == .limit)
  }

  @Test func aClosedAppOpensWhenADayHasTime() {
    r.send()
    #expect(r.changes(full) == ms("2026-12-27T00:00"))
    r.send(app(tomorrow: 0, later: 30))
    #expect(r.changes(full) == ms("2026-12-28T00:00"))
    r.send(app(ig, 0))
    #expect(r.changes() == nil)
  }

  // Open hours

  @Test func openHoursCloseOutsideTheRange() {
    r.send(openHours: daily(9 * 60, 17 * 60))
    #expect(r.why() == .timeLeft)
    #expect(r.changes() == ms("2026-12-26T17:00"))
    r.phone.now = ms("2026-12-26T17:00")
    #expect(r.why() == .hours)
    #expect(r.changes() == ms("2026-12-27T09:00"))
    r.phone.now = ms("2026-12-26T08:59")
    #expect(r.why() == .hours)
  }

  @Test func aDayBlockedWholeIsClosed() {
    var week = openAlways
    week[6] = []
    r.send(openHours: week)
    #expect(r.why() == .hours)
    #expect(r.changes() == ms("2026-12-27T00:00"))
  }

  @Test func yesterdaysRangeRunsPastMidnight() {
    var week = openAlways
    week[5] = [Window(22 * 60, 26 * 60)]
    week[6] = [Window(12 * 60, 13 * 60)]
    r.send(openHours: week)
    r.phone.now = ms("2026-12-26T01:59")
    #expect(r.why() == .timeLeft)
    r.phone.now = ms("2026-12-26T02:00")
    #expect(r.why() == .hours)
  }

  @Test func closingHourBeatsMinutesLeft() {
    r.send(openHours: daily(9 * 60, 17 * 60))
    r.phone.now = ms("2026-12-26T18:00")
    #expect(r.why(full) == .hours)
    #expect(r.changes(full) == ms("2026-12-27T09:00"))
  }

  @Test func aTimeTheClocksSkipMeansTheMomentTheyJump() {
    var spring = Phone("2026-03-08T01:00", newYork)
    let e = Held(Engine())
    e.it.setPlan(plan(day: "2026-03-08", tomorrowDay: "2026-03-09", openHours: daily(150, 300)), spring.t)
    #expect(e.changesAt(ig, spring.t, 0) == ms("2026-03-08T03:00", newYork))
    spring.pass(oneHour)
    #expect(e.verdict(ig, spring.t, 0).why == .timeLeft)
  }

  @Test func daylightSavingDaysStillResetAtLocalMidnight() {
    for (day, next) in [("2026-03-08", "2026-03-09"), ("2026-11-01", "2026-11-02")] {
      let p = Phone("\(day)T00:30", newYork)
      let e = Held(Engine())
      e.it.setPlan(plan(day: day, tomorrowDay: next), p.t)
      #expect(e.changesAt(ig, p.t, full) == ms("\(next)T00:00", newYork))
    }
  }

  // Focus

  @Test func focusClosesDuringRoundsAndOpensInBreaks() {
    let a = r.phone.now
    r.send(focus: [Window(a, a + 25 * oneMin), Window(a + 30 * oneMin, a + 55 * oneMin)])
    #expect(r.why() == .focus)
    #expect(r.changes() == a + 25 * oneMin)
    r.phone.pass(25 * oneMin)
    #expect(r.why() == .timeLeft)
    #expect(r.changes() == a + 30 * oneMin)
  }

  @Test func focusWinsOverHoursAndExtra() {
    r.send(r.extra(10), openHours: daily(0, 1), focus: [Window(r.phone.now, r.phone.now + oneHour)])
    #expect(r.why(full) == .focus)
  }

  // Grants

  @Test func extraTimeOpensAUsedUpAppThenCloses() {
    r.send(r.extra(10))
    #expect(r.why(40 * oneMin) == .extra)
    #expect(r.changes(40 * oneMin) == r.phone.now + 10 * oneMin)
    r.phone.pass(10 * oneMin)
    #expect(r.why(40 * oneMin) == .limit)
  }

  @Test func extraTimeDoesNotOpenOutsideHoursButUrgentDoes() {
    r.send(r.extra(10), openHours: daily(0, 1))
    #expect(r.why() == .hours)
    let now = r.phone.now
    r.send(app(urgent: Window(now, now + 10 * oneMin)), openHours: daily(0, 1), focus: [Window(now, now + oneHour)])
    #expect(r.why(99 * oneHour) == .urgent)
  }

  @Test func aClockSetBackCannotReplayOrStretchAGrant() {
    let one = r.extra(10)
    r.send(one)
    r.phone.pass(4 * oneMin)
    r.phone.now -= 2 * oneHour
    #expect(r.why(full) == .extra)
    r.phone.pass(6 * oneMin)
    #expect(r.why(full) == .limit)
    r.send(one)
    #expect(r.why(full) == .limit)
  }

  @Test func aClockSetForwardDoesNotEndAGrantOrLetAPlanKillIt() {
    r.send(r.extra(10))
    r.phone.now += 5 * oneHour
    #expect(r.why(full) == .extra)
    r.send(app())
    #expect(r.why(full) == .extra)
  }

  @Test func anEarlierEndFinishesTheDealAndALaterOneNeverExtends() {
    let from = r.phone.now
    r.send(r.extra(10, from))
    r.phone.pass(2 * oneMin)
    r.send(r.extra(60, from))
    r.phone.pass(8 * oneMin)
    #expect(r.why(full) == .limit)
    let again = r.phone.now
    r.send(r.extra(10, again))
    r.phone.pass(oneMin)
    r.send(r.extra(2, again))
    #expect(r.why(full) == .limit)
    r.send(r.extra(10, again))
    #expect(r.why(full) == .limit)
  }

  @Test func aDealFinishedTheMomentItStartedIsOver() {
    let from = r.phone.now
    r.send(r.extra(10, from))
    r.send(r.extra(0, from))
    #expect(r.why(full) == .limit)
  }

  @Test func aPlanSeenLateGivesOnlyWhatIsLeft() {
    r.send(r.extra(10, r.phone.now - 7 * oneMin))
    r.phone.pass(3 * oneMin)
    #expect(r.why(full) == .limit)
    r.send(r.extra(10, r.phone.now - oneHour))
    #expect(r.why(full) == .limit)
  }

  @Test func aRebootKeepsTheRestOfAGrant() {
    r.send(r.extra(20))
    r.phone.pass(5 * oneMin)
    r.engine.tick(r.phone.t)
    r.phone.reboot(2 * oneMin)
    #expect(r.why(full) == .extra)
    #expect(r.changes(full) == r.phone.now + 13 * oneMin)
  }

  @Test func timeUsedBeforeARebootNeverComesBack() {
    r.send(r.extra(20))
    r.phone.pass(15 * oneMin)
    r.engine.tick(r.phone.t)
    r.phone.now -= oneHour
    r.phone.reboot(oneMin)
    #expect(r.changes(full) == r.phone.now + 5 * oneMin)
  }

  @Test func aGrantThatRanOutWhileOffStaysDone() {
    r.send(r.extra(10))
    r.engine.tick(r.phone.t)
    r.phone.reboot(oneHour)
    #expect(r.why(full) == .limit)
    r.phone.now -= oneHour
    r.phone.reboot(0)
    #expect(r.why(full) == .limit)
  }

  @Test func onlyTheNewest500RecordsAreKept() {
    for _ in 0..<501 {
      r.send(r.extra(1))
      r.phone.pass(2 * oneMin)
    }
    #expect(r.engine.grants.count == 500)
  }

  // Cover buttons and events

  @Test func urgentFromTheCoverIsTheSameGrantAsThePlansLater() {
    r.send()
    let at = r.phone.now
    r.engine.urgent(ig, .minutes(30), r.phone.t)
    #expect(r.why(full) == .urgent)
    r.phone.pass(oneMin)
    r.send(app(urgent: Window(at, at + full)))
    #expect(r.engine.grants.count == 1)
    #expect(r.changes(full) == at + full)
    #expect(r.engine.readEvents() == [BlockerEvent(id: 1, packageName: ig, at: at, kind: .urgent, minutes: 30)])
  }

  @Test func allDayEndsAtTheNextLocalMidnight() {
    r.send(app(ig, 0))
    r.engine.urgent(ig, .day, r.phone.t)
    #expect(r.changes() == ms("2026-12-27T00:00"))
    #expect(r.engine.readEvents().first?.option == .day)
  }

  @Test func anEarlierEndInThePlanNeverCutsAnUrgentOpen() {
    r.send(app(ig, 0))
    let at = r.phone.now
    r.engine.urgent(ig, .day, r.phone.t)
    // Flown to Tokyo: the app works "all day" out again, and its midnight comes sooner.
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    var there = r.phone.t
    there.zone = tokyo
    r.engine.setPlan(plan([app(ig, 0, urgent: Window(at, ms("2026-12-27T00:00", tokyo)))]), there)
    #expect(r.why() == .urgent)
    #expect(r.changes() == ms("2026-12-27T00:00"))
  }

  @Test func allDayEndsAtMidnightEvenFromADayThatHasNone() {
    let santiago = TimeZone(identifier: "America/Santiago")!
    let p = Phone("2026-09-06T10:00", santiago)
    let e = Held(Engine())
    e.it.setPlan(plan([app(ig, 0)], day: "2026-09-06", tomorrowDay: "2026-09-07"), p.t)
    e.it.urgent(ig, .day, p.t)
    #expect(e.changesAt(ig, p.t, 0) == ms("2026-09-07T00:00", santiago))
  }

  @Test func aGrantForOneAppDoesNotOpenAnother() {
    r.send(r.extra(10), app("b"))
    #expect(r.why(full, "b") == .limit)
    r.engine.urgent(ig, .minutes(30), r.phone.t)
    #expect(r.why(full, "b") == .limit)
  }

  @Test func eventsStayUntilAcknowledgedAndIdsNeverRepeat() throws {
    r.engine.left(ig, r.phone.t)
    r.engine.left(ig, r.phone.t)
    #expect(r.engine.readEvents().map(\.id) == [1, 2])
    #expect(r.engine.readEvents()[0].kind == .left)
    r.engine.ack(1)
    #expect(r.engine.readEvents().map(\.id) == [2])
    r.engine.clear()
    r.engine.left(ig, r.phone.t)
    #expect(r.engine.readEvents().map(\.id) == [3])
    #expect(try saved(r.engine).readEvents().map(\.id) == [3])
  }

  @Test func clearForgetsThePlanGrantsAndEvents() {
    r.send(app(ig, 0))
    r.engine.urgent(ig, .minutes(30), r.phone.t)
    r.engine.clear()
    #expect(r.why() == .unlimited)
    #expect(r.engine.readEvents().isEmpty && r.engine.grants.isEmpty)
  }

  // The plan

  @Test func aBadPlanIsRefusedAndTheOldOneKept() {
    r.send()
    let refused = [plan(day: "today"), plan(tomorrowDay: "")].map { r.engine.setPlan($0, r.phone.t) }
    #expect(refused == [false, false])
    #expect(r.why(full) == .limit)
  }

  @Test func anythingWrongFurtherDownMeansOpen() {
    let p = plan(
      [app(ig, -1, extra: Window(20, 10), offerCap: -8, sold: -1), app("", 0)],
      openHours: [
        [Window(540, 1020), Window(1100, 900)], [], [Window(-5, 100)], [Window(1440, 1500)], [Window(0, 9000)],
        [Window(540, 1020)], nil,
      ],
      focus: [Window(9, 9), Window(0, 1000 * oneHour), Window(1, 2)]
    ).cleaned()!
    #expect(p.apps.count == 1)
    #expect(p.apps[0].today == nil && p.apps[0].extra == nil && p.apps[0].offerCap == 0 && p.apps[0].sold == nil)
    #expect(p.openHours == [nil, [], nil, nil, nil, [Window(540, 1020)], nil])
    #expect(p.focus == [Window(1, 2)])
    #expect(plan(openHours: [[]]).cleaned()!.openHours == openAlways)
  }

  // Saved state

  @Test func stateSurvivesSavingAndLoading() throws {
    r.send()
    #expect(r.warns(26 * oneMin))
    r.send(r.extra(10))
    r.engine.left(ig, r.phone.t)
    let back = Held(try saved(r.engine))
    #expect(back.it == r.engine)
    #expect(back.verdict(ig, r.phone.t, full).why == .extra)
    r.phone.pass(10 * oneMin)
    let again = back.takeWarning(ig, r.phone.t, 26 * oneMin)
    #expect(!again)
  }

  @Test func brokenSavedStateStartsEmpty() throws {
    for bad in ["7", "[]", #"{"grants":3,"events":[null,{"id":"a"}],"plan":7,"nextId":"n","warned":[1]}"#] {
      let e = Held(try JSONDecoder().decode(Engine.self, from: Data(bad.utf8)))
      #expect(e.verdict(ig, r.phone.t, 0).why == .unlimited)
      #expect(e.it.readEvents().isEmpty)
    }
  }

  // Sol's offer

  @Test func offersOnceHalfTheLimitIsGone() throws {
    r.send(selling())
    #expect(r.offer(20 * oneMin - 1) == nil)
    #expect(r.offer(20 * oneMin) == SellOffer(minutes: 20, bonus: 4))
    #expect(r.offer(21 * oneMin) == nil)
    r.engine = try saved(r.engine)
    #expect(r.offer(21 * oneMin) == nil)
  }

  @Test func noOfferUnderTenMinutesSoNeverWithTheWarning() {
    r.send(selling())
    #expect(r.offer(31 * oneMin) == nil)
    #expect(r.offer(full) == SellOffer(minutes: 10, bonus: 2))
    #expect(!r.warns(full))
    r.send(selling("b", 19))
    #expect(r.offer(10 * oneMin, "b") == nil)
  }

  @Test func twoOffersADayOverAllApps() {
    r.send(selling(), selling("b"), selling("c"))
    let one = SellOffer(minutes: 20, bonus: 4)
    #expect(r.offer(20 * oneMin) == one)
    #expect(r.offer(20 * oneMin, "b") == one)
    #expect(r.offer(20 * oneMin, "c") == nil)
    r.phone.pass(24 * oneHour)
    #expect(r.offer(20 * oneMin, "c") == one)
  }

  @Test func closingTimeAndMidnightBoundWhatIsLeft() {
    r.send(selling(), openHours: daily(9 * 60, 10 * 60 + 15))
    #expect(r.offer(20 * oneMin) == SellOffer(minutes: 15, bonus: 3))
    r = Rig()
    r.phone.now = ms("2026-12-26T23:48")
    r.send(selling())
    #expect(r.offer(20 * oneMin) == SellOffer(minutes: 12, bonus: 2))
  }

  @Test func noOfferWhenOffNotDueForFocusOrAfterAnUrgentOpen() {
    r.send(selling(cap: 0))
    #expect(r.offer(20 * oneMin) == nil)
    r.send(selling(offerToday: false))
    #expect(r.offer(20 * oneMin) == nil)
    r.send(selling(), focus: [Window(r.phone.now + 5 * oneMin, r.phone.now + full)])
    #expect(r.offer(20 * oneMin) == nil)
    r.send(selling())
    r.engine.urgent(ig, .minutes(30), r.phone.t)
    r.phone.pass(31 * oneMin)
    #expect(r.offer(20 * oneMin) == nil)
    r.phone.pass(24 * oneHour)
    #expect(r.offer(20 * oneMin) == SellOffer(minutes: 20, bonus: 4))
  }

  @Test func anUrgentOpenTakesASalesBonusOffTheCover() {
    r.send(app(ig, 0, tomorrow: .some(nil), sold: 8))
    #expect(r.engine.soldToday(ig, r.phone.t) == SoldToday(tomorrow: nil, bonus: 0))
    r.send(app(ig, 0, tomorrow: 48, sold: 8))
    #expect(r.engine.soldToday(ig, r.phone.t) == SoldToday(tomorrow: 48, bonus: 8))
    r.engine.urgent(ig, .minutes(30), r.phone.t)
    #expect(r.engine.soldToday(ig, r.phone.t) == SoldToday(tomorrow: 40, bonus: 0))
    r.phone.pass(24 * oneHour)
    #expect(r.engine.soldToday(ig, r.phone.t) == nil)
  }

  // Warning

  @Test func warnsOnceADayFiveMinutesBeforeTheLimit() {
    r.send()
    #expect(!r.warns(25 * oneMin - 1))
    #expect(r.warns(25 * oneMin))
    #expect(!r.warns(27 * oneMin))
    r.phone.pass(24 * oneHour)
    #expect(r.warns(26 * oneMin))
  }

  @Test func warnsFiveMinutesBeforeClosingTime() {
    r.send(openHours: daily(9 * 60, 17 * 60))
    r.phone.now = ms("2026-12-26T16:54:59")
    #expect(!r.warns())
    r.phone.now = ms("2026-12-26T16:55")
    #expect(r.warns())
  }

  @Test func noWarningWhenOffClosedGrantedOrForFocus() {
    r.send(app(warn: false))
    #expect(!r.warns(27 * oneMin))
    r.send()
    #expect(!r.warns(full))
    r.send(focus: [Window(r.phone.now + oneMin, r.phone.now + oneHour)])
    #expect(!r.warns())
    r.send(r.extra(10))
    #expect(!r.warns(27 * oneMin))
    #expect(!Held(r.engine).takeWarning("com.other", r.phone.t, 0))
  }

  @Test func midnightIsNotAClosingTimeWhenTheRangeCarriesOn() {
    r.send(openHours: daily(0, 1440))
    r.phone.now = ms("2026-12-26T23:58")
    #expect(!r.warns())
  }
}

@Suite struct WordsTests {
  let now = ms("2026-12-26T22:00")
  func words(_ why: Why, _ back: String?, _ used: Int = 30, _ limit: Int = 30) -> CoverWords {
    coverWords(
      "Instagram", why, used: used * oneMin, limit: limit * oneMin, backAt: back.map { ms($0) }, now: now, zone: kolkata)
  }

  @Test func limitUsed() {
    #expect(
      words(.limit, "2026-12-27T09:00")
        == CoverWords(lead: "Instagram has", italic: "set for today", body: "30 minutes used. Back at 9:00 tomorrow."))
    #expect(words(.limit, "2026-12-27T00:00", 1, 1).body == "1 minute used. Back tomorrow.")
    #expect(words(.limit, "2026-12-28T00:00", 0, 0).body == "No minutes today. Back on Monday.")
    #expect(words(.limit, "2026-12-28T09:05").body == "30 minutes used. Back on Monday at 9:05.")
    #expect(words(.limit, nil).body == "30 minutes used.")
  }

  @Test func hoursAndFocus() {
    #expect(
      words(.hours, "2026-12-26T23:30")
        == CoverWords(lead: "Instagram is", italic: "closed for now", body: "It’s in your block hours. Back at 23:30."))
    #expect(
      words(.focus, "2026-12-26T22:25")
        == CoverWords(lead: "Instagram is", italic: "closed for focus", body: "A focus round is on. Back at 22:25."))
  }

  @Test func afterASale() {
    func sold(_ tomorrow: Int, _ bonus: Int) -> CoverWords {
      coverWords(
        "Instagram", .limit, used: 0, limit: 0, backAt: nil, now: now, zone: kolkata,
        sold: SoldToday(tomorrow: tomorrow, bonus: bonus))
    }
    #expect(
      sold(48, 8)
        == CoverWords(
          lead: "You sold today.", italic: "Back tomorrow.", body: "Instagram comes back with 48 minutes.", sold: true,
          note: "Free, but your 8 extra minutes go."))
    #expect(sold(1, 1).body == "Instagram comes back with 1 minute.")
    #expect(sold(1, 1).note == "Free, but your 1 extra minute goes.")
    #expect(sold(40, 0).note == nil)
  }

  @Test func solsOffer() {
    #expect(offerWords("Instagram", SellOffer(minutes: 20, bonus: 4)) == ("Sell me your 20 minutes?", "Stop Instagram now and get 4 extra tomorrow."))
    #expect(offerWords("X", SellOffer(minutes: 1, bonus: 1)).title == "Sell me your 1 minute?")
  }
}
