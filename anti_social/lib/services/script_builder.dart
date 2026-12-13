import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../blocking/block_level.dart';

const String kCssAsset = 'assets/inject/blocker.css';
const String kJsAsset = 'assets/inject/blocker.js';
const String kSkinAsset = 'assets/inject/skin.css';
const String kReelsAsset = 'assets/inject/reels.js';

/// `window.__AS_CONFIG = {...};` (the level's flags, see [BlockPolicy]).
String configScriptSource(BlockPolicy policy) =>
    'window.__AS_CONFIG = ${jsonEncode(policy.toJson())};';

/// Stores the CSS on window (so blocker.js can re-add it if React removes it)
/// and adds the <style> right away, before Instagram paints anything.
String cssInjectorSource(String css) => '''
(function () {
  window.__AS_CSS = ${jsonEncode(css)};
  if (document.getElementById('as-style')) return;
  var s = document.createElement('style');
  s.id = 'as-style';
  s.textContent = window.__AS_CSS;
  (document.head || document.documentElement).appendChild(s);
})();
''';

/// JS that pushes a new config into an already-loaded page.
String liveUpdateSource(BlockPolicy policy) =>
    'window.__AS_CONFIG = ${jsonEncode(policy.toJson())};'
    'if (window.__AS_UPDATE) { window.__AS_UPDATE(${jsonEncode(policy.toJson())}); }';

String? _css;
String? _js;
String? _reelsJs;

/// Builds the document-start user scripts: config -> CSS -> engine -> reels.
Future<List<UserScript>> buildUserScripts(BlockPolicy policy,
    {AssetBundle? bundle}) async {
  final b = bundle ?? rootBundle;
  _css ??= '${await b.loadString(kCssAsset)}\n${await b.loadString(kSkinAsset)}';
  _js ??= await b.loadString(kJsAsset);
  _reelsJs ??= await b.loadString(kReelsAsset);

  UserScript script(String source) => UserScript(
        groupName: 'antisocial',
        source: source,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: true,
      );

  return [
    script(configScriptSource(policy)),
    script(cssInjectorSource(_css!)),
    script(_js!),
    script(_reelsJs!),
  ];
}

/// Native WKWebView content rules (iOS): the fastest, most stable hides.
/// Only simple href selectors go here; everything else lives in blocker.css.
List<ContentBlocker> buildContentBlockers(BlockPolicy policy) {
  if (!policy.blockReels) return const [];
  return [
    ContentBlocker(
      trigger: ContentBlockerTrigger(urlFilter: r'.*instagram\.com.*'),
      action: ContentBlockerAction(
        type: ContentBlockerActionType.CSS_DISPLAY_NONE,
        selector: 'a[href="/reels/"]',
      ),
    ),
  ];
}
