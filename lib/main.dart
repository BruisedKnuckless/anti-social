import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'blocking/blocking_settings.dart';
import 'blocking/reel_timer.dart';
import 'platform/system_ui.dart';
import 'screens/gallery_screen.dart';
import 'screens/web_screen.dart';
import 'services/script_builder.dart';

/// Debug-only widget gallery: `flutter run --dart-define=GALLERY=true`.
const bool _showGallery = bool.fromEnvironment('GALLERY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureSystemUi();
  final settings = await BlockingSettings.load();
  final reelTimer = await ReelTimer.load(settings);
  final scripts = await ScriptBuilder.load();

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider<BlockingSettings>.value(value: settings),
      ChangeNotifierProvider<ReelTimer>.value(value: reelTimer),
      Provider<ScriptBuilder>.value(value: scripts),
    ],
    child: AsApp(
      home: _showGallery ? const GalleryScreen() : const WebScreen(),
    ),
  ));
}
