import '../blocking/block_level.dart';
import '../core/constants.dart';

// Same file in the iOS and Android apps: keep the two copies identical.

/// What to do with a navigation. Pure Dart so it is easy to unit test.
sealed class NavDecision {
  const NavDecision();
}

/// Let it load.
class NavAllow extends NavDecision {
  const NavAllow();
}

/// Silently drop it (e.g. `instagram://` "open in app" links).
class NavCancel extends NavDecision {
  const NavCancel();
}

/// Open outside the app (Safari / mail / phone).
class NavExternal extends NavDecision {
  const NavExternal(this.uri);
  final Uri uri;
}

/// Load [target] instead.
class NavRedirect extends NavDecision {
  const NavRedirect(this.target, this.reason);
  final Uri target;
  final String reason;
}

/// Refuse to open it, stay where we are.
class NavBlock extends NavDecision {
  const NavBlock(this.reason);
  final String reason;
}

final Uri homeUri = Uri.parse(kHomeUrl);
final Uri searchUri = Uri.parse(kSearchUrl);

/// Hosts that may load inside the app. Everything else opens in the browser.
const List<String> kAllowedHosts = [
  'instagram.com',
  'cdninstagram.com',
  'facebook.com', // "Log in with Facebook"
  'fbcdn.net',
  'fbsbx.com',
];

/// Schemes the web view handles itself.
const Set<String> _webSchemes = {'http', 'https', 'about', 'blob', 'data'};

/// Schemes we hand to the OS.
const Set<String> _externalSchemes = {'mailto', 'tel', 'sms'};

bool isAllowedHost(String host) {
  final h = host.toLowerCase();
  return kAllowedHosts.any((d) => h == d || h.endsWith('.$d'));
}

bool isInstagramHost(String host) {
  final h = host.toLowerCase();
  return h == 'instagram.com' || h.endsWith('.instagram.com');
}

/// `/reels/` -> `/reels`, but `/` stays `/`.
String normalizePath(String path) {
  if (path.isEmpty) return '/';
  final stripped = path.replaceAll(RegExp(r'/+$'), '');
  return stripped.isEmpty ? '/' : stripped;
}

final Uri inboxUri = Uri.parse(kInboxUrl);

/// `/<user>/reels` and `/<user>/tagged`: a profile's reels and tagged tabs.
final RegExp _profileTab = RegExp(r'^/([^/]+)/(reels|tagged)$');

/// First path parts that are Instagram pages, not usernames.
const Set<String> _notUsernames = {
  'explore', 'direct', 'accounts', 'stories', 'p', 'reel', 'reels',
};

const String kReelsBlockedReason = 'Reels are blocked';
const String kPostsBlockedReason = 'Posts and reels are blocked';
const String kStoriesBlockedReason = 'Stories are blocked';
const String kExploreBlockedReason = "Explore is blocked. Here's Search";

/// Path-only rules for instagram.com, shared by full loads and SPA route
/// changes. Mirror of decide() in blocker.js.
NavDecision decideInstagramPath(String rawPath, BlockPolicy policy) {
  final p = normalizePath(rawPath);
  final tab = _profileTab.firstMatch(p);
  final isProfileTab = tab != null && !_notUsernames.contains(tab.group(1));

  // Reels feed: removed at Focus, closed for the day when the timer ran out.
  if (p == '/reels' || p.startsWith('/reels/')) {
    if (policy.blockReels) return NavRedirect(homeUri, kReelsBlockedReason);
    if (policy.reelsExpired) return const NavBlock(kReelsExpiredTitle);
  }

  // Single reels, e.g. sent in a DM.
  if (p == '/reel' || p.startsWith('/reel/')) {
    if (policy.reelsExpired) return const NavBlock(kReelsExpiredTitle);
    if (policy.blockPosts) return const NavBlock(kPostsBlockedReason);
  }

  if (policy.blockPosts && (p == '/p' || p.startsWith('/p/'))) {
    return const NavBlock(kPostsBlockedReason);
  }

  // Profile tabs: reels tab at Focus, reels + tagged at Messages Only.
  if (isProfileTab &&
      (policy.lockProfiles || (policy.blockReels && tab.group(2) == 'reels'))) {
    return NavRedirect(homeUri.replace(path: '/${tab.group(1)}/'),
        policy.lockProfiles ? kPostsBlockedReason : kReelsBlockedReason);
  }

  if (policy.blockExplore &&
      (p == '/explore' ||
          (p.startsWith('/explore/') && !p.startsWith('/explore/search')))) {
    return NavRedirect(searchUri, kExploreBlockedReason);
  }

  if (policy.blockStories && (p == '/stories' || p.startsWith('/stories/'))) {
    return NavRedirect(policy.blockFeed ? inboxUri : homeUri, kStoriesBlockedReason);
  }

  // Messages Only: home opens your inbox, quietly (empty reason).
  if (policy.blockFeed && p == '/') return NavRedirect(inboxUri, '');

  return const NavAllow();
}

/// Full decision for any URL the web view wants to open.
///
/// [isMainFrame] is false for iframes; those are only checked for scheme so
/// Instagram's own embeds keep working.
NavDecision decideNavigation(Uri uri, BlockPolicy policy,
    {bool isMainFrame = true}) {
  final scheme = uri.scheme.toLowerCase();

  if (_externalSchemes.contains(scheme)) return NavExternal(uri);
  // instagram://, itms-apps://, fb:// ... never jump to another app.
  if (!_webSchemes.contains(scheme)) return const NavCancel();
  if (scheme != 'http' && scheme != 'https') return const NavAllow();
  if (!isMainFrame) return const NavAllow();

  final host = uri.host.toLowerCase();

  // Instagram's link shim: l.instagram.com/?u=<real url>
  if (host == 'l.instagram.com') {
    final target = Uri.tryParse(uri.queryParameters['u'] ?? '');
    if (target != null && target.hasScheme) {
      return isAllowedHost(target.host)
          ? decideNavigation(target, policy)
          : NavExternal(target);
    }
  }

  if (!isAllowedHost(host)) return NavExternal(uri);
  if (isInstagramHost(host)) return decideInstagramPath(uri.path, policy);
  return const NavAllow();
}
