#if targetEnvironment(simulator)
  import HaggleCore
  import UIKit

  /// The simulator has no Screen Time, so nothing closes there. Made-up apps and minutes stand in, to look at
  /// the screens. Never part of a build for an iPhone.
  @MainActor final class SimulatorPhone: Phone {
    private var state = BlockerState()
    private var allowed = Permissions(
      screenTime: UserDefaults.standard.bool(forKey: "allowed"), data: UserDefaults.standard.bool(forKey: "allowed"), notifications: false)
    var watching: Bool { true }

    private func change(_ work: (inout BlockerState, Moment) -> Void) {
      let t = state.moment(now: nowMs(), elapsed: Int(ProcessInfo.processInfo.systemUptime * 1000), bootId: "simulator")
      work(&state, t)
    }
    func permissions() async -> Permissions { allowed }
    func allow(_ permission: Permission) async {
      if permission == .notifications { allowed.notifications = true } else {
        (allowed.screenTime, allowed.data) = (true, true)
        UserDefaults.standard.set(true, forKey: "allowed")
      }
    }
    func installed() async throws -> [PhoneApp] {
      [
        ("com.burbn.instagram", "Instagram"), ("com.zhiliaoapp.musically", "TikTok"), ("com.google.ios.youtube", "YouTube"),
        ("com.atebits.Tweetie2", "X"), ("com.apple.news", "News"), ("com.example.games", "Games"), ("com.example.shopping", "Shopping"),
      ].map { PhoneApp(id: $0.0, name: $0.1) }
    }
    private let usual = ["com.burbn.instagram": 26.0, "com.google.ios.youtube": 19, "com.atebits.Tweetie2": 18, "com.zhiliaoapp.musically": 45]
    func todayUsage() async throws -> [String: Double] {
      // simctl launch ... -spent YES: everything is used up
      UserDefaults.standard.bool(forKey: "spent") ? usual.mapValues { _ in 500 } : usual
    }
    func dailyUsage(since day: String) async throws -> [String: [String: Double]] {
      var out: [String: [String: Double]] = [:]
      for n in 0..<7 {
        let share = [1.6, 2.1, 1.2, 1.8, 0.9, 1.4, 1.1][n]
        out[addDays(day, n)] = usual.mapValues { $0 * share }
      }
      return out
    }
    func setPlan(_ plan: BlockerPlan) throws { change { state, t in state.engine.setPlan(plan, t) } }
    func readEvents() throws -> [BlockerEvent] { state.engine.readEvents() }
    func ackEvents(upTo id: Int) throws { state.engine.ack(id) }
    func openApp(_ id: String) async -> Bool { false }
    func start() throws { state.on = true }
    func stop() throws { state.on = false }
    func clear() throws { state.clear() }
    /// simctl launch ... -open sell/com.burbn.instagram: starts on that screen
    private var route = UserDefaults.standard.string(forKey: "open")
    func takeRoute() -> String? {
      defer { route = nil }
      return route
    }
  }
#endif
