import DeviceActivity
import HaggleCore
import UserNotifications

/// iOS wakes this when a timer starts or ends, or an app reaches some minutes of use.
final class Monitor: DeviceActivityMonitor {
  private func wake() {
    do { try Shared.change { _, _ in } } catch { log(error) }
  }
  override func intervalDidStart(for activity: DeviceActivityName) { wake() }
  override func intervalDidEnd(for activity: DeviceActivityName) { wake() }

  override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
    guard let event = HaggleCore.Timer.Event(name: event.rawValue) else { return wake() }
    var note: (title: String, body: String, link: String)?
    do {
      try Shared.change { state, t in
        guard let message = state.fired(event, timer: activity.rawValue, t) else { return }
        let label = state.labels[event.app] ?? "This app"
        switch message {
        case .warning(let app):
          let words = warningWords(label)
          note = (words.title, words.body, "haggle://five-left/\(app)")
        case .offer(let app, let offer):
          let words = offerWords(label, offer)
          note = (words.title, words.body, "haggle://sell/\(app)")
        }
      }
    } catch { log(error) }
    guard let note else { return }
    let content = UNMutableNotificationContent()
    (content.title, content.body, content.sound) = (note.title, note.body, .default)
    content.userInfo = ["link": note.link]
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: note.link, content: content, trigger: nil))
  }
}
