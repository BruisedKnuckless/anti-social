import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../blocking/block_level.dart';
import '../blocking/blocking_settings.dart';
import '../blocking/blocking_sheet.dart';
import '../blocking/reel_countdown.dart';
import '../blocking/reel_timer.dart';
import '../blocking/reels_expired_alert.dart';
import '../core/constants.dart';
import '../platform/webview_settings.dart';
import '../services/script_builder.dart';
import '../ui/as_icons.dart';
import '../ui/theme/tokens.dart';
import '../ui/widgets/as_error_view.dart';
import '../ui/widgets/as_snackbar.dart';
import '../utils/url_rules.dart';

/// Instagram Web in a full-screen WebView, with the blocker injected and the
/// URL guard on every navigation.
class WebScreen extends StatefulWidget {
  const WebScreen({super.key});

  @override
  State<WebScreen> createState() => _WebScreenState();
}

class _WebScreenState extends State<WebScreen> {
  InAppWebViewController? _controller;
  final _settings = buildWebViewSettings();
  late final BlockingSettings _blocking;
  late final ReelTimer _timer;
  late final ScriptBuilder _scripts;

  /// What is blocked right now (level + today's reel timer).
  late BlockPolicy _policy;

  bool _hasError = false;

  /// Native pull-to-refresh (SwipeRefreshLayout on Android).
  late final PullToRefreshController _pullToRefresh;
  DateTime _lastToast = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _blocking = context.read<BlockingSettings>();
    _timer = context.read<ReelTimer>();
    _scripts = context.read<ScriptBuilder>();
    _policy = _timer.policy;
    // The timer also re-notifies on every settings change.
    _timer.addListener(_onPolicyMaybeChanged);
    _pullToRefresh = PullToRefreshController(
      settings: PullToRefreshSettings(),
      onRefresh: () {
        HapticFeedback.mediumImpact();
        _controller?.reload();
      },
    );
  }

  @override
  void dispose() {
    _timer.removeListener(_onPolicyMaybeChanged);
    _pullToRefresh.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- policy

  /// Runs on every timer tick and settings change; acts only when the
  /// policy actually changed (new level, reel time ran out, midnight).
  Future<void> _onPolicyMaybeChanged() async {
    final next = _timer.policy;
    if (next == _policy) return;
    _policy = next;
    final c = _controller;
    if (c == null) return;
    // Live: flip classes in the current page. Next load: new user scripts.
    await c.evaluateJavascript(source: _scripts.liveUpdateSource(next));
    await c.removeUserScriptsByGroupName(groupName: ScriptBuilder.groupName);
    await c.addUserScripts(userScripts: _scripts.userScripts(next));
    // Messages Only: leave the feed for the inbox.
    final url = await c.getUrl();
    if (url != null) await _act(decideNavigation(url, next));
  }

  // ----------------------------------------------------------- navigation

  /// Shared back handler. Android's system back calls it through PopScope;
  /// iOS uses the WebView's own swipe-back gesture with the same result.
  Future<void> _handleBack() async {
    final c = _controller;
    if (c != null && await c.canGoBack()) {
      await c.goBack();
    } else {
      await SystemNavigator.pop();
    }
  }

  Future<void> _load(Uri uri) async {
    await _controller?.loadUrl(urlRequest: URLRequest(url: WebUri.uri(uri)));
  }

  Future<void> _retry() async {
    setState(() => _hasError = false);
    final current = await _controller?.getUrl();
    final url = (current == null || !isInstagramHost(current.host))
        ? WebUri(kHomeUrl)
        : current;
    await _controller?.loadUrl(urlRequest: URLRequest(url: url));
  }

  void _showBlocked(String reason) {
    if (reason.isEmpty) return; // quiet redirect (e.g. Messages Only home)
    if (reason == kReelsExpiredTitle) {
      HapticFeedback.mediumImpact();
      if (mounted) showReelsExpiredAlert(context, minutes: _blocking.reelMinutes);
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastToast) < const Duration(seconds: 2)) return;
    _lastToast = now;
    if (mounted) AsSnackbar.show(context, reason, icon: AsIcons.blocked);
  }

  Future<void> _openExternal(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No app can open it; nothing else to do.
    }
  }

  /// Applies a decision for a navigation that was stopped or already
  /// happened (SPA). Returns true if it acted.
  Future<bool> _act(NavDecision d) async {
    switch (d) {
      case NavAllow():
        return false;
      case NavCancel():
        return true;
      case NavExternal(:final uri):
        await _openExternal(uri);
        return true;
      case NavRedirect(:final target, :final reason):
        _showBlocked(reason);
        await _load(target);
        return true;
      case NavBlock(:final reason):
        _showBlocked(reason);
        return true;
    }
  }

  /// Backup guard for page loads that blocker.js didn't stop (typed URLs,
  /// redirects, links opened by scripts).
  Future<void> _guardLoadStart(InAppWebViewController c, WebUri? url) async {
    if (url == null) return;
    final d = decideNavigation(url, _policy);
    if (d is NavAllow) return;
    await c.stopLoading();
    await _act(d);
  }

  /// SPA route changes (history.pushState) don't trigger a page load.
  /// blocker.js redirects these itself; this is the safety net.
  void _guardHistory(InAppWebViewController c, WebUri? url) {
    if (url == null) return;
    _timer.setPath(url.path);
    // Pulling down inside a chat loads older messages, not a refresh.
    _pullToRefresh.setEnabled(!url.path.startsWith('/direct/t/'));
    if (decideNavigation(url, _policy) is NavAllow) return;
    Future.delayed(const Duration(milliseconds: 400), () async {
      final now = await c.getUrl();
      if (now == null) return;
      final d = decideNavigation(now, _policy);
      if (d is NavAllow) return;
      if (d is NavBlock) {
        _showBlocked(d.reason);
        if (await c.canGoBack()) {
          await c.goBack();
        } else {
          await _load(Uri.parse(_policy.blockFeed ? kInboxUrl : kHomeUrl));
        }
        return;
      }
      await _act(d);
    });
  }

  // --------------------------------------------------------------- bridge

  void _onJsEvent(List<dynamic> args) {
    if (args.isEmpty || args.first is! Map) return;
    final msg = (args.first as Map).cast<String, dynamic>();
    final data = msg['data'];
    switch (msg['type']) {
      case 'blocked':
        _showBlocked((data is Map ? data['reason'] as String? : null) ?? 'Blocked');
      case 'open_external':
        final uri = data is String ? Uri.tryParse(data) : null;
        if (uri == null) return;
        final d = decideNavigation(uri, _policy);
        d is NavAllow ? _load(uri) : _act(d);
      case 'selector_missing':
        debugPrint('[AntiSocial] selector missing: $data');
      case 'haptic':
        HapticFeedback.selectionClick();
      case 'open_settings':
        HapticFeedback.lightImpact();
        showBlockingSheet(context);
      case 'shell_ready':
      case 'loaded':
        break;
      default:
        if (kDebugMode) debugPrint('[AntiSocial] event: $msg');
    }
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final c = AsColors.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: c.webBackground,
        body: SafeArea(
          child: Stack(
            children: [
              InAppWebView(
                initialUrlRequest: URLRequest(
                    url: WebUri(_policy.blockFeed ? kInboxUrl : kHomeUrl)),
                initialSettings: _settings,
                initialUserScripts:
                    UnmodifiableListView(_scripts.userScripts(_policy)),
                pullToRefreshController: _pullToRefresh,
                onWebViewCreated: (controller) {
                  _controller = controller;
                  controller.addJavaScriptHandler(
                    handlerName: 'asEvent',
                    callback: (args) {
                      _onJsEvent(args);
                      return null;
                    },
                  );
                },
                onLoadStart: _guardLoadStart,
                onUpdateVisitedHistory: (controller, url, _) =>
                    _guardHistory(controller, url),
                onLoadStop: (controller, url) async {
                  _pullToRefresh.endRefreshing();
                  if (url != null) _timer.setPath(url.path);
                  // Fallback if document-start scripts didn't run.
                  await controller.evaluateJavascript(
                      source: _scripts.fallbackSource(_policy));
                },
                onReceivedError: (_, request, error) {
                  if (request.isForMainFrame != true) return;
                  _pullToRefresh.endRefreshing();
                  if (error.type == WebResourceErrorType.CANCELLED) return;
                  // Errors for URLs we redirected or opened elsewhere.
                  if (decideNavigation(request.url, _policy) is! NavAllow) {
                    return;
                  }
                  setState(() => _hasError = true);
                },
              ),
              // Reel time left, over the reels page (level 2).
              const Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Center(child: ReelCountdown()),
              ),
              if (_hasError)
                Positioned.fill(child: AsErrorView(onRetry: _retry)),
            ],
          ),
        ),
      ),
    );
  }
}
