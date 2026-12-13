// Shared by the iOS and Android apps. Keep the two copies of lib/blocking/
// identical.
import 'dart:ui' show ImageFilter, FontFeature;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'native_style.dart';
import 'reel_timer.dart';

/// Small time-left pill at the top of reels pages (level 2 only). Turns red
/// in the last minute. Put it in a Stack over the web view.
class ReelCountdown extends StatelessWidget {
  const ReelCountdown({super.key});

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<ReelTimer>();
    final show = timer.showCountdown;
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(a), child: child),
        ),
        child: show
            ? _Pill(key: const ValueKey('pill'), seconds: timer.remainingSeconds)
            : const SizedBox.shrink(key: ValueKey('none')),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final urgent = seconds <= 60;
    final bg = urgent ? const Color(0xE6FF3B30) : const Color(0x8C000000);
    final label = Text(
      formatClock(seconds),
      style: TextStyle(
        color: CupertinoColors.white,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        fontFamily: useCupertino ? null : 'Roboto',
        fontFeatures: const [FontFeature.tabularFigures()],
        decoration: TextDecoration.none,
      ),
    );
    final icon = Icon(
      useCupertino ? CupertinoIcons.timer : Icons.timer_outlined,
      size: 16,
      color: CupertinoColors.white,
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(width: 6), label]),
    );
    final semantics = Semantics(
      label: 'Reel time left ${formatClock(seconds)}',
      liveRegion: urgent,
      child: const SizedBox.shrink(),
    );

    if (useCupertino) {
      // iOS: frosted capsule like system overlays.
      return Stack(children: [
        semantics,
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: DecoratedBox(
              decoration: BoxDecoration(color: bg),
              child: content,
            ),
          ),
        ),
      ]);
    }
    // Android: solid Material chip with elevation.
    return Stack(children: [
      semantics,
      Material(
        color: urgent ? const Color(0xFFB3261E) : const Color(0xE61D1B20),
        shape: const StadiumBorder(),
        elevation: 3,
        child: content,
      ),
    ]);
  }
}
