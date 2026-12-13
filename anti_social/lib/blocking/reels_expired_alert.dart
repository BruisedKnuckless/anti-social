// Shared by the iOS and Android apps. Keep the two copies of lib/blocking/
// identical.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'block_level.dart';
import 'native_style.dart';

bool _showing = false;

/// "Your reel time has expired": an iOS alert on iPhone, a Material dialog on
/// Android. Shown whenever a reel is opened after today's time ran out.
Future<void> showReelsExpiredAlert(BuildContext context, {required int minutes}) async {
  if (_showing) return;
  _showing = true;
  final message =
      "You've used today's $minutes minutes of reels. Reels, including ones sent to you in messages, open again tomorrow.";
  try {
    if (useCupertino) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoTheme(
          data: nativeCupertinoTheme(context),
          child: CupertinoAlertDialog(
            title: const Text(kReelsExpiredTitle),
            content: Text(message),
            actions: [
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        ),
      );
    } else {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Theme(
          data: nativeMaterialTheme(context),
          child: AlertDialog(
            icon: const Icon(Icons.timer_off_outlined),
            title: const Text(kReelsExpiredTitle),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        ),
      );
    }
  } finally {
    _showing = false;
  }
}
