/*
 * Anti-Social blocker engine (Android app). Injected at document start after
 * window.__AS_CONFIG (the blocking level's flags, BlockPolicy in Dart),
 * __AS_SELECTORS and __AS_CSS are set by script_builder.dart.
 *
 * The path rules in decide() mirror lib/utils/url_rules.dart, and the level
 * behaviour matches the iOS app's blocker.js.
 */
(function () {
  'use strict';
  // Main frame only (Android may also inject into iframes).
  if (window.top !== window) return;
  if (window.__AS_LOADED) return;
  window.__AS_LOADED = true;

  var cfg = window.__AS_CONFIG || {};
  var sel = window.__AS_SELECTORS || {};
  var css = window.__AS_CSS || '';
  var STYLE_ID = 'as-style';

  // ---------------------------------------------------------------- bridge
  var queue = [];
  function bridgeReady() {
    return !!(window.flutter_inappwebview && window.flutter_inappwebview.callHandler);
  }
  function send(msg) {
    try { window.flutter_inappwebview.callHandler('asEvent', msg); } catch (e) {}
  }
  function notify(type, data) {
    var msg = { type: type, data: data === undefined ? null : data };
    if (bridgeReady()) send(msg); else queue.push(msg);
  }
  window.addEventListener('flutterInAppWebViewPlatformReady', function () {
    queue.splice(0).forEach(send);
  });

  // ----------------------------------------------------------------- style
  function ensureStyle() {
    if (document.getElementById(STYLE_ID)) return;
    var s = document.createElement('style');
    s.id = STYLE_ID;
    s.textContent = css;
    (document.head || document.documentElement).appendChild(s);
  }

  function applyClasses() {
    var h = document.documentElement;
    if (!h) return;
    h.classList.toggle('as-hide-ads', !!cfg.hideAds);
    h.classList.toggle('as-hide-suggested', !!cfg.hideSuggested);
    h.classList.toggle('as-block-reels', !!cfg.blockReels);
    h.classList.toggle('as-block-stories', !!cfg.blockStories);
    h.classList.toggle('as-block-explore', !!cfg.blockExplore);
    h.classList.toggle('as-block-feed', !!cfg.blockFeed);
  }

  // ---------------------------------------------------------------- routes
  // Same text as Dart (kReelsExpiredTitle): Dart shows it as an alert.
  var REELS_EXPIRED = 'Your reel time has expired';
  var NOT_USERNAMES = ['explore', 'direct', 'accounts', 'stories', 'p', 'reel', 'reels'];

  function norm(p) {
    var s = (p || '/').replace(/\/+$/, '');
    return s === '' ? '/' : s;
  }

  // Returns null (allowed), {redirect: path, reason} or {block: true, reason}.
  // Mirror of decideInstagramPath() in url_rules.dart.
  function decide(path) {
    var p = norm(path);
    var tab = /^\/([^/]+)\/(reels|tagged)$/.exec(p);
    if (tab && NOT_USERNAMES.indexOf(tab[1]) !== -1) tab = null;
    if (p === '/reels' || p.indexOf('/reels/') === 0) {
      if (cfg.blockReels) return { redirect: '/', reason: 'Reels are blocked' };
      if (cfg.reelsExpired) return { block: true, reason: REELS_EXPIRED };
    }
    if (p === '/reel' || p.indexOf('/reel/') === 0) {
      if (cfg.reelsExpired) return { block: true, reason: REELS_EXPIRED };
      if (cfg.blockPosts) return { block: true, reason: 'Posts and reels are blocked' };
    }
    if (cfg.blockPosts && (p === '/p' || p.indexOf('/p/') === 0)) {
      return { block: true, reason: 'Posts and reels are blocked' };
    }
    if (tab && (cfg.lockProfiles || (cfg.blockReels && tab[2] === 'reels'))) {
      return { redirect: '/' + tab[1] + '/', reason: cfg.lockProfiles ? 'Posts and reels are blocked' : 'Reels are blocked' };
    }
    if (cfg.blockExplore && (p === '/explore' ||
        (p.indexOf('/explore/') === 0 && p.indexOf('/explore/search') !== 0))) {
      return { redirect: '/explore/search/', reason: "Explore is blocked. Here's Search" };
    }
    if (cfg.blockStories && (p === '/stories' || p.indexOf('/stories/') === 0)) {
      return { redirect: cfg.blockFeed ? '/direct/inbox/' : '/', reason: 'Stories are blocked' };
    }
    if (cfg.blockFeed && p === '/') return { redirect: '/direct/inbox/', reason: '' };
    return null;
  }

  var lastRedirect = 0;
  function onRoute() {
    var d = decide(location.pathname);
    if (!d) return;
    var now = Date.now();
    if (now - lastRedirect < 1000) return; // avoid loops
    lastRedirect = now;
    notify('blocked', { path: location.pathname, reason: d.reason });
    if (d.redirect) location.replace(d.redirect);
    else if (history.length > 1) history.back();
    else location.replace(cfg.blockFeed ? '/direct/inbox/' : '/');
  }

  ['pushState', 'replaceState'].forEach(function (fn) {
    var orig = history[fn];
    history[fn] = function () {
      var r = orig.apply(this, arguments);
      try { onRoute(); } catch (e) {}
      return r;
    };
  });
  window.addEventListener('popstate', onRoute);

  // Link taps: first line of the URL guard (Dart's onLoadStart is the backup).
  var APP_SCHEMES = /^(instagram|intent|fb|market|itms-apps|itms-appss):/i;
  var IN_APP_HOSTS = /(^|\.)(instagram\.com|cdninstagram\.com|facebook\.com|fbcdn\.net|fbsbx\.com)$/i;
  document.addEventListener('click', function (e) {
    var a = e.target && e.target.closest && e.target.closest('a[href]');
    if (!a) return;
    var href = a.getAttribute('href') || '';
    function stop() { e.preventDefault(); e.stopImmediatePropagation(); }

    // Never jump to the native Instagram app or an app store.
    if (APP_SCHEMES.test(href)) { stop(); return; }

    var url;
    try { url = new URL(href, location.href); } catch (err) { return; }
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return;

    // Other websites (incl. l.instagram.com link redirects) open outside.
    if (url.hostname === 'l.instagram.com' || !IN_APP_HOSTS.test(url.hostname)) {
      stop(); notify('open_external', url.href); return;
    }

    if (!/(^|\.)instagram\.com$/i.test(url.hostname)) return;
    var d = decide(url.pathname);
    if (!d) return;
    stop();
    notify('blocked', { path: url.pathname, reason: d.reason });
    if (d.redirect) location.assign(d.redirect);
  }, true);

  // ----------------------------------------------------------------- sweep
  function tag(el, token) {
    var cur = (el.getAttribute('data-as-tag') || '').split(' ').filter(Boolean);
    if (cur.indexOf(token) === -1) {
      cur.push(token);
      el.setAttribute('data-as-tag', cur.join(' '));
    }
  }

  function leafWithText(root, texts) {
    if (!texts || !texts.length) return [];
    var out = [];
    var nodes = root.querySelectorAll('span, div, h2, h3, button, a');
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i];
      if (n.children.length) continue;
      var t = (n.textContent || '').trim();
      if (texts.indexOf(t) !== -1) out.push(n);
    }
    return out;
  }

  // Climb from a story item to the outermost wrapper that only holds the tray.
  function storyTray(item) {
    var el = item.parentElement; // the horizontal scroller
    if (!el) return null;
    while (el.parentElement && el.parentElement.children.length === 1 &&
           el.parentElement.tagName !== 'MAIN') {
      el = el.parentElement;
    }
    return el;
  }

  function sweepStories(main) {
    var items = main.querySelectorAll(sel.storyItem || '[aria-label^="Story by"]');
    var item = items[0] || leafWithText(main, sel.storyItemText)[0];
    if (!item) return false;
    // "Your story" text sits inside its item; climb to the role=button.
    if (!item.matches(sel.storyItem || '')) item = item.closest('[role="button"]') || item;
    var tray = storyTray(item);
    if (tray && !tray.contains(main.querySelector(sel.feedPost || 'article'))) {
      tag(tray, 'stories');
      return true;
    }
    return false;
  }

  // Ads (level 1+) and posts from people you don't follow (level 3+) get
  // separate tags so each level hides only its own.
  function sweepPosts() {
    var posts = document.querySelectorAll(sel.feedPost || 'article');
    for (var i = 0; i < posts.length; i++) {
      var a = posts[i];
      if (leafWithText(a, sel.adText).length) tag(a, 'ad');
      if (leafWithText(a, sel.suggestedText).length || leafWithText(a, sel.followText).length) {
        tag(a, 'suggested');
      }
    }
  }

  function sweepOpenApp() {
    var hits = leafWithText(document.body, sel.openAppText);
    for (var i = 0; i < hits.length; i++) {
      var el = hits[i];
      // Hide the whole fixed banner if there is one, else just the button.
      var target = el, p = el;
      for (var d = 0; p && d < 6; d++, p = p.parentElement) {
        if (getComputedStyle(p).position === 'fixed') { target = p; break; }
      }
      tag(target, 'openapp');
    }
  }

  // ---- Messages Only: profiles without posts --------------------------------
  // Hides the posts/reels grid and the tabs on every profile and shows
  // PROFILE_NOTE in their place. Clicks on posts are blocked by decide().
  var PROFILE_NOTE = 'This person’s shared posts and reels are blocked by AntiSocial';
  var LOCK_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" ' +
    'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4.5" y="10.5" width="15" height="10" rx="2.5"/>' +
    '<path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/></svg>';

  function isProfilePage() {
    var m = /^\/([A-Za-z0-9._]+)\/?$/.exec(location.pathname);
    return !!m && NOT_USERNAMES.concat(['notifications']).indexOf(m[1]) === -1;
  }

  function sweepProfile() {
    var h = document.documentElement;
    var on = !!cfg.lockProfiles && isProfilePage();
    h.classList.toggle('as-profile-locked', on);
    var note = document.getElementById('as-profile-note');
    if (!on) { if (note) note.remove(); return; }
    var main = document.querySelector('main');
    if (!main) return;
    var header = main.querySelector('header');
    // The grid: the outermost box around the first post tile that holds
    // neither the profile header nor the followers link.
    var tile = main.querySelector('a[href*="/p/"], a[href*="/reel/"]');
    var grid = null;
    if (tile) {
      grid = tile;
      while (grid.parentElement && grid.parentElement !== main &&
             !grid.parentElement.querySelector('header, a[href$="/followers/"]')) {
        grid = grid.parentElement;
      }
      tag(grid, 'profile-grid');
    }
    var tabs = main.querySelector('[role="tablist"]');
    if (tabs) tag(tabs, 'profile-tabs');
    if (!note) {
      note = document.createElement('div');
      note.id = 'as-profile-note';
      note.innerHTML = LOCK_ICON + '<div class="as-pn-text"></div>';
      note.querySelector('.as-pn-text').textContent = PROFILE_NOTE;
    }
    var anchor = tabs || grid;
    if (anchor) {
      if (anchor.previousElementSibling !== note) anchor.insertAdjacentElement('beforebegin', note);
    } else if (header && header.nextElementSibling !== note) {
      header.insertAdjacentElement('afterend', note);
    }
  }

  var foundStories = false;
  function sweep() {
    if (!document.body) return;
    ensureStyle();
    var main = document.querySelector('main') || document.body;
    if (sweepStories(main)) foundStories = true;
    sweepPosts();
    sweepOpenApp();
    sweepProfile();
  }

  // ------------------------------------------------------- observe + boot
  var pending = false;
  var observer = new MutationObserver(function () {
    if (pending) return;
    pending = true;
    requestAnimationFrame(function () { pending = false; sweep(); });
  });

  function healthCheck() {
    if (location.pathname !== '/') return;
    var missing = [];
    if (!document.querySelector((sel.reelsNav || []).join(',') || 'x-none')) missing.push('reelsNav');
    if (!document.querySelector(sel.feedPost || 'article')) missing.push('feedPost');
    if (!foundStories) missing.push('storyTray');
    if (missing.length) notify('selector_missing', missing);
  }

  function boot() {
    sweep();
    observer.observe(document.body, { childList: true, subtree: true });
    setTimeout(healthCheck, 6000);
  }

  window.__AS_ENSURE = function () { ensureStyle(); applyClasses(); sweep(); };
  window.__AS_UPDATE = function (next) {
    for (var k in next) cfg[k] = next[k];
    applyClasses(); sweep(); onRoute();
  };

  ensureStyle();
  applyClasses();
  onRoute();
  if (document.body) boot();
  else document.addEventListener('DOMContentLoaded', boot);
  notify('loaded', location.pathname);
})();
