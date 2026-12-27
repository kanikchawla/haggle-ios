import HaggleCore
import ManagedSettings
import ManagedSettingsUI
import UIKit

/// The cover's words and colours. iOS draws it, and decides where everything goes.
final class ShieldConfig: ShieldConfigurationDataSource {
  override func configuration(shielding application: Application) -> ShieldConfiguration { cover(application) }
  override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
    cover(application)
  }

  private func cover(_ app: Application) -> ShieldConfiguration {
    let id = app.bundleIdentifier ?? app.token.flatMap { token in Shared.tokens().first { $0.value == token }?.key }
    let found = id.flatMap { id in (try? Shared.look { state, t in state.cover(id, t) }) ?? nil }
    let night = UIColor(red: 0x0E / 255, green: 0x1C / 255, blue: 0x47 / 255, alpha: 1)
    let ink = UIColor(red: 0x0C / 255, green: 0x0D / 255, blue: 0x10 / 255, alpha: 1)
    guard let found else {
      // Open again a moment ago: iOS has yet to take the cover away
      return ShieldConfiguration(
        backgroundColor: night, icon: moon(), title: .init(text: "Opening again", color: .white),
        subtitle: .init(text: "Close this app and come back to it.", color: .white),
        primaryButtonLabel: .init(text: "OK", color: ink), primaryButtonBackgroundColor: .white)
    }
    let words = found.words
    return ShieldConfiguration(
      backgroundColor: night, icon: moon(), title: .init(text: "\(words.lead) \(words.italic)", color: .white),
      subtitle: .init(text: [words.body, words.note].compactMap { $0 }.joined(separator: "\n"), color: .white),
      primaryButtonLabel: .init(text: found.why == .focus ? "Back to focus" : "Leave it for today", color: ink),
      primaryButtonBackgroundColor: .white,
      secondaryButtonLabel: .init(text: CoverChoice.all(found).first == .ask ? "More time, or it’s urgent" : "It’s urgent", color: .white),
      secondaryButtonSubmenuItems: CoverChoice.all(found).map(\.rawValue))
  }

  private func moon() -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 210, height: 210)).image { context in
      let colors = [0xFFFFFF, 0xDCE8FF, 0x9DB8EE, 0x7F9FE2].map { UIColor(hex: $0).cgColor }
      let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.38, 0.78, 1])!
      let cg = context.cgContext
      cg.addEllipse(in: CGRect(x: 0, y: 0, width: 210, height: 210))
      cg.clip()
      let light = CGPoint(x: 80, y: 71)
      cg.drawRadialGradient(glow, startCenter: light, startRadius: 0, endCenter: light, endRadius: 190, options: .drawsAfterEndLocation)
      for (x, y, r, alpha) in [(135.0, 69.0, 17.0, 0.25), (84, 138, 26, 0.2), (149, 143, 11, 0.28)] {
        UIColor(hex: 0x6082CD).withAlphaComponent(alpha).setFill()
        cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
      }
    }
  }
}

extension UIColor {
  fileprivate convenience init(hex: Int) {
    self.init(
      red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
}
