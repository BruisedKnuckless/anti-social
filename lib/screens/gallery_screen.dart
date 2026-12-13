import 'package:flutter/material.dart';

import '../ui/as_icons.dart';
import '../ui/theme/tokens.dart';
import '../ui/widgets/as_button.dart';
import '../ui/widgets/as_error_view.dart';
import '../ui/widgets/as_snackbar.dart';

/// Debug-only screen that shows every As* widget, for side-by-side
/// parity checks. Not reachable in release builds.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {

  @override
  Widget build(BuildContext context) {
    final c = AsColors.of(context);
    Widget section(String name) => Padding(
          padding: const EdgeInsets.fromLTRB(
              AsSpacing.lg, AsSpacing.xl, AsSpacing.lg, AsSpacing.sm),
          child: Text(name.toUpperCase(),
              style: AsTextStyles.caption.copyWith(color: c.textSecondary)),
        );

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                Padding(
                  padding: const EdgeInsets.all(AsSpacing.lg),
                  child: Text('Widget gallery',
                      style: AsTextStyles.title.copyWith(color: c.textPrimary)),
                ),
                section('Buttons'),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AsSpacing.lg),
                  child: Column(children: [
                    AsButton(label: 'Primary', onPressed: () {}),
                    const SizedBox(height: AsSpacing.sm),
                    AsButton(
                        label: 'Secondary',
                        variant: AsButtonVariant.secondary,
                        onPressed: () {}),
                    const SizedBox(height: AsSpacing.sm),
                    AsButton(
                        label: 'Danger',
                        variant: AsButtonVariant.danger,
                        onPressed: () {}),
                    const SizedBox(height: AsSpacing.sm),
                    const AsButton(label: 'Disabled', onPressed: null),
                  ]),
                ),
                section('Overlays'),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AsSpacing.lg),
                  child: Column(children: [
                    AsButton(
                      label: 'Show snackbar',
                      variant: AsButtonVariant.secondary,
                      onPressed: () => AsSnackbar.show(
                          context, 'Reels are blocked 🙂',
                          icon: AsIcons.blocked),
                    ),
                    const SizedBox(height: AsSpacing.sm),
                    AsButton(
                      label: 'Show error view',
                      variant: AsButtonVariant.secondary,
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (ctx) => Scaffold(
                            body: AsErrorView(
                                onRetry: () => Navigator.pop(ctx)),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
