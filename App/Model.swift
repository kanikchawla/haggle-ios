import HaggleCore
import SwiftUI

enum Tab: String, CaseIterable { case today, focus, sol, week }

/// Every screen that opens over the tabs. The names follow the Android app's paths.
enum Route: Hashable {
  case welcome, apps, goal, permissions, ready
  /// One page for each app. `add` is "Add an app" after setup, with the limits chosen so far.
  case limits(Int, add: [String], set: [Int])
  case meet(preview: Bool)
  case app(String), settings, hours, deals, memory, privacy, solStyle, blockingOff, help, missing
  case ask(String), chat(String), closed(String), deal(String), notNow(String), urgent(String)
  case kept(off: Int, day: String?)
  case offline(String, asked: Int, reason: String, typed: Bool)
  case sell(String), sold(String), fiveLeft(String)
  /// A round, a break or the end, whichever it is now
  case round, quit

  /// Moods melt into each other; everything else slides.
  var fades: Bool {
    switch self {
    case .ask, .chat, .closed, .deal, .notNow, .urgent, .kept, .offline, .sell, .sold, .fiveLeft, .round, .quit: true
    default: false
    }
  }
  /// Never pull someone out of setup, help or asking for time to say that blocking is off.
  var leftAlone: Bool {
    switch self {
    case .welcome, .apps, .goal, .permissions, .ready, .limits, .meet, .blockingOff, .help, .ask, .chat, .closed, .deal,
      .notNow, .urgent, .kept, .offline, .sell, .sold, .fiveLeft: true
    default: false
    }
  }
}

struct Page: Hashable, Identifiable {
  let id = UUID()
  let route: Route
}

struct PhoneApp: Equatable, Identifiable, Sendable {
  let id: String
  let name: String
}

/// What the app needs from the phone on top of blocking.
@MainActor protocol Phone: Blocker {
  func installed() async throws -> [PhoneApp]
  /// Shows iOS's own question, or its settings when it was already answered.
  func allow(_ permission: Permission) async
  /// Timers are running, so apps will close.
  var watching: Bool { get }
  /// Where the cover asked Haggle to go.
  func takeRoute() -> String?
}

enum Permission: CaseIterable { case screenTime, data, notifications }
/// Why apps aren't closing although they should.
enum BlockingProblem { case screenTime, data, stopped }

struct Notice: Identifiable {
  struct Choice {
    var title: String
    var role: ButtonRole?
    var action: () -> Void = {}
  }
  let id = UUID()
  var title: String
  var text: String
  var choices = [Choice(title: "OK")]
}

@MainActor @Observable final class Model {
  let store: Store
  let phone: Phone
  let sync: BlockerSync
  private let sol: Sol

  var tab = Tab.today
  var path: [Page] = []
  var notice: Notice?
  /// Whether each page's sky is dark, by the page's id; nil = the tabs
  private var skies: [UUID?: Bool] = [:]
  /// The colours behind the status bar need white signs
  var darkSky: Bool { skies[path.last?.id] ?? false }
  func show(dark: Bool, on page: Page?) {
    if skies[page?.id] == dark { return }
    skies = skies.filter { id, _ in id == nil || path.contains { $0.id == id } }
    skies[page?.id] = dark
  }
  /// Edited block hours would be lost by swiping back
  var keepPage = false
  /// Goes up when anything saved may have changed: views that read the store follow it
  private(set) var pulse = 0
  private(set) var permissions = Permissions(screenTime: false, data: false, notifications: false)
  /// Nil until today's use was first read
  private(set) var counting: Bool?
  private(set) var refreshFailed = false
  @ObservationIgnored var handoff = Handoff()
  @ObservationIgnored private var loop: Task<Void, Never>?

  init(store: Store, phone: Phone, sol: Sol) {
    (self.store, self.phone, self.sol) = (store, phone, sol)
    sync = BlockerSync(store: store, blocker: phone)
  }

  // MARK: Reading and saving

  /// Nil when it can't be read.
  func read<T>(_ work: (Store, Int) throws -> T) -> T? {
    _ = pulse
    do { return try work(store, nowMs()) } catch {
      log(error)
      return nil
    }
  }
  var settings: Settings { read { store, _ in try store.settings() } ?? Settings() }
  func limited(_ id: String) -> AppState? { read { store, now in try store.apps(now).first { $0.packageName == id } } ?? nil }

  @discardableResult func save(_ work: (Store, Int) throws -> Void) -> Bool {
    defer { pulse += 1 }
    do {
      try work(store, nowMs())
      return true
    } catch {
      log(error)
      notice = Notice(title: "That could not be saved", text: "Try again.")
      return false
    }
  }
  /// Tells the blocker too: for limits, hours, deals and focus.
  @discardableResult func change(_ work: (Store, Int) throws -> Void) -> Bool {
    save { store, now in
      try work(store, now)
      try sync.send()
    }
  }

  // MARK: Staying up to date

