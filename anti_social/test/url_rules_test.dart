// Same tests in the iOS and Android apps (they share lib/utils/url_rules.dart).
import 'package:anti_social/blocking/block_level.dart';
import 'package:anti_social/utils/url_rules.dart';
import 'package:flutter_test/flutter_test.dart';

BlockPolicy at(int level, {bool timeUp = false}) =>
    BlockPolicy.of(BlockLevel.fromValue(level), reelTimeUp: timeUp);

NavDecision d(String url, BlockPolicy p) => decideNavigation(Uri.parse(url), p);

const ig = 'https://www.instagram.com';

void main() {
  group('level 0-1: reels, explore and stories open', () {
    for (final level in [0, 1]) {
      for (final path in ['/reels/', '/reel/Cxyz123/', '/explore/', '/stories/friend/1/', '/some.user/reels/', '/p/abc/']) {
        test('level $level allows $path', () => expect(d('$ig$path', at(level)), isA<NavAllow>()));
      }
    }
  });

  group('level 2: reel timer', () {
    test('reels open while time is left', () {
      expect(d('$ig/reels/', at(2)), isA<NavAllow>());
      expect(d('$ig/reel/Cxyz123/', at(2)), isA<NavAllow>());
    });
    test('time up: reels feed and DM reels are blocked with the expired message', () {
      final feed = d('$ig/reels/', at(2, timeUp: true));
      final dm = d('$ig/reel/Cxyz123/', at(2, timeUp: true));
      expect(feed, isA<NavBlock>());
      expect((feed as NavBlock).reason, kReelsExpiredTitle);
      expect((dm as NavBlock).reason, kReelsExpiredTitle);
    });
    test('time up only matters at level 2', () {
      expect(d('$ig/reels/', at(1, timeUp: true)), isA<NavAllow>());
    });
    test('explore and stories stay open', () {
      expect(d('$ig/explore/', at(2)), isA<NavAllow>());
      expect(d('$ig/stories/friend/1/', at(2)), isA<NavAllow>());
    });
  });

  group('level 3: focus', () {
    test('reels feed redirects home', () {
      final r = d('$ig/reels/', at(3)) as NavRedirect;
      expect(r.target.path, '/');
      expect(d('$ig/reels', at(3)), isA<NavRedirect>());
    });
    test('profile reels tab goes to the profile', () {
      expect((d('$ig/some.user/reels/', at(3)) as NavRedirect).target.path, '/some.user/');
    });
    test('tagged tab and reels sent in DMs still open', () {
      expect(d('$ig/some.user/tagged/', at(3)), isA<NavAllow>());
      expect(d('$ig/reel/Cxyz123/', at(3)), isA<NavAllow>());
      expect(d('$ig/p/abc/', at(3)), isA<NavAllow>());
    });
    test('explore grid goes to search; search stays', () {
      expect((d('$ig/explore/', at(3)) as NavRedirect).target.path, '/explore/search/');
      expect(d('$ig/explore/tags/cats/', at(3)), isA<NavRedirect>());
      expect(d('$ig/explore/search/', at(3)), isA<NavAllow>());
    });
    test('stories and the feed stay', () {
      expect(d('$ig/stories/friend/1/', at(3)), isA<NavAllow>());
      expect(d('$ig/', at(3)), isA<NavAllow>());
    });
  });

  group('level 4: messages only', () {
    test('home opens the inbox quietly', () {
      final r = d('$ig/', at(4)) as NavRedirect;
      expect(r.target.path, '/direct/inbox/');
      expect(r.reason, isEmpty);
    });
    test('posts and reels (e.g. sent in DMs) are blocked', () {
      expect(d('$ig/p/abc/', at(4)), isA<NavBlock>());
      expect(d('$ig/reel/Cxyz123/', at(4)), isA<NavBlock>());
    });
    test('stories go to the inbox', () {
      expect((d('$ig/stories/friend/1/', at(4)) as NavRedirect).target.path, '/direct/inbox/');
      expect(d('$ig/stories/highlights/123/', at(4)), isA<NavRedirect>());
    });
    test('profile reels and tagged tabs go to the profile', () {
      expect((d('$ig/some.user/tagged/', at(4)) as NavRedirect).target.path, '/some.user/');
      expect((d('$ig/some.user/reels/', at(4)) as NavRedirect).target.path, '/some.user/');
    });
    for (final path in ['/direct/inbox/', '/direct/t/123/', '/some.user/', '/explore/search/', '/accounts/edit/']) {
      test('allows $path', () => expect(d('$ig$path', at(4)), isA<NavAllow>()));
    }
  });

  group('always', () {
    final p = at(4);
    test('Instagram CDN and Facebook login load', () {
      expect(d('https://scontent.cdninstagram.com/v/x.jpg', p), isA<NavAllow>());
      expect(d('https://m.facebook.com/login/', p), isA<NavAllow>());
    });
    test('about:blank and blob', () {
      expect(d('about:blank', p), isA<NavAllow>());
      expect(d('blob:https://www.instagram.com/abc', p), isA<NavAllow>());
    });
    test('instagram:// and app store links are cancelled', () {
      expect(d('instagram://user?username=x', p), isA<NavCancel>());
      expect(d('itms-apps://apps.apple.com/app/id389801252', p), isA<NavCancel>());
    });
    test('external hosts open outside', () {
      final r = d('https://example.com/page', p);
      expect((r as NavExternal).uri.host, 'example.com');
      expect(d('https://notinstagram.com/', p), isA<NavExternal>());
    });
    test('mailto/tel open outside', () {
      expect(d('mailto:a@b.c', p), isA<NavExternal>());
      expect(d('tel:123', p), isA<NavExternal>());
    });
    test('l.instagram.com link shim unwraps to the real URL', () {
      final r = d('https://l.instagram.com/?u=https%3A%2F%2Fexample.com%2Fx&e=abc', p);
      expect((r as NavExternal).uri.toString(), 'https://example.com/x');
    });
    test('iframes are not policed by host', () {
      expect(decideNavigation(Uri.parse('https://example.com/embed'), p, isMainFrame: false),
          isA<NavAllow>());
    });
  });

  test('normalizePath', () {
    expect(normalizePath(''), '/');
    expect(normalizePath('/'), '/');
    expect(normalizePath('/reels/'), '/reels');
    expect(normalizePath('/a//'), '/a');
  });
}
