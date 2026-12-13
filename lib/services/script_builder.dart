import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../blocking/block_level.dart';

/// Builds the user scripts injected at document start. The same assets are
/// used on iOS and Android.
class ScriptBuilder {
  ScriptBuilder._(this._css, this._js, this._reelsJs, this._selectors);

  static const groupName = 'anti_social';

  final String _css;
  final String _js;
  final String _reelsJs; // reels.js: Save button, double-tap like
  final Map<String, dynamic> _selectors;

  static Future<ScriptBuilder> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    final css = await b.loadString('assets/inject/blocker.css');
    final js = await b.loadString('assets/inject/blocker.js');
    final reelsJs = await b.loadString('assets/inject/reels.js');
    final selectors = (jsonDecode(
            await b.loadString('assets/inject/selectors.json')) as Map)
        .cast<String, dynamic>();
    return ScriptBuilder._(css, js, reelsJs, selectors);
  }

  /// CSS for the nav links, generated from selectors.json so every selector
  /// lives in one file. These rules apply before any JS runs (no flicker).
  String get _navCss {
    final out = StringBuffer();
    void rule(String cls, Object? sels) {
      if (sels is! List || sels.isEmpty) return;
      out.writeln('html.$cls :is(${sels.join(', ')}) '
          '{ display: none !important; }');
    }

    rule('as-block-reels', _selectors['reelsNav']);
    // Explore's nav link is NOT hidden: it doubles as the Search tab, and
    // blocker.js sends it to the search-only page instead.
    return out.toString();
  }

  /// The level's flags for blocker.js (same names as [BlockPolicy]).
  String configJson(BlockPolicy policy) => jsonEncode(policy.toJson());

  /// JS that pushes a new config into an already-loaded page.
  String liveUpdateSource(BlockPolicy policy) =>
      'window.__AS_UPDATE && window.__AS_UPDATE(${configJson(policy)});';

  /// Fallback for when document-start scripts did not run (e.g. an old
  /// WebView): runs the full engine once if it is missing.
  String fallbackSource(BlockPolicy policy) =>
      'if (!window.__AS_LOADED) { ${_bootSource(policy)}\n$_js }'
      ' else if (window.__AS_ENSURE) { window.__AS_ENSURE(); }'
      '\nif (!window.__AS_REELS_LOADED) { $_reelsJs }';

  String _bootSource(BlockPolicy policy) => '''
window.__AS_CONFIG = ${configJson(policy)};
window.__AS_SELECTORS = ${jsonEncode(_selectors)};
window.__AS_CSS = ${jsonEncode('$_css\n$_navCss')};
''';

  List<UserScript> userScripts(BlockPolicy policy) => [
        UserScript(
          groupName: groupName,
          source: _bootSource(policy),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
        UserScript(
          groupName: groupName,
          source: _js,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
        UserScript(
          groupName: groupName,
          source: _reelsJs,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
      ];
}
