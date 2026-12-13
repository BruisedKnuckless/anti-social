# AntiSocial (Android)

Instagram's website in a WebView with a blocking level from 0 (nothing blocked) to 4 (messages only).
This is the Android app; the iOS app is `../anti-social/anti_social` and shares the blocking code.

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
flutter run -d emulator-5554     # or any Android device from `flutter devices`
```
Needs Flutter 3.50+ (Gradle 9.5, Android Gradle Plugin 9.3.1, Kotlin 2.4.20).

## Where things live
| Path | What |
|---|---|
| `assets/inject/blocker.js` / `blocker.css` | The blocker engine. Path rules in `decide()` mirror `lib/utils/url_rules.dart`. |
| `assets/inject/selectors.json` | Every Instagram selector and text match. Edit when Instagram changes. |
| `assets/inject/reels.js` | Save button above Like on reels, double-tap to like. |
| `lib/blocking/` | Levels, saved settings, reel timer, settings sheet, countdown and expired alert. |
| `lib/screens/web_screen.dart` | InAppWebView, script injection, URL guard, JS→Dart events, reel timer hookup. |
| `lib/screens/gallery_screen.dart` | Debug widget gallery: `flutter run --dart-define=GALLERY=true`. |

## Tests
```bash
flutter analyze
flutter test                                  # URL rules, levels, reel timer, goldens
flutter test --update-goldens test/goldens    # after an intentional UI change
```