  /// False = no usage access.
  @discardableResult func refresh() async throws -> Bool {
    permissions = await phone.permissions()
    defer { pulse += 1 }
    do {
      let ok = try await sync.refresh()
      (counting, refreshFailed) = (ok, false)
      return ok
    } catch {
      refreshFailed = true
      throw error
    }
  }

  /// Haggle came to the front: now, and then every minute, which includes midnight.
  func arrive() {
    loop?.cancel()
    if let route = phone.takeRoute() { open(link: route) } else if path.isEmpty, tab == .today { resumeFocus() }
    loop = Task {
      var first = true
      while !Task.isCancelled {
        do { try await refresh() } catch { log(error) }
        if first { await guardBlocking() }
        first = false
        settle()
        try? await Task.sleep(for: .milliseconds(60_050 - nowMs() % 60_000))
      }
    }
  }
  func rest() { loop?.cancel() }

  /// Why blocking doesn't work although it is switched on, or nil.
  var problem: BlockingProblem? {
    _ = pulse
    guard settings.setupDone else { return nil }
    if !permissions.screenTime { return .screenTime }
    if !permissions.data { return .data }
    return phone.watching ? nil : .stopped
  }

  private func guardBlocking() async {
    // Once more before saying anything
    if problem == .stopped { try? phone.start() }
    if problem != nil, path.last?.route.leftAlone != true { push(.blockingOff) }
    pulse += 1
  }

  /// Why no deal can be made right now, or nil.
  func usageProblem() async -> String? { await HaggleCore.usageProblem { try await self.refresh() } }

  // MARK: Going places

  func isTop(_ page: Page?) -> Bool { path.last?.id == page?.id }

  func push(_ route: Route) { path.append(Page(route: resolve(route))) }
  func replace(_ route: Route) { path = path.dropLast() + [Page(route: resolve(route))] }
  /// Leaves no other screen behind, so that Back can't return to a live offer
  func clear(to route: Route) { path = [Page(route: resolve(route))] }
  func home(_ tab: Tab = .today) {
    self.tab = tab
    path = []
  }
  func back() { if !path.isEmpty { path.removeLast() } }

  /// The screen that belongs here now: a deal that ended is not shown any more, and so on.
  private func resolve(_ route: Route) -> Route {
    var route = route
    for _ in 0..<6 {
      guard let next = redirect(route) else { return route }
      route = next
    }
    return route
  }

  /// `nil` = stay. Danger help is never moved away from: see `settle`.
  private func redirect(_ route: Route) -> Route? {
    let id: String
    switch route {
    case .ask(let app), .chat(let app), .closed(let app), .deal(let app), .notNow(let app), .urgent(let app),
      .offline(let app, _, _, _): id = app
    default: return nil
    }
    if id == practice { return nil }
    if case .chat = route, handoff.peek(id).danger { return nil }
    guard let app = limited(id) else { return nil }
    let on = settings.solOn
    switch route {
    case .ask:
      if app.extraUntil != nil { return .deal(id) }
      if app.waitUntil != nil { return .notNow(id) }
      return on ? nil : .offline(id, asked: 0, reason: "", typed: false)
    case .chat:
      if app.sold != nil { return .ask(id) }
      if app.extraUntil != nil { return .deal(id) }
      if app.waitUntil != nil { return .notNow(id) }
      return on ? nil : .offline(id, asked: 0, reason: "", typed: false)
    case .offline:
      if app.extraUntil != nil { return .deal(id) }
      return app.waitUntil != nil ? .notNow(id) : nil
    case .deal: return runningDeal(id) == nil ? .closed(id) : nil
    case .notNow: return waiting(id) == nil ? .ask(id) : nil
    default: return nil
    }
  }

  /// Moves on when what the top screen shows is over. Called as time goes by.
  func settle() {
    guard let page = path.last else { return }
    switch page.route {
    // The chat keeps its place while someone is typing, and with help on it
    case .deal, .notNow, .ask, .offline:
      let next = resolve(page.route)
      if next != page.route { replace(next) }
    default: break
    }
    // The app this was about is not limited any more
    switch page.route {
    case .ask(let id), .closed(let id), .deal(let id), .notNow(let id), .urgent(let id), .offline(let id, _, _, _),
      .sold(let id), .app(let id), .fiveLeft(let id):
      if id != practice, limited(id) == nil { home() }
    default: break
    }
  }

  func runningDeal(_ id: String) -> Ask? {
    // Yesterday too: a deal made before midnight may still be running
    read { store, now in
      try store.history(addDays(dayOf(now), -1)).first { $0.kind == .deal && $0.app == id && $0.until > now }
    } ?? nil
  }
  func waiting(_ id: String) -> Ask? {
    read { store, now in
      try store.history(addDays(dayOf(now), -1)).first { $0.kind == .notnow && $0.app == id && waitLeft($0.at, now) > 0 }
    } ?? nil
  }

