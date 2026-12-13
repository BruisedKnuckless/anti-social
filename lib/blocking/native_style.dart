// Shared by the iOS and Android apps. Keep the two copies of lib/blocking/
// identical.
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The blocking screens look like a system feature of the phone they run on:
/// iOS controls (Cupertino) on iPhone, Material 3 on Android. Decided from
/// the real OS, because the app theme pins `platform` to iOS everywhere.
bool get useCupertino =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// Plain Material 3 for the current brightness (system font, ripples),
/// independent of the app's custom theme.
ThemeData nativeMaterialTheme(BuildContext context) {
  final base = Theme.of(context);
  return ThemeData(
    useMaterial3: true,
    brightness: base.brightness,
    colorSchemeSeed: base.colorScheme.primary,
    platform: TargetPlatform.android,
  );
}

/// iOS system colours and SF text for the current brightness.
CupertinoThemeData nativeCupertinoTheme(BuildContext context) =>
    CupertinoThemeData(brightness: Theme.of(context).brightness);

/// `m:ss`, e.g. 4:05.
String formatClock(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
