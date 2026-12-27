import DeviceActivity
import Foundation
import HaggleCore
import ManagedSettings

/// What the app and its three extensions share: one file, in the App Group, changed by one at a time.
enum Shared {
  static let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String ?? ""

  private static func file(_ name: String) throws -> URL {
    guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
      throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "No App Group \(group)"])
    }
    return folder.appending(path: name)
  }

  private static func moment(_ state: inout BlockerState) -> Moment {
    var length = 64
    var boot = [CChar](repeating: 0, count: length)
    sysctlbyname("kern.bootsessionuuid", &boot, &length, nil, 0)
    let elapsed = Int(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000)
    return state.moment(now: nowMs(), elapsed: elapsed, bootId: String(cString: boot))
  }

  private static func load() throws -> BlockerState {
    let url = try file("blocker.json")
    guard FileManager.default.fileExists(atPath: url.path) else { return BlockerState() }
    return try JSONDecoder().decode(BlockerState.self, from: Data(contentsOf: url))
  }

  /// A look, without changing anything: the cover's own extension may not write.
  static func look<T>(_ work: (inout BlockerState, Moment) -> T) throws -> T {
    var state = try load()
    let t = moment(&state)
    return work(&state, t)
  }

  /// Changes the state, then makes iOS match it. Nothing else may do either.
  @discardableResult static func change<T>(_ work: (inout BlockerState, Moment) throws -> T) throws -> T {
    let lock = open(try file("blocker.lock").path, O_CREAT | O_RDWR, 0o600)
    guard lock >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    defer { close(lock) }
    // Released when closed, also if this process dies
    flock(lock, LOCK_EX)
    var state = try load()
    let t = moment(&state)
    let result = try work(&state, t)
    let failure = apply(&state, t)
    try JSONEncoder().encode(state).write(to: file("blocker.json"), options: .atomic)
    if let failure { throw failure }
    return result
  }

  // MARK: Apps

  /// iOS names apps by tokens that only mean something on this phone; Haggle's rules use bundle ids.
  static func tokens() -> [String: ApplicationToken] {
    guard let data = try? Data(contentsOf: file("tokens.json")) else { return [:] }
    return (try? JSONDecoder().decode([String: ApplicationToken].self, from: data)) ?? [:]
  }
  static func save(_ tokens: [String: ApplicationToken]) throws {
    try JSONEncoder().encode(tokens).write(to: file("tokens.json"), options: .atomic)
  }

  // MARK: Making iOS match

  static var timers: DeviceActivityCenter { DeviceActivityCenter() }

  /// Covers what is closed now, and starts the timers that will wake us for the next change.
  private static func apply(_ state: inout BlockerState, _ t: Moment) -> Error? {
    let settings = ManagedSettingsStore()
    let center = timers
    guard state.on else {
      settings.clearAllSettings()
      center.stopMonitoring()
      state.running = [:]
      return nil
    }
    let tokens = tokens()
    let closed = Set(state.closed(t).compactMap { tokens[$0] })
    settings.shield.applications = closed.isEmpty ? nil : closed

    var failure: Error?
    let wanted = state.engine.timers(t)
    let active = Set(center.activities.map(\.rawValue))
    let names = Set(wanted.map(\.name))
    let old = active.union(state.running.keys).subtracting(names)
    if !old.isEmpty { center.stopMonitoring(old.map { DeviceActivityName($0) }) }
    for name in old { state.running[name] = nil }
    for timer in wanted where !active.contains(timer.name) || state.running[timer.name] != timer.signature {
      let events = timer.events.compactMap { event -> (DeviceActivityEvent.Name, DeviceActivityEvent)? in
        guard let token = tokens[event.app] else { return nil }
        let threshold = DateComponents(hour: event.minutes / 60, minute: event.minutes % 60)
        return (
          DeviceActivityEvent.Name(event.name),
          DeviceActivityEvent(applications: [token], threshold: threshold, includesPastActivity: timer.wholeDay)
        )
      }
      do {
        try center.startMonitoring(
          DeviceActivityName(timer.name),
          during: DeviceActivitySchedule(intervalStart: parts(timer.start), intervalEnd: parts(timer.end), repeats: false),
          events: Dictionary(events, uniquingKeysWith: { a, _ in a }))
        state.running[timer.name] = timer.signature
      } catch {
        // The others still start; this one is tried again at the next change
        log(error)
        state.running[timer.name] = nil
        failure = error
      }
    }
    return failure
  }

  private static func parts(_ ms: Int) -> DateComponents {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = localZone
    return calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date(ms))
  }
}

/// What stands under the cover's second button. The order is the order on it.
enum CoverChoice: String {
  case ask = "Ask Sol for more time"
  case half = "Urgent, open for 30 minutes"
  case more = "Other urgent times"

  static func all(_ cover: (words: CoverWords, why: Why)) -> [CoverChoice] {
    cover.why == .limit && !cover.words.sold ? [.ask, .half, .more] : [.half, .more]
  }
}