  /// Links, notifications and the cover. A link never carries a message: any web page can open one.
  func open(link: String) {
    let text = link.hasPrefix("haggle://") ? String(link.dropFirst(9)) : link
    let parts = text.split(separator: "?")[safe: 0]?.split(separator: "/").map(String.init) ?? []
    guard settings.setupDone else { return }
    let id = parts[safe: 1] ?? ""
    switch parts.first ?? "" {
    case "": home()
    case "focus": home(.focus)
    case "sol": home(.sol)
    case "week": home(.week)
    case "ask" where id == practice: clear(to: .chat(practice))
    case "ask", "urgent", "sell", "five-left", "app":
      guard limited(id) != nil else { return home() }
      switch parts[0] {
      case "ask": clear(to: .ask(id))
      case "urgent": clear(to: .urgent(id))
      case "sell": clear(to: .sell(id))
      case "app": clear(to: .app(id))
      default: clear(to: .fiveLeft(id))
      }
    case "settings": clear(to: .settings)
    case "hours": clear(to: .hours)
    case "deals": clear(to: .deals)
    case "memory": clear(to: .memory)
    case "privacy": clear(to: .privacy)
    case "sol-style": clear(to: .solStyle)
    case "help": clear(to: .help)
    default: clear(to: .missing)
    }
  }

  // MARK: Focus

  func focus(_ now: Int) -> (session: Focus, state: RoundState)? {
    read { store, _ in try store.focus(now).map { ($0, focusState($0.windows, now)) } } ?? nil
  }
  /// A running round, or an end not seen yet, is where Haggle opens and comes back to.
  @discardableResult func resumeFocus() -> Bool {
    guard let (session, _) = focus(nowMs()) else { return false }
    let end = session.windows.last?.end
    guard session.running || (!session.endedEarly && end != nil && end != settings.focusSeen) else { return false }
    clear(to: .round)
    return true
  }
  func pick(_ next: Tab) {
    if next == .focus, resumeFocus() { return }
    home(next)
  }

  // MARK: Asking

  /// False = it could not be opened, so the screen stays and must not claim it is.
  func openApp(_ id: String) async -> Bool {
    let name = limited(id)?.label ?? "Your app"
    do {
      let opened = try await sync.launch(id)
      home()
      if !opened { notice = Notice(title: "\(name) is open", text: "Switch back to it, or open it from your Home Screen.") }
      return true
    } catch {
      log(error)
      return false
    }
  }

  /// Walking away costs nothing, and counts as time kept.
  func leave(_ id: String, _ asked: Int = 0, _ reason: String = "") {
    do { try store.recordLeft(id, asked, reason, nowMs()) } catch {
      log(error)
      notice = Notice(title: "That wasn’t saved", text: "Nothing was charged, but it won’t count in your time kept.")
    }
    pulse += 1
    clear(to: .kept(off: 0, day: nil))
  }

  /// No bargaining in danger: the app opens at once, free, for the day. False = that failed.
  func openForDanger(_ id: String) -> Bool {
    if limited(id) == nil { return true }
    defer { pulse += 1 }
    do {
      _ = try store.openUrgent(id, .day, nowMs())
      try sync.send()
      return true
    } catch {
      log(error)
      return false
    }
  }

  func askSol(_ message: String, _ history: [SolRequest.Turn], _ app: SolRequest.App, selling: SolRequest.Selling? = nil)
    async throws -> SolReply
  {
    let settings = try store.settings()
    // The name goes last: the oldest notes are cut first
    let notes = try store.notes().map(\.text) + (settings.name.isEmpty ? [] : ["Call me \(settings.name)"])
    let goal = settings.goal.isEmpty ? settings.goals.joined(separator: ", ") : settings.goal
    var id = settings.installId
    if id.isEmpty {
      // Random, so that the server can cap calls. Not tied to the person.
      id = UUID().uuidString.lowercased()
      try store.saveSettings { $0.installId = id }
    }
    return try await sol.ask(
      SolRequest(
        message: message, history: history, app: app, time: localISO(nowMs()), goal: goal.isEmpty ? nil : goal, notes: notes,
        manner: settings.manner, firmness: settings.firmness, selling: selling), installId: id)
  }

  // MARK: Setup and data

  func startBlocking() -> Bool {
    do {
      try sync.send()
      try phone.start()
      try store.saveSettings { $0.setupDone = true }
      pulse += 1
      return true
    } catch {
      log(error)
      // Blocking must not begin with setup unfinished
      try? phone.stop()
      return false
    }
  }

  /// Both copies: the database and what the blocker holds.
  func deleteEverything() {
    save { store, _ in
      try sync.clear()
      try store.deleteAll()
      counting = nil
      home()
    }
  }
}

extension Array {
  subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

extension EnvironmentValues {
  /// The screen this view is on is the one being looked at
  @Entry var isTop = true
  @Entry var page: Page? = nil
  /// The room taken by the clock at the top and the bar at the bottom
  @Entry var bars = EdgeInsets()
}
