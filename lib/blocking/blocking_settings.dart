// Shared by the iOS and Android apps. Keep the two copies of lib/blocking/
// identical.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'block_level.dart';

/// Decides whether the level may change from [from] to [to]. The planned
/// "friction" feature plugs in here (challenges before lowering the level).
typedef LevelChangeGuard = Future<bool> Function(BlockLevel from, BlockLevel to);

/// The saved blocking level and daily reel time. Notifies listeners when
/// either changes; changes apply to the page right away.
class BlockingSettings extends ChangeNotifier {
  BlockingSettings._(this._prefs, this._level, this._reelMinutes);

  static const _key = 'blocking_v2';

  /// Level for a fresh install.
  static const BlockLevel defaultLevel = BlockLevel.reelTimer;

  final SharedPreferences _prefs;
  BlockLevel _level;
  int _reelMinutes;

  /// Asked before every level change. Null: every change is allowed.
  LevelChangeGuard? guard;

  BlockLevel get level => _level;

  /// Daily reel time for [BlockLevel.reelTimer], 5-60 minutes.
  int get reelMinutes => _reelMinutes;

  static Future<BlockingSettings> load({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    var level = defaultLevel;
    var minutes = ReelLimit.fallback;
    final raw = p.getString(_key);
    if (raw != null) {
      try {
        final json = (jsonDecode(raw) as Map).cast<String, dynamic>();
        if (json['level'] is int) level = BlockLevel.fromValue(json['level'] as int);
        if (json['reelMinutes'] is int) minutes = ReelLimit.clamp(json['reelMinutes'] as int);
      } catch (_) {
        // Corrupt value: keep the defaults.
      }
    }
    // Settings from the old per-feature toggles are not carried over.
    await p.remove('blocker_config_v1');
    return BlockingSettings._(p, level, minutes);
  }

  /// Changes the level if [guard] allows it. Returns whether it changed.
  Future<bool> setLevel(BlockLevel next) async {
    if (next == _level) return true;
    final g = guard;
    if (g != null && !await g(_level, next)) return false;
    _level = next;
    notifyListeners();
    await _save();
    return true;
  }

  Future<void> setReelMinutes(int minutes) async {
    final m = ReelLimit.clamp(minutes);
    if (m == _reelMinutes) return;
    _reelMinutes = m;
    notifyListeners();
    await _save();
  }

  Future<void> _save() => _prefs.setString(
      _key, jsonEncode({'level': _level.value, 'reelMinutes': _reelMinutes}));
}
