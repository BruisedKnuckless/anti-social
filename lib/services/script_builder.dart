import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../blocking/block_level.dart';

/// Builds the user scripts injected at document start. The page assets
/// (blocker.js, blocker.css, skin.css, reels.js) are the same files as in
/// the iOS app.
class ScriptBuilder {
  ScriptBuilder._(this._css, this._js, this._reelsJs);

  static const groupName = 'anti_social';

  final String _css; // blocker.css + skin.css
  final String _js; // blocker.js
  final String _reelsJs; // reels.js: Save button, tap/double-tap

  static Future<ScriptBuilder> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    final css = '${await b.loadString('assets/inject/blocker.css')}\n'
        '${await b.loadString('assets/inject/skin.css')}';
    final js = await b.loadString('assets/inject/blocker.js');
    final reelsJs = await b.loadString('assets/inject/reels.js');
    return ScriptBuilder._(css, js, reelsJs);
  }

  /// The level's flags (see [BlockPolicy]) plus the platform, which picks
  /// the native look in skin.css.
  String configJson(BlockPolicy policy) => jsonEncode({
        ...policy.toJson(),
        'platform': defaultTargetPlatform == TargetPlatform.android ? 'android' : 'ios',
      });

  /// JS that pushes a new config into an already-loaded page.
  String liveUpdateSource(BlockPolicy policy) =>
      'window.__AS_CONFIG = ${configJson(policy)};'
      'window.__AS_UPDATE && window.__AS_UPDATE(${configJson(policy)});';

  /// Fallback for when document-start scripts did not run (e.g. an old
  /// WebView): runs the full engine once if it is missing.
  String fallbackSource(BlockPolicy policy) =>
      'if (!window.__AS_LOADED) { ${_bootSource(policy)}\n$_js }'
      ' else if (window.__AS_ENSURE) { window.__AS_ENSURE(); }'
      '\nif (!window.__AS_REELS_LOADED) { $_reelsJs }';

  /// Config + CSS. The <style> goes in right away, before Instagram paints
  /// anything (blocker.js re-adds it if React removes it).
  String _bootSource(BlockPolicy policy) => '''
window.__AS_CONFIG = ${configJson(policy)};
window.__AS_CSS = ${jsonEncode(_css)};
(function () {
  if (document.getElementById('as-style')) return;
  var s = document.createElement('style');
  s.id = 'as-style';
  s.textContent = window.__AS_CSS;
  (document.head || document.documentElement).appendChild(s);
})();
''';

  List<UserScript> userScripts(BlockPolicy policy) => [
        for (final source in [_bootSource(policy), _js, _reelsJs])
          UserScript(
            groupName: groupName,
            source: source,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: true,
          ),
      ];
}
