// Same tests in the iOS and Android apps (they share lib/blocking/).
import 'dart:convert';

import 'package:anti_social/blocking/block_level.dart';
import 'package:anti_social/blocking/blocking_settings.dart';
import 'package:anti_social/blocking/reel_timer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BlockPolicy', () {
    test('each level includes the ones below it', () {
      final flags = BlockLevel.values.map((l) => BlockPolicy.of(l).toJson()).toList();
      for (var i = 1; i < flags.length; i++) {
        for (final key in ['hideAds', 'hideSuggested', 'blockReels', 'blockExplore', 'blockStories', 'blockFeed', 'blockPosts', 'lockProfiles']) {
          if (flags[i - 1][key] == true) expect(flags[i][key], isTrue, reason: '$key at level $i');
        }
      }
    });
    test('level 0 blocks nothing', () {
      final json = BlockPolicy.of(BlockLevel.off).toJson()..remove('level');
      expect(json.values, everyElement(isFalse));
    });
    test('the reel timer only exists at level 2', () {
      expect(BlockPolicy.of(BlockLevel.reelTimer).reelTimer, isTrue);
      expect(BlockPolicy.of(BlockLevel.focus).reelTimer, isFalse);
      expect(BlockPolicy.of(BlockLevel.noAds, reelTimeUp: true).reelsExpired, isFalse);
      expect(BlockPolicy.of(BlockLevel.reelTimer, reelTimeUp: true).reelsExpired, isTrue);
    });
    test('policy JSON for the page has every flag', () {
      final json = BlockPolicy.of(BlockLevel.messagesOnly).toJson();
      expect(json['level'], 4);
      expect(json.keys, containsAll(['hideAds', 'reelsExpired', 'lockProfiles']));
    });
    test('reels watch paths', () {
      expect(isReelsWatchPath('/reels/'), isTrue);
      expect(isReelsWatchPath('/reels/abc/'), isTrue);
      expect(isReelsWatchPath('/reel/abc/'), isTrue);
      expect(isReelsWatchPath('/'), isFalse);
      expect(isReelsWatchPath('/some.user/reels/'), isFalse);
      expect(isReelsWatchPath('/direct/inbox/'), isFalse);
    });
    test('reel limit is clamped to 5-60 in steps of 5', () {
      expect(ReelLimit.clamp(1), 5);
      expect(ReelLimit.clamp(90), 60);
      expect(ReelLimit.clamp(22), 20);
    });
  });

  group('BlockingSettings', () {
    test('defaults, persistence and notifications', () async {
      SharedPreferences.setMockInitialValues({'blocker_config_v1': '{"blockReels":true}'});
      final s1 = await BlockingSettings.load();
      expect(s1.level, BlockingSettings.defaultLevel);
      expect(s1.reelMinutes, ReelLimit.fallback);
      var notified = 0;
      s1.addListener(() => notified++);
      await s1.setLevel(BlockLevel.messagesOnly);
      await s1.setReelMinutes(42);
      expect(notified, 2);

      final s2 = await BlockingSettings.load();
      expect(s2.level, BlockLevel.messagesOnly);
      expect(s2.reelMinutes, 40);
      // The old per-feature toggles are cleaned up.
      expect((await SharedPreferences.getInstance()).getString('blocker_config_v1'), isNull);
    });

    test('corrupt values fall back to defaults', () async {
      SharedPreferences.setMockInitialValues({'blocking_v2': 'not json'});
      final s = await BlockingSettings.load();
      expect(s.level, BlockingSettings.defaultLevel);
    });

    test('the guard can refuse a change (hook for friction)', () async {
      SharedPreferences.setMockInitialValues({'blocking_v2': jsonEncode({'level': 3, 'reelMinutes': 15})});
      final s = await BlockingSettings.load();
      s.guard = (from, to) async => to.value >= from.value;
      expect(await s.setLevel(BlockLevel.off), isFalse);
      expect(s.level, BlockLevel.focus);
      expect(await s.setLevel(BlockLevel.messagesOnly), isTrue);
    });
  });

  group('ReelTimer', () {
    late DateTime now;
    DateTime clock() => now;

    Future<(BlockingSettings, ReelTimer)> make({int level = 2, int minutes = 5, Map<String, Object>? extra}) async {
      SharedPreferences.setMockInitialValues({
        'blocking_v2': jsonEncode({'level': level, 'reelMinutes': minutes}),
        ...?extra,
      });
      final s = await BlockingSettings.load();
      final t = await ReelTimer.load(s, clock: clock);
      addTearDown(t.dispose);
      return (s, t);
    }

    setUp(() => now = DateTime(2026, 12, 13, 20));

    test('counts only on reels pages', () async {
      final (_, t) = await make();
      t.tick();
      expect(t.usedSeconds, 0);
      t.setPath('/reels/');
      expect(t.isRunning, isTrue);
      expect(t.showCountdown, isTrue);
      t.tick();
      t.tick();
      expect(t.usedSeconds, 2);
      t.setPath('/direct/inbox/');
      expect(t.isRunning, isFalse);
      t.tick();
      expect(t.usedSeconds, 2);
    });

    test('reels sent in messages count too', () async {
      final (_, t) = await make();
      t.setPath('/reel/abc/');
      t.tick();
      expect(t.usedSeconds, 1);
    });

    test('does not count at other levels', () async {
      final (_, t) = await make(level: 1);
      t.setPath('/reels/');
      expect(t.isRunning, isFalse);
      expect(t.showCountdown, isFalse);
    });

    test('time up stops the timer and expires reels', () async {
      final (_, t) = await make(minutes: 5);
      t.setPath('/reels/');
      for (var i = 0; i < 5 * 60; i++) {
        t.tick();
      }
      expect(t.timeUp, isTrue);
      expect(t.isRunning, isFalse);
      expect(t.remainingSeconds, 0);
      expect(t.policy.reelsExpired, isTrue);
      expect(t.showCountdown, isFalse);
    });

    test('raising the limit gives the rest of the new limit', () async {
      final (s, t) = await make(minutes: 5);
      t.setPath('/reels/');
      for (var i = 0; i < 5 * 60; i++) {
        t.tick();
      }
      await s.setReelMinutes(10);
      expect(t.timeUp, isFalse);
      expect(t.remainingSeconds, 5 * 60);
    });

    test('used time survives a restart on the same day', () async {
      await make(extra: {'reel_time_day': '2026-12-13', 'reel_time_used_s': 120});
      final s = await BlockingSettings.load();
      final t = await ReelTimer.load(s, clock: clock);
      addTearDown(t.dispose);
      expect(t.usedSeconds, 120);
    });

    test('a new day starts from zero', () async {
      final (_, t) = await make(extra: {'reel_time_day': '2026-12-12', 'reel_time_used_s': 300});
      expect(t.usedSeconds, 0);
      t.setPath('/reels/');
      t.tick();
      now = DateTime(2026, 12, 14, 0, 0, 5);
      expect(t.usedSeconds, 0);
      expect(t.policy.reelsExpired, isFalse);
    });
  });
}
