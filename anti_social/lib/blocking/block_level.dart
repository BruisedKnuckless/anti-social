// Shared by the iOS app (anti-social/anti_social) and the Android app
// (anti_social_android). Keep the two copies of lib/blocking/ identical.
import 'package:flutter/foundation.dart';

/// The one blocking setting: a level from 0 (nothing blocked) to 4
/// (messages only). Each level includes everything the levels below block.
enum BlockLevel {
  off(
    'Off',
    'Instagram as usual. Nothing is blocked.',
    ['Nothing is blocked'],
  ),
  noAds(
    'No Ads',
    'Sponsored posts and ads are hidden from your feed.',
    ['Sponsored posts and ads'],
  ),
  reelTimer(
    'Reel Timer',
    'Reels get a daily time limit. When it runs out, reels stay closed until tomorrow.',
    ['Sponsored posts and ads', 'Reels after your daily time, including reels sent in messages'],
  ),
  focus(
    'Focus',
    'No Reels and no Explore. Your feed only shows people you follow.',
    ['Sponsored posts and ads', 'The Reels tab and the Reels feed', 'Suggested posts and accounts', 'The Explore grid (Search still works)'],
  ),
  messagesOnly(
    'Messages Only',
    'Instagram becomes a messaging app. You can search for people, but no posts, stories or reels.',
    ['Your feed, stories and reels', 'Posts and reels sent in messages', 'Posts and reels on every profile'],
  );

  const BlockLevel(this.title, this.description, this.blocked);

  /// Short name under the slider and in the header.
  final String title;

  /// One sentence about what the level does.
  final String description;

  /// What this level hides, shown as a list.
  final List<String> blocked;

  /// 0-4, the slider position.
  int get value => index;

  static BlockLevel fromValue(int v) =>
      values[v.clamp(0, values.length - 1)];
}

/// Daily reel time choices for [BlockLevel.reelTimer], in minutes.
abstract final class ReelLimit {
  static const int min = 5;
  static const int max = 60;
  static const int step = 5;
  static const int fallback = 15;

  static int clamp(int minutes) {
    final c = minutes.clamp(min, max);
    return (c / step).round() * step;
  }
}

/// Text shown (as a native alert) whenever reels are closed for the day.
const String kReelsExpiredTitle = 'Your reel time has expired';

/// What is blocked right now: the level plus today's reel timer. Dart's URL
/// rules and blocker.js read the same flags (sent to the page as JSON).
@immutable
class BlockPolicy {
  const BlockPolicy({
    this.level = BlockLevel.off,
    this.hideAds = false,
    this.reelTimer = false,
    this.reelsExpired = false,
    this.hideSuggested = false,
    this.blockReels = false,
    this.blockExplore = false,
    this.blockStories = false,
    this.blockFeed = false,
    this.blockPosts = false,
    this.lockProfiles = false,
  });

  factory BlockPolicy.of(BlockLevel level, {bool reelTimeUp = false}) {
    final l = level.value;
    return BlockPolicy(
      level: level,
      hideAds: l >= 1,
      reelTimer: level == BlockLevel.reelTimer,
      reelsExpired: level == BlockLevel.reelTimer && reelTimeUp,
      hideSuggested: l >= 3,
      blockReels: l >= 3,
      blockExplore: l >= 3,
      blockStories: l >= 4,
      blockFeed: l >= 4,
      blockPosts: l >= 4,
      lockProfiles: l >= 4,
    );
  }

  final BlockLevel level;

  /// Sponsored posts / ads in the feed.
  final bool hideAds;

  /// Level 2: time spent on reels pages counts down.
  final bool reelTimer;

  /// Level 2 and today's time is used up: every reel page is closed
  /// (the Reels tab stays, tapping it shows [kReelsExpiredTitle]).
  final bool reelsExpired;

  /// Suggested posts, "Suggested for you" accounts: only people you follow.
  final bool hideSuggested;

  /// The Reels tab, the `/reels/` feed and profile reels tabs.
  final bool blockReels;

  /// The Explore grid; the Search tab opens plain Search instead.
  final bool blockExplore;

  /// The stories tray and `/stories/` pages (including highlights).
  final bool blockStories;

  /// The home feed; home opens your messages instead.
  final bool blockFeed;

  /// Single posts and reels (`/p/…`, `/reel/…`), e.g. ones sent in DMs.
  final bool blockPosts;

  /// Profiles show a notice instead of their posts and reels.
  final bool lockProfiles;

  /// Single reels at `/reel/<id>` (the ones people send you).
  bool get blockSingleReels => blockPosts || reelsExpired;

  /// Any reels page at all (`/reels/…` and `/reel/…`).
  bool get blockReelPages => blockReels || reelsExpired;

  Map<String, dynamic> toJson() => {
        'level': level.value,
        'hideAds': hideAds,
        'reelTimer': reelTimer,
        'reelsExpired': reelsExpired,
        'hideSuggested': hideSuggested,
        'blockReels': blockReels,
        'blockExplore': blockExplore,
        'blockStories': blockStories,
        'blockFeed': blockFeed,
        'blockPosts': blockPosts,
        'lockProfiles': lockProfiles,
      };

  @override
  bool operator ==(Object other) =>
      other is BlockPolicy &&
      other.level == level &&
      other.reelsExpired == reelsExpired;

  @override
  int get hashCode => Object.hash(level, reelsExpired);

  @override
  String toString() => 'BlockPolicy(${toJson()})';
}

/// Instagram pages where you watch reels: the Reels feed and single reels.
/// Time on these pages counts against the daily reel timer.
bool isReelsWatchPath(String path) {
  final p = path.isEmpty ? '/' : path;
  return p == '/reels' ||
      p.startsWith('/reels/') ||
      p == '/reel' ||
      p.startsWith('/reel/');
}
