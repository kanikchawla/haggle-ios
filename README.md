# Haggle for iPhone

A native SwiftUI version of the Android app [Haggle](https://github.com/Lakshay1509/haggle). It needs an iPhone on **iOS 26.5 or later**,
a Mac with Xcode, and a **paid Apple Developer membership** (Apple allows Screen Time apps on paid accounts only).

## Run it on your iPhone

1. **Add your Apple ID.** Xcode > Settings > Apple Accounts > +. Use the account that has the membership.
2. **Fill in `Config/Haggle.xcconfig`.**
   - `HAGGLE_ID`: an id nobody else uses, such as `com.yourname.haggle`.
   - `DEVELOPMENT_TEAM`: your ten-character Team ID, from developer.apple.com/account under Membership details.
   - `SOL_URL`: where Sol's server is, written `https:/$()/haggle-sol.your-name.workers.dev`, without `/sol`.
     Two slashes start a comment in this file, which is why `$()` sits between them.
     Left empty, a normal run from Xcode uses made-up replies. The Android repository's `server/README.md` says how to put Sol online.
3. **Open `Haggle.xcodeproj`** and let it finish loading.
4. **Connect the iPhone** by cable, unlock it and tap Trust.
5. **Turn on Developer Mode** on the iPhone: Settings > Privacy & Security > Developer Mode. It restarts.
   The switch appears once the phone has been connected to Xcode.
6. At the top of Xcode choose the **Haggle** scheme and **your iPhone**, then press Run (Cmd R).
   Xcode registers the ids, the app group and the Screen Time permission with Apple by itself.
7. In Haggle, tap **Allow Screen Time**, choose Continue, and allow app activity too.
   Without app activity Haggle can't list your apps or count minutes.

### If signing fails

- **"No account for team"**: the Apple ID from step 1 isn't in the team from step 2.
- **"Identifier is not available"**: somebody has that id. Pick another `HAGGLE_ID`.
- **"Provisioning profile doesn't include ... family-controls"**: select each of the four targets, open Signing &
  Capabilities and press Try Again. The account must be the paid one, and its owner may have to accept new terms
  at developer.apple.com/account.
- **App Group errors**: press the refresh button under App Groups for each target.

## Check these on the phone

The simulator has no Screen Time, so these have only been built, never seen working:

1. Your real apps are listed, and Today's minutes roughly match Settings > Screen Time.
2. Set a 5 minute limit on an app you have not used today, and use it for 5 minutes. The cover appears.
3. The cover's second button opens a menu with Ask Sol and the urgent times.
4. Agree a 5 minute deal, switch back to the app, and stay in it. It closes again on time.
5. A warning arrives about 5 minutes before a limit, if you allowed notifications.
6. Start a focus round. Your apps close, and open again in the break.
7. Turn on block hours that start in a few minutes. Your apps close on time, with Haggle not running.
8. Restart the phone. Limits still work.

## What differs from Android

- The cover is Apple's own screen with Haggle's words. Its layout can't be changed.
- After a deal, Haggle can open only some well-known apps. For the others you switch back yourself.
- "Longest visit" is gone, because Apple doesn't provide it.
- Screen Time can be some minutes late or off. Android checks every second.
- **Not ready for the App Store.** Reading app names and minutes works in development builds, but for App Store
  users only in the EU.

## The parts

| Folder | What it is |
| --- | --- |
| `App` | The screens, the design and the app itself |
| `HaggleKit` | The rules, storage, blocking engine and Sol's client, with their tests |
| `Shared` | Turns the engine's decisions into covers and timers |
| `Monitor`, `ShieldConfig`, `ShieldAction` | The three helpers iOS runs when Haggle isn't open |
| `Tools/parity` | Runs the Android app's own tests against the Swift rules |

## Tests

```
cd HaggleKit && swift test
```

```
Tools/parity/run.sh
```

If `swift test` can't find the testing library, put
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in front of it.

`Tools/` and the comments that mention `../lib` or `../server` refer to the Android repository,
[Lakshay1509/haggle](https://github.com/Lakshay1509/haggle). The parity tests run only when this folder sits inside it as `ios`.
There, its `.gitignore` leaves `/ios` out, and `npx expo prebuild --clean` could replace this folder, so don't run that.
