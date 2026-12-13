// Shared by the iOS and Android apps. Keep the two copies of lib/blocking/
// identical.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'block_level.dart';
import 'blocking_settings.dart';

/// Today's reel time at [BlockLevel.reelTimer].
///
/// Counts one second at a time, only while all of these are true:
///  * the level is Reel Timer and today's time isn't used up,
///  * a reels page is open (the Reels feed or a reel sent in a message),
///  * the app is on screen (not in the background or closed).
///
/// The used time is saved, so closing the app doesn't reset it. It starts
/// from zero again at local midnight.
class ReelTimer extends ChangeNotifier {
  ReelTimer._(this._prefs, this._settings, this._clock, this._day, this._used) {
    _settings.addListener(_onSettingsChanged);
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    _armMidnight();
  }

  static const _dayKey = 'reel_time_day';
  static const _usedKey = 'reel_time_used_s';

  final SharedPreferences _prefs;
  final BlockingSettings _settings;
  final DateTime Function() _clock;
  late final AppLifecycleListener _lifecycle;

  String _day;
  int _used;
  bool _onReelsPage = false;
  bool _foreground = true;
  Timer? _ticker;
  Timer? _midnight;
  int _unsaved = 0;

  static Future<ReelTimer> load(BlockingSettings settings,
      {SharedPreferences? prefs, DateTime Function()? clock}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final now = clock ?? DateTime.now;
    final today = _dayOf(now());
    final savedDay = p.getString(_dayKey);
    final used = savedDay == today ? (p.getInt(_usedKey) ?? 0) : 0;
    return ReelTimer._(p, settings, now, today, used);
  }

  static String _dayOf(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// Seconds of reels watched today.
  int get usedSeconds {
    _rollOver();
    return _used;
  }

  int get limitSeconds => _settings.reelMinutes * 60;

  int get remainingSeconds => (limitSeconds - usedSeconds).clamp(0, limitSeconds);

  /// Today's reel time is used up (only matters at [BlockLevel.reelTimer]).
  bool get timeUp => usedSeconds >= limitSeconds;

  /// The policy the page and the URL rules should use right now.
  BlockPolicy get policy => BlockPolicy.of(_settings.level, reelTimeUp: timeUp);

  /// Whether a reels page is open (set from the web view's URL).
  bool get onReelsPage => _onReelsPage;

  /// Show the countdown over the reels page.
  bool get showCountdown =>
      _settings.level == BlockLevel.reelTimer && _onReelsPage && !timeUp;

  bool get isRunning => _ticker != null;

  /// Call on every URL change of the web view.
  void setPath(String path) {
    final on = isReelsWatchPath(path);
    if (on == _onReelsPage) return;
    _onReelsPage = on;
    _update();
    notifyListeners();
  }

  void _onLifecycle(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg == _foreground) return;
    _foreground = fg;
    if (!fg) _save();
    _rollOver();
    _update();
  }

  void _onSettingsChanged() {
    _update();
    notifyListeners();
  }

  bool get _shouldRun =>
      _settings.level == BlockLevel.reelTimer &&
      _onReelsPage &&
      _foreground &&
      !timeUp;

  void _update() {
    if (_shouldRun) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => tick());
    } else if (_ticker != null) {
      _ticker!.cancel();
      _ticker = null;
      _save();
    }
  }

  /// One second of reels. Public for tests.
  @visibleForTesting
  void tick() {
    _rollOver();
    if (!_shouldRun) {
      _update();
      return;
    }
    _used++;
    if (++_unsaved >= 5 || timeUp) _save();
    if (timeUp) _update();
    notifyListeners();
  }

  /// A new day: start from zero.
  void _rollOver() {
    final today = _dayOf(_clock());
    if (today == _day) return;
    _day = today;
    _used = 0;
    _save();
    // Listeners re-read the policy: reels reopen at midnight.
    scheduleMicrotask(notifyListeners);
  }

  /// Reopens reels at midnight even if the app sits open on another page.
  void _armMidnight() {
    _midnight?.cancel();
    final now = _clock();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      _rollOver();
      _update();
      _armMidnight();
    });
  }

  void _save() {
    _unsaved = 0;
    _prefs.setString(_dayKey, _day);
    _prefs.setInt(_usedKey, _used);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _midnight?.cancel();
    _save();
    _lifecycle.dispose();
    _settings.removeListener(_onSettingsChanged);
    super.dispose();
  }
}
