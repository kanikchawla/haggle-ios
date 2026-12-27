import HaggleCore
import ManagedSettings

/// The cover's buttons.
final class ShieldAction: ShieldActionDelegate {
  override func handle(
    action: ManagedSettings.ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void
  ) {
    var response = ShieldActionResponse.close
    do {
      guard let id = Shared.tokens().first(where: { $0.value == application })?.key else { return completionHandler(.close) }
      try Shared.change { state, t in
        // Open again already: saving puts the cover away
        guard let cover = state.cover(id, t) else { return }
        let choices = CoverChoice.all(cover)
        let index: Int? =
          switch action {
          case .firstSecondarySubmenuItemPressed: 0
          case .secondSecondarySubmenuItemPressed: 1
          case .thirdSecondarySubmenuItemPressed: 2
          default: nil
          }
        // The second button itself, should iOS ever send it without its menu
        let choice = index.flatMap { choices.indices.contains($0) ? choices[$0] : nil } ?? (action == .secondaryButtonPressed ? .more : nil)
        switch choice {
        case .half:
          state.engine.urgent(id, .minutes(30), t)
          // Taking the cover away shows the app
          response = .defer
        case .ask, .more:
          state.route = "\(choice == .ask ? "ask" : "urgent")/\(id)"
          state.routeAt = t.now
          response = .openParentalControlsApp
        case nil: if cover.why != .focus { state.engine.left(id, t) }
        }
      }
    } catch { log(error) }
    completionHandler(response)
  }
}
