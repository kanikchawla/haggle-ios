import DeviceActivity
import FamilyControls
import HaggleCore
import ManagedSettings
import UIKit
import UserNotifications
import _DeviceActivity_SwiftUI

/// The real phone: Screen Time counts and closes, and the App Group carries the plan to the extensions.
@MainActor final class ScreenTimePhone: Phone {
  private var known: [PhoneApp]?

  private var status: AuthorizationStatus { AuthorizationCenter.shared.authorizationStatus }

  func permissions() async -> Permissions {
    let notes = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    let status = status
    let out = Permissions(
      screenTime: status == .approved || status == .approvedWithDataAccess, data: status == .approvedWithDataAccess,
      notifications: [.authorized, .provisional, .ephemeral].contains(notes))
    // Sol's one offer a day must not be spent on a message nobody sees
    if (try? Shared.look { state, _ in state.notifications }) != out.notifications {
      do { try Shared.change { state, _ in state.notifications = out.notifications } } catch { log(error) }
    }
    if out.data, known == nil { do { _ = try await installed() } catch { log(error) } }
    return out
  }

  func allow(_ permission: Permission) async {
    if permission == .notifications {
      let asked = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus != .notDetermined
      if asked { return await settings(UIApplication.openNotificationSettingsURLString) }
      _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
      return
    }
    do { try await AuthorizationCenter.shared.requestAuthorization(for: .individual) } catch { log(error) }
    // iOS asks for the data once only: after that it is a switch in Settings
    if status == .approved { await settings(UIApplication.openSettingsURLString) }
  }
  private func settings(_ link: String) async { if let url = URL(string: link) { await UIApplication.shared.open(url) } }

  func installed() async throws -> [PhoneApp] {
    var tokens = Shared.tokens()
    // Haggle itself, and what must always stay open
    let never: Set = [Bundle.main.bundleIdentifier ?? "", "com.apple.mobilephone", "com.apple.Preferences"]
    var apps: [PhoneApp] = []
    for app in try await FamilyActivityData.shared.installedApplications {
      guard let id = app.bundleIdentifier, let name = app.localizedDisplayName, let token = app.token, !never.contains(id) else { continue }
      tokens[id] = token
      apps.append(PhoneApp(id: id, name: name))
    }
    try Shared.save(tokens)
    AppIcons.tokens = tokens
    apps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    known = apps
    return apps
  }

  /// Minutes by day and app.
  private func usage(from: Int, to: Int) async throws -> [String: [String: Double]] {
    let filter = DeviceActivityFilter(segment: .daily(during: DateInterval(start: date(from), end: date(to))), devices: .init([.iPhone]))
    var out: [String: [String: Double]] = [:]
    for try await data in DeviceActivityData.activityData(filteredBy: filter, using: .live) {
      for await segment in data.activitySegments {
        let day = dayOf(Int(segment.dateInterval.start.timeIntervalSince1970 * 1000))
        for await category in segment.categories {
          for await app in category.applications {
            guard let id = app.application.bundleIdentifier else { continue }
            out[day, default: [:]][id, default: 0] += app.totalActivityDuration / 60
          }
        }
      }
      // One answer is enough: this may go on as the numbers change
      break
    }
    return out
  }

  func todayUsage() async throws -> [String: Double] {
    let now = nowMs()
    let today = dayOf(now)
    var used = try await usage(from: midnight(now), to: now)[today] ?? [:]
    try Shared.change { state, _ in
      for app in state.engine.apps {
        state.sawUse(app, used[app] ?? 0, on: today)
        // A timer can know of a minute before the total does
        used[app] = max(used[app] ?? 0, state.used[today]?[app] ?? 0)
      }
    }
    return used
  }

  func dailyUsage(since day: String) async throws -> [String: [String: Double]] {
    let today = midnight(nowMs())
    let days = dayNumber(dayOf(today)) - dayNumber(day)
    guard status == .approvedWithDataAccess, days > 0 else { return [:] }
    return try await usage(from: midnight(today, days: -days), to: today)
  }

  func setPlan(_ plan: BlockerPlan) throws {
    let names = Dictionary((known ?? []).map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    try Shared.change { state, t in
      state.engine.setPlan(plan, t)
      state.labels.merge(names.filter { state.engine.apps.contains($0.key) }) { _, new in new }
    }
  }
  func readEvents() throws -> [BlockerEvent] { try Shared.look { state, _ in state.engine.readEvents() } }
  func ackEvents(upTo id: Int) throws { try Shared.change { state, _ in state.engine.ack(id) } }
  func start() throws { try Shared.change { state, _ in state.on = true } }
  func stop() throws { try Shared.change { state, _ in state.on = false } }
  func clear() throws { try Shared.change { state, _ in state.clear() } }

  var watching: Bool {
    let (on, apps) = (try? Shared.look { state, _ in (state.on, state.engine.apps) }) ?? (false, [])
    return on && (apps.isEmpty || !Shared.timers.activities.isEmpty)
  }

  func takeRoute() -> String? {
    guard let (route, at) = try? Shared.look({ state, _ in (state.route, state.routeAt) }), let route else { return nil }
    do { try Shared.change { state, _ in state.route = nil } } catch { log(error) }
    // From long ago, when Haggle never got to open
    return nowMs() - at < 5 * minuteMs ? route : nil
  }

  func openApp(_ id: String) async -> Bool {
    // iOS opens another app only by a link that app answers to
    guard let link = links[id], let url = URL(string: link) else { return false }
    return await UIApplication.shared.open(url)
  }
}

private let links = [
  "com.burbn.instagram": "instagram://app", "com.google.ios.youtube": "youtube://", "com.atebits.Tweetie2": "twitter://timeline",
  "com.zhiliaoapp.musically": "snssdk1233://", "com.facebook.Facebook": "fb://", "com.toyopagroup.picaboo": "snapchat://",
  "com.reddit.Reddit": "reddit://", "net.whatsapp.WhatsApp": "whatsapp://", "ph.telegra.Telegraph": "tg://", "pinterest": "pinterest://",
  "com.netflix.Netflix": "nflx://", "com.spotify.client": "spotify://", "com.linkedin.LinkedIn": "linkedin://",
  "com.hammerandchisel.discord": "discord://", "tv.twitch": "twitch://", "com.burbn.barcelona": "barcelona://",
  "com.apple.mobilesafari": "x-web-search://", "com.google.chrome.ios": "googlechrome://",
]
