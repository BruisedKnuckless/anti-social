# AntiSocial (Flutter)

Instagram's website in a WebView with a blocking level from 0 (nothing blocked) to 4 (messages only).
This is the iOS app; the Android app is `../../anti_social_android` and shares the blocking code.

## Blocking levels
One slider in the settings sheet, levels 0-4. Each level includes the ones below it.

| Level | Name | What it blocks |
|---|---|---|
| 0 | Off | Nothing |
| 1 | No Ads | Sponsored posts and ads |
| 2 | Reel Timer | Reels after a daily limit (5-60 min). Counts only while a reels page is open and the app is on screen, including reels sent in DMs. A countdown shows at the top; when it hits zero, reels show "Your reel time has expired" until midnight. |
| 3 | Focus | The Reels tab and feed, suggested posts/accounts (feed = people you follow), the Explore grid (Search stays) |
| 4 | Messages Only | Feed (home opens the inbox), stories, posts and reels (also in DMs), every profile's posts and reels. Search for people still works. |

`lib/blocking/`, `lib/utils/url_rules.dart`, `assets/inject/reels.js` and `test/url_rules_test.dart` / `test/blocking_test.dart` are the same files in the iOS app (`anti-social/anti_social`) and the Android app (`anti_social_android`): change both copies together.
The sheet, countdown and alerts use Cupertino widgets on iPhone and Material 3 on Android (`useCupertino` in `native_style.dart`).
`BlockingSettings.guard` is the hook for the planned friction feature (challenges before lowering the level).

## Run
```bash
flutter pub get
flutter run            # pick an iOS simulator or your iPhone
```
For a real iPhone, open `ios/Runner.xcworkspace` in Xcode → Runner → Signing & Capabilities → pick your team.

## Where things live
| Path | What |
|---|---|
| `assets/inject/blocker.css` / `blocker.js` | The blocker engine. **All selectors are in `SELECTORS` / `TEXT` at the top of `blocker.js`.** Edit these when Instagram changes. |
| `assets/inject/skin.css` | The "native" look: + / logo / heart header, floating glass tab bar in native order, in-page settings button. Styles only `data-as-*` tags that `tagChrome()` in `blocker.js` adds. |
| `lib/utils/url_rules.dart` | URL guard (Dart). Keep its path rules in sync with `decide()` in `blocker.js`. |
| `assets/inject/reels.js` | Save button above Like on reels, double-tap to like. |
| `lib/blocking/` | Levels and their flags (`BlockPolicy`), saved level + reel minutes, the daily reel timer, the settings sheet, countdown pill and expired alert. |
| `lib/screens/web_screen.dart` | InAppWebView, script injection, URL guard hooks, JS→Dart events, reel timer hookup. |
| `lib/ui/` | Design tokens, theme and the few `As*` widgets the web screen uses (error view, skeleton, snackbar). |

## Debugging selectors
Debug builds are inspectable: iPhone/Simulator → Mac Safari → Develop → [device] → instagram.com.
The app logs `Blocker event: selector_missing {name: ...}` when a selector stops matching on the logged-in feed.

## Tests
```bash
flutter analyze
flutter test            # URL rules, levels, settings, reel timer
```
