# Haggle for iPhone: design

A native SwiftUI port of the Android app in this repository. Approved 2026-12-27 for the owner's own
iPhone: iOS 26.5 or later, signed for development with a paid Apple Developer membership.

**Goal.** Same screens, words, deal rules, focus rounds, block hours, selling, danger help and local
storage as Android. Sol's server (`../server`) is used as it is. Nothing outside `ios/` changes.

**Approaches considered.** (1) Screen Time with *data access*: real app names and minutes, so the
Android screens and rules carry over. (2) Tokens only: allowed on the App Store worldwide, but the app
could never know a name or a minute. (3) React Native with an iOS module: not native SwiftUI. Chosen: 1.

## Parts

| Part | Job |
| --- | --- |
| `HaggleKit/HaggleCore` | Rules, SQLite store, blocking engine, Sol client, danger check. No UIKit, no Screen Time. |
| `App` | Every screen in SwiftUI, `ScreenTimePhone` (the real `Blocker`), notifications, start-up. |
| `Shared` | Turns the engine's verdicts into shields and timers. Used by all four targets. |
| `Monitor` | Screen Time wakes it when minutes run out or a timed change is due. |
| `ShieldConfig`, `ShieldAction` | The cover's words and what its buttons do. |

## Android to iOS

| Android | iPhone |
| --- | --- |
| Service checking every second | Screen Time thresholds per app, and one timer per coming change |
| Overlay cover | Apple's shield with our words; "Leave it for today", and a menu under the second button |
| UsageStats | `DeviceActivityData` (needs data access) |
| Installed apps | `FamilyActivityData.installedApplications` |
| Notifications for warnings and offers | Local notifications sent by the monitor |
| Boot receiver, revive job, battery setting | Not needed: Screen Time survives restarts |
| Opening an app | Its URL scheme when it has a known one; else the person switches back |

## Rules that matter

- The engine and its verdict order are the Android ones. A plan that can't be read closes nothing.
- Apple allows 20 timers at once, each at least 15 minutes long. A change (deal over, block hours, focus)
  is the *start* of a timer, so it can be any time away, 5 minutes included.
- A threshold that fired counts as minutes used, even if Screen Time's own total lags behind.
- One lock and one file in the app group hold the engine. The database stays in the app alone.

## Not the same as Android

- The cover's layout, "Longest visit", and closing Haggle from a button: iOS has no way to do these.
- The developer-only test pages (`parts`, `blocker-test`, `?demo=1`) are not ported.
