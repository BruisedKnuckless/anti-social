/*
 * AntiSocial reels tweaks. Injected at document start, after blocker.js.
 * The same file ships in the iOS app (anti-social/anti_social) and the
 * Android app (anti_social_android): keep the two copies identical.
 *
 *  1. Save: a bookmark button above Like on every reel, built from a copy of
 *     the Like button so it gets the same size, colour and shadow. Saving
 *     goes through Instagram's own save mutation (the one its Save button
 *     on posts uses), so it lands in your Saved collection.
 *  2. Tap a reel to pause / play it. Double-tap to like it (heart pop).
 *     Instagram's tap-to-mute is switched off; the first tap turns sound on
 *     and it stays on for the next reels.
 *
 * When Instagram changes its markup, edit LABELS / IG below.
 */
(function () {
  if (window.__AS_REELS_LOADED) return;
  window.__AS_REELS_LOADED = true;

  // ---- Everything Instagram-specific in one place -------------------------
  // aria-labels on Instagram's own icons (English UI).
  var LABELS = {
    like: ['Like'],
    unlike: ['Unlike'],
    comment: ['Comment'],
    save: ['Save'],
    unsave: ['Remove', 'Unsave', 'Saved']
  };
  // Instagram's own modules (window.require), found by name at runtime.
  var IG = {
    relay: 'relay-runtime',
    environment: 'PolarisRelayEnvironment',
    saveMutation: 'usePolarisSaveMediaSaveMutation.graphql',
    unsaveMutation: 'usePolarisSaveMediaUnsaveMutation.graphql',
    mediaRecord: 'polarisGetXDTMediaDict',
    navChain: 'IGNavChain',
    recordId: function (pk) { return 'XDTMediaDict:' + pk; }
  };
  var DOUBLE_TAP_MS = 320;
  var DOUBLE_TAP_SLOP = 40; // px between the two taps

  function svgSel(names) {
    return names.map(function (n) { return 'svg[aria-label="' + n + '"]'; }).join(', ');
  }
  var LIKE_SEL = svgSel(LABELS.like.concat(LABELS.unlike));
  var COMMENT_SEL = svgSel(LABELS.comment);
  var SAVE_SEL = svgSel(LABELS.save.concat(LABELS.unsave));
  var CELL = 'data-as-save-cell';

  function onReels() { return /^\/reels?\//.test(location.pathname); }

  function igRequire(name) {
    try { return typeof window.require === 'function' ? window.require(name) : null; } catch (e) { return null; }
  }

  // ---- Talk to Dart (haptics) ------------------------------------------------
  function haptic() {
    var b = window.flutter_inappwebview;
    if (b && b.callHandler) b.callHandler('asEvent', { type: 'haptic', data: null });
  }

  // ---- Styles (our own <style>, separate from blocker/skin CSS) -------------
  var CSS = [
    '[' + CELL + '] { cursor: pointer; -webkit-tap-highlight-color: transparent; }',
    '[' + CELL + '] svg { transition: transform .18s cubic-bezier(.2,.9,.3,1.4); }',
    '[' + CELL + '][data-busy] svg { opacity: .6; }',
    '[' + CELL + '].as-pop svg { transform: scale(1.25); }',
    '.as-heart { position: fixed; z-index: 2147483000; width: 96px; height: 96px;',
    '  margin: -48px 0 0 -48px; pointer-events: none; color: #fff;',
    '  filter: drop-shadow(0 4px 14px rgba(0,0,0,.35));',
    '  animation: as-heart .9s cubic-bezier(.2,.9,.3,1) forwards; }',
    '.as-heart svg { width: 100%; height: 100%; display: block; }',
    '@keyframes as-heart {',
    '  0% { transform: scale(0) rotate(-12deg); opacity: 0; }',
    '  15% { transform: scale(1.2) rotate(-12deg); opacity: 1; }',
    '  30% { transform: scale(.95) rotate(-12deg); }',
    '  45% { transform: scale(1) rotate(-12deg); }',
    '  80% { transform: scale(1) rotate(-12deg) translateY(0); opacity: 1; }',
    '  100% { transform: scale(.7) rotate(-12deg) translateY(-60px); opacity: 0; } }',
    '.as-reel-toast { position: fixed; left: 50%; top: calc(env(safe-area-inset-top) + 56px);',
    '  transform: translateX(-50%); z-index: 2147483000; padding: 10px 16px; border-radius: 999px;',
    '  background: rgba(30,30,30,.92); color: #fff; font: 600 14px/1.2 -apple-system, system-ui, Roboto, sans-serif;',
    '  pointer-events: none; animation: as-toast 2.2s ease forwards; }',
    '@keyframes as-toast { 0% { opacity: 0; transform: translate(-50%, -8px); }',
    '  10%, 85% { opacity: 1; transform: translate(-50%, 0); } 100% { opacity: 0; } }'
  ].join('\n');
  function ensureStyle() {
    if (document.getElementById('as-reels-style')) return;
    var s = document.createElement('style');
    s.id = 'as-reels-style';
    s.textContent = CSS;
    (document.head || document.documentElement).appendChild(s);
  }

  // ---- Icons (drawn here, not copied from Instagram) ------------------------
  var BOOKMARK = 'M6.5 3.5h11a1 1 0 0 1 1 1v15.6a.6.6 0 0 1-.97.47L12 16.2l-5.53 4.37a.6.6 0 0 1-.97-.47V4.5a1 1 0 0 1 1-1Z';
  function bookmarkSvg(saved, size) {
    return '<svg aria-label="' + (saved ? 'Remove' : 'Save') + '" data-as-save-icon="1" role="img"' +
      ' width="' + size + '" height="' + size + '" viewBox="0 0 24 24">' +
      '<path d="' + BOOKMARK + '" fill="' + (saved ? 'currentColor' : 'none') + '"' +
      ' stroke="currentColor" stroke-width="2" stroke-linejoin="round"/></svg>';
  }
  var HEART = 'M12 21.2c-.3 0-.6-.1-.8-.3C5.3 15.8 2 12.8 2 8.9 2 5.9 4.4 3.5 7.3 3.5c1.9 0 3.6 1 4.7 2.5 1.1-1.5 2.8-2.5 4.7-2.5 2.9 0 5.3 2.4 5.3 5.4 0 3.9-3.3 6.9-9.2 12-.2.2-.5.3-.8.3Z';

  // ---- Finding reels -----------------------------------------------------------
  function labelOf(svg) { return svg ? svg.getAttribute('aria-label') : null; }

  // A reel = the smallest box around a <video> that also holds a Like button.
  function reelOf(el) {
    while (el && el !== document.body) {
      if (el.querySelector && el.querySelector('video') && el.querySelector(LIKE_SEL)) return el;
      el = el.parentElement;
    }
    return null;
  }

  function reels() {
    var out = [];
    var vids = document.querySelectorAll('video');
    for (var i = 0; i < vids.length; i++) {
      var r = reelOf(vids[i]);
      if (r && out.indexOf(r) < 0) out.push(r);
    }
    return out;
  }

  function likeIcon(reel) { return reel.querySelector(LIKE_SEL); }
  function clickable(svg) { return svg.closest('[role="button"], button') || svg.parentElement; }
  function isLiked(reel) { return LABELS.unlike.indexOf(labelOf(likeIcon(reel))) >= 0; }

  function isCurrent(reel) {
    var r = reel.getBoundingClientRect(), mid = window.innerHeight / 2;
    return r.top <= mid && r.bottom >= mid;
  }

  // ---- 1. Save button ----------------------------------------------------------
  // The cell (Like icon + count) we copy, and the column it sits in.
  function likeCell(reel) {
    var icon = likeIcon(reel);
    if (!icon) return null;
    var cell = clickable(icon);
    while (cell.parentElement && cell.parentElement !== reel &&
           !cell.parentElement.querySelector(COMMENT_SEL)) {
      cell = cell.parentElement;
    }
    return cell.parentElement && cell.parentElement !== reel ? cell : clickable(icon);
  }

  function nativeSave(reel) {
    var all = reel.querySelectorAll(SAVE_SEL);
    for (var i = 0; i < all.length; i++) {
      if (!all[i].closest('[' + CELL + ']') && all[i].getClientRects().length) return all[i];
    }
    return null;
  }

  function addSaveButton(reel) {
    if (reel.querySelector('[' + CELL + ']')) return;
    if (nativeSave(reel)) return; // Instagram already shows one here
    var cell = likeCell(reel);
    if (!cell || !cell.parentElement) return;

    var copy = cell.cloneNode(true);
    copy.setAttribute(CELL, '1');
    copy.removeAttribute('id');
    var ids = copy.querySelectorAll('[id]');
    for (var i = 0; i < ids.length; i++) ids[i].removeAttribute('id');

    // Swap the heart for a bookmark at the same size; drop the like count.
    var heart = copy.querySelector(LIKE_SEL);
    var size = (heart && (heart.getAttribute('width') || heart.getBoundingClientRect().width)) || 24;
    if (heart) {
      var holder = document.createElement('span');
      holder.innerHTML = bookmarkSvg(false, size);
      var mark = holder.firstChild;
      // Instagram's class on the heart gives it the white colour and shadow.
      copyLook(heart, mark);
      heart.parentNode.replaceChild(mark, heart);
    }
    var walker = document.createTreeWalker(copy, NodeFilter.SHOW_TEXT, null);
    var texts = [];
    while (walker.nextNode()) texts.push(walker.currentNode);
    texts.forEach(function (t) { t.nodeValue = ''; });

    var btn = copy.querySelector('[role="button"], button') || copy;
    btn.setAttribute('role', 'button');
    btn.setAttribute('aria-label', 'Save');
    btn.setAttribute('data-as-save-btn', '1');
    btn.setAttribute('tabindex', '0');
    // Instagram's own listeners never see taps on our button.
    ['mousedown', 'mouseup', 'pointerdown', 'pointerup', 'touchstart', 'touchend'].forEach(function (type) {
      copy.addEventListener(type, function (e) { e.stopPropagation(); }, true);
    });
    copy.addEventListener('click', function (e) {
      e.preventDefault();
      e.stopPropagation();
      toggleSave(reel, copy);
    }, true);

    cell.parentElement.insertBefore(copy, cell);
    paintFromStore(reel, copy);
  }

  function paint(cell, saved) {
    var state = saved ? '1' : '0';
    if (cell.getAttribute('data-saved') === state) return;
    cell.setAttribute('data-saved', state);
    var icon = cell.querySelector('[data-as-save-icon]');
    if (!icon) return;
    var size = icon.getAttribute('width') || 24;
    var holder = document.createElement('span');
    holder.innerHTML = bookmarkSvg(saved, size);
    var mark = holder.firstChild;
    copyLook(icon, mark);
    icon.parentNode.replaceChild(mark, icon);
    var btn = cell.hasAttribute('data-as-save-btn') ? cell : cell.querySelector('[data-as-save-btn]');
    if (btn) btn.setAttribute('aria-label', saved ? 'Remove' : 'Save');
  }

  // Same class / inline style / colour as the icon it replaces.
  function copyLook(from, to) {
    ['class', 'style', 'color'].forEach(function (a) {
      var v = from.getAttribute(a);
      if (v != null) to.setAttribute(a, v);
    });
  }

  function pop(cell) {
    cell.classList.add('as-pop');
    setTimeout(function () { cell.classList.remove('as-pop'); }, 180);
  }

  // Which post a reel is: its own /reel/<code> link, or the address bar when
  // it is the reel on screen (instagram.com updates it as you swipe).
  function shortcode(reel) {
    var links = reel.querySelectorAll('a[href]');
    for (var i = 0; i < links.length; i++) {
      var m = /^(?:https:\/\/www\.instagram\.com)?\/(?:reel|p)\/([A-Za-z0-9_-]{6,})/.exec(links[i].getAttribute('href'));
      if (m) return m[1];
    }
    if (isCurrent(reel)) {
      var p = /^\/reels?\/([A-Za-z0-9_-]{6,})\/?$/.exec(location.pathname);
      if (p && p[1] !== 'audio') return p[1];
    }
    return null;
  }

  // Instagram shortcodes are the media id written in base64 (URL alphabet).
  var ABC = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
  function mediaId(reel) {
    var code = shortcode(reel);
    if (!code || typeof BigInt !== 'function') return null;
    code = code.slice(0, 11);
    var id = BigInt(0);
    for (var i = 0; i < code.length; i++) {
      var v = ABC.indexOf(code.charAt(i));
      if (v < 0) return null;
      id = id * BigInt(64) + BigInt(v);
    }
    return id.toString();
  }

  // The reel's record in Instagram's own data store (what its UI reads).
  function mediaRecord(pk) {
    var env = igRequire(IG.environment);
    try { return env ? env.getStore().getSource().get(IG.recordId(pk)) : null; } catch (e) { return null; }
  }

  // Saved state as Instagram knows it: true / false / null (unknown).
  function storeSaved(pk) {
    var r = pk && mediaRecord(pk);
    return r && typeof r.has_viewer_saved === 'boolean' ? r.has_viewer_saved : null;
  }

  function paintFromStore(reel, cell) {
    if (cell.hasAttribute('data-busy')) return;
    var s = storeSaved(mediaId(reel));
    if (s !== null) paint(cell, s);
  }

  // Runs Instagram's own save / unsave mutation through its own network
  // layer (all the tokens its Save button sends), and updates its store.
  function commitSave(pk, save) {
    return new Promise(function (resolve, reject) {
      var relay = igRequire(IG.relay);
      var env = igRequire(IG.environment);
      var mutation = igRequire(save ? IG.saveMutation : IG.unsaveMutation);
      if (!relay || !relay.commitMutation || !env || !mutation) {
        reject(new Error('Instagram save is unavailable'));
        return;
      }
      var input = { media_id: pk };
      if (save) {
        var rec = mediaRecord(pk) || {};
        if (rec.inventory_source != null) input.inventory_source = rec.inventory_source;
        if (rec.logging_info_token != null) input.logging_info_token = rec.logging_info_token;
        try {
          var chain = igRequire(IG.navChain);
          var inst = chain && chain.getInstance && chain.getInstance();
          if (inst && inst.getNavChainForSend) input.nav_chain = inst.getNavChainForSend();
        } catch (e) { /* optional */ }
      }
      var setSaved = function (store) {
        var get = igRequire(IG.mediaRecord);
        var r = null;
        try { r = typeof get === 'function' ? get(store, pk) : store.get(IG.recordId(pk)); } catch (e) { r = null; }
        if (r) r.setValue(save, 'has_viewer_saved');
      };
      relay.commitMutation(env, {
        mutation: mutation,
        variables: { input: input },
        optimisticUpdater: setSaved,
        updater: setSaved,
        onCompleted: function (resp, errors) {
          if (errors && errors.length) reject(new Error(errors[0].message || 'failed'));
          else resolve(resp);
        },
        onError: reject
      });
    });
  }

  function toggleSave(reel, cell) {
    if (cell.hasAttribute('data-busy')) return;
    var pk = mediaId(reel);
    if (!pk) { toast("Couldn't find this reel. Try again in a moment."); return; }
    var next = cell.getAttribute('data-saved') !== '1';
    paint(cell, next);
    pop(cell);
    haptic();
    cell.setAttribute('data-busy', '');
    commitSave(pk, next).then(function () {
      toast(next ? 'Saved' : 'Removed from saved');
    }).catch(function () {
      paint(cell, !next);
      toast(next ? "Couldn't save. Try again." : "Couldn't remove. Try again.");
    }).then(function () { cell.removeAttribute('data-busy'); });
  }

  function toast(text) {
    var old = document.querySelector('.as-reel-toast');
    if (old) old.remove();
    var t = document.createElement('div');
    t.className = 'as-reel-toast';
    t.textContent = text;
    document.body.appendChild(t);
    setTimeout(function () { t.remove(); }, 2300);
  }

  // ---- 2. Taps: tap = pause/play, double-tap = like, no tap-to-mute -----------
  // Buttons, links and text (caption, "more", author) keep working normally.
  // A huge "button" covering the video is Instagram's player area: not a control.
  function isControl(target, reel) {
    var c = target.closest('a, button, [role="button"], [role="link"], input, textarea, select, label, ' +
      '[contenteditable="true"], span, h1, h2, h3, time, [' + CELL + ']');
    if (!c || !reel.contains(c) || c === reel) return false;
    var r = c.getBoundingClientRect(), rr = reel.getBoundingClientRect();
    return r.width * r.height < rr.width * rr.height * 0.4;
  }

  function videoOf(reel) { return reel.querySelector('video'); }

  // Sound: off until the first tap (browsers require a tap), then on for
  // every reel that starts playing.
  var soundOn = false;
  function unmute(v) {
    if (!v || !v.muted) return;
    v.muted = false;
    // Some web views pause a video unmuted outside a tap: keep it playing.
    if (v.paused) {
      v.play().catch(function () { v.muted = true; v.play().catch(function () {}); });
    }
  }
  document.addEventListener('play', function (e) {
    if (soundOn && onReels() && e.target && e.target.tagName === 'VIDEO') unmute(e.target);
  }, true);

  function togglePlay(v) {
    if (!v) return;
    if (v.paused) v.play().catch(function () {});
    else v.pause();
  }

  function showHeart(x, y) {
    var h = document.createElement('div');
    h.className = 'as-heart';
    h.style.left = x + 'px';
    h.style.top = y + 'px';
    h.innerHTML = '<svg viewBox="0 0 24 24"><path d="' + HEART + '" fill="currentColor"/></svg>';
    document.body.appendChild(h);
    setTimeout(function () { h.remove(); }, 950);
  }

  function like(reel, x, y) {
    showHeart(x, y);
    haptic();
    // Like only: a double-tap never takes a like away (same as the app).
    if (!isLiked(reel)) {
      var icon = likeIcon(reel);
      if (icon) clickable(icon).click();
    }
  }

  // Instagram's player toggles mute on mousedown/mouseup (not click), so all
  // of these are stopped before its (React) listeners see them. Touch and
  // pointer events pass through, so swiping between reels still works.
  var SWALLOW = ['mousedown', 'mouseup', 'click', 'dblclick'];
  var lastTap = null;
  function onTap(e) {
    if (!onReels() || !e.isTrusted) return;
    var reel = reelOf(e.target);
    if (!reel || isControl(e.target, reel)) return;

    e.preventDefault();
    e.stopPropagation();
    e.stopImmediatePropagation();
    if (e.type !== 'click') return;

    var v = videoOf(reel);
    // Done inside the tap itself, which is what lets sound play.
    soundOn = true;
    unmute(v);

    var now = Date.now();
    if (lastTap && lastTap.reel === reel && now - lastTap.t < DOUBLE_TAP_MS &&
        Math.abs(e.clientX - lastTap.x) < DOUBLE_TAP_SLOP &&
        Math.abs(e.clientY - lastTap.y) < DOUBLE_TAP_SLOP) {
      // Second tap: undo the first tap's pause/play, then like.
      togglePlay(v);
      lastTap = null;
      like(reel, e.clientX, e.clientY);
    } else {
      // Pause/play right away (inside the tap, so play() is allowed).
      togglePlay(v);
      lastTap = { reel: reel, t: now, x: e.clientX, y: e.clientY };
    }
  }
  // Capture on window runs before Instagram's (React) listeners.
  SWALLOW.forEach(function (type) { window.addEventListener(type, onTap, true); });

  // ---- Keep it applied as Instagram re-renders ---------------------------------
  function sweep() {
    if (!onReels() || !document.body) return;
    ensureStyle();
    var list = reels();
    for (var i = 0; i < list.length; i++) {
      addSaveButton(list[i]);
      if (isCurrent(list[i])) {
        var cell = list[i].querySelector('[' + CELL + ']');
        if (cell) paintFromStore(list[i], cell);
      }
    }
  }

  var scheduled = false;
  function schedule() {
    if (scheduled) return;
    scheduled = true;
    setTimeout(function () {
      requestAnimationFrame(function () { scheduled = false; sweep(); });
    }, 200);
  }
  function start() {
    new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
    window.addEventListener('scroll', schedule, true); // reels scroll inside a box
    sweep();
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', start);
  } else {
    start();
  }
})();
