// Shared by the iOS and Android apps. Keep the two copies of lib/blocking/
// identical.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'block_level.dart';
import 'blocking_settings.dart';
import 'native_style.dart';
import 'reel_timer.dart';

/// Opens the blocking settings: an iOS sheet on iPhone, a Material bottom
/// sheet on Android. Same content and wording on both.
Future<void> showBlockingSheet(BuildContext context) {
  if (useCupertino) {
    return showCupertinoSheet<void>(
      context: context,
      showDragHandle: true,
      scrollableBuilder: (_, controller) =>
          BlockingSheet(scrollController: controller),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    // Same colour as the sheet body, so the drag handle strip blends in.
    backgroundColor: nativeMaterialTheme(context).colorScheme.surfaceContainerLow,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, controller) => BlockingSheet(scrollController: controller),
    ),
  );
}

/// One slider with five levels, the reel time slider at level 2, and what
/// the chosen level blocks. Changes save and apply right away.
class BlockingSheet extends StatefulWidget {
  const BlockingSheet({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  State<BlockingSheet> createState() => _BlockingSheetState();
}

class _BlockingSheetState extends State<BlockingSheet> {
  /// While a slider is dragged: the value under the thumb (not saved yet).
  double? _dragLevel;
  double? _dragMinutes;

  BlockLevel _shown(BlockingSettings s) =>
      _dragLevel == null ? s.level : BlockLevel.fromValue(_dragLevel!.round());

  void _onLevelDrag(double v) {
    final before = _dragLevel?.round();
    setState(() => _dragLevel = v);
    if (before != null && before != v.round()) HapticFeedback.selectionClick();
  }

  Future<void> _onLevelDragEnd(BlockingSettings s, double v) async {
    await s.setLevel(BlockLevel.fromValue(v.round()));
    if (mounted) setState(() => _dragLevel = null);
  }

  void _onMinutesDrag(double v) {
    final before = _dragMinutes?.round();
    setState(() => _dragMinutes = v);
    if (before != null && before != v.round()) HapticFeedback.selectionClick();
  }

  Future<void> _onMinutesDragEnd(BlockingSettings s, double v) async {
    await s.setReelMinutes(v.round());
    if (mounted) setState(() => _dragMinutes = null);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<BlockingSettings>();
    final timer = context.watch<ReelTimer>();
    final level = _shown(settings);
    final minutes = (_dragMinutes ?? settings.reelMinutes.toDouble()).round();
    final data = _SheetData(
      level: level,
      levelValue: _dragLevel ?? settings.level.value.toDouble(),
      minutes: minutes,
      timeStatus: _timeStatus(timer, minutes),
      onLevel: _onLevelDrag,
      onLevelEnd: (v) => _onLevelDragEnd(settings, v),
      onMinutes: _onMinutesDrag,
      onMinutesEnd: (v) => _onMinutesDragEnd(settings, v),
    );
    return useCupertino
        ? _CupertinoSheet(data: data, controller: widget.scrollController)
        : _MaterialSheet(data: data, controller: widget.scrollController);
  }

  String _timeStatus(ReelTimer t, int minutes) {
    final used = t.usedSeconds;
    final left = minutes * 60 - used;
    if (left <= 0) return "Today's reel time is used up. Reels open again tomorrow.";
    if (used == 0) return 'Counts only while you watch reels. Resets every night.';
    return 'Used today ${formatClock(used)} · ${formatClock(left)} left. Resets every night.';
  }
}

/// Everything both layouts show, already worked out.
class _SheetData {
  const _SheetData({
    required this.level,
    required this.levelValue,
    required this.minutes,
    required this.timeStatus,
    required this.onLevel,
    required this.onLevelEnd,
    required this.onMinutes,
    required this.onMinutesEnd,
  });

  final BlockLevel level;
  final double levelValue;
  final int minutes;
  final String timeStatus;
  final ValueChanged<double> onLevel;
  final ValueChanged<double> onLevelEnd;
  final ValueChanged<double> onMinutes;
  final ValueChanged<double> onMinutesEnd;

  bool get showTimer => level == BlockLevel.reelTimer;
  String get levelLabel => 'Level ${level.value}';
  static const title = 'Blocking';
  static const footer = 'Changes apply right away.';
  static const blockedHeader = 'Blocked at this level';
  static const timerHeader = 'Daily reel time';
}

/// 0 1 2 3 4 under the level slider, lined up with its stops.
class _TickLabels extends StatelessWidget {
  const _TickLabels({required this.selected, required this.style, required this.selectedStyle, required this.inset});

  final int selected;
  final TextStyle style;
  final TextStyle selectedStyle;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final l in BlockLevel.values)
            SizedBox(
              width: 24,
              child: Text('${l.value}',
                  textAlign: TextAlign.center,
                  style: l.value == selected ? selectedStyle : style),
            ),
        ],
      ),
    );
  }
}

// ---- iOS ----------------------------------------------------------------------

class _CupertinoSheet extends StatelessWidget {
  const _CupertinoSheet({required this.data, this.controller});

  final _SheetData data;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return CupertinoTheme(
      data: nativeCupertinoTheme(context),
      child: Builder(builder: (context) {
        final text = CupertinoTheme.of(context).textTheme;
        final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
        final label = CupertinoColors.label.resolveFrom(context);
        final small = text.textStyle.copyWith(fontSize: 13, color: secondary);
        return ColoredBox(
          color: CupertinoColors.systemGroupedBackground.resolveFrom(context),
          child: ListView(
            controller: controller,
            padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 24),
            children: [
              SizedBox(
                height: 52,
                child: Stack(alignment: Alignment.center, children: [
                  Text(_SheetData.title, style: text.navTitleTextStyle),
                  Positioned(
                    right: 8,
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Done',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(data.levelLabel.toUpperCase(),
                        style: small.copyWith(letterSpacing: 0.4)),
                    const SizedBox(height: 2),
                    Text(data.level.title,
                        style: text.navLargeTitleTextStyle.copyWith(color: label)),
                    const SizedBox(height: 6),
                    Text(data.level.description,
                        style: text.textStyle.copyWith(fontSize: 15, color: secondary)),
                  ],
                ),
              ),
              CupertinoListSection.insetGrouped(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                    child: Column(children: [
                      SizedBox(
                        width: double.infinity,
                        child: CupertinoSlider(
                          value: data.levelValue,
                          max: 4,
                          divisions: 4,
                          onChanged: data.onLevel,
                          onChangeEnd: data.onLevelEnd,
                        ),
                      ),
                      _TickLabels(
                        selected: data.level.value,
                        inset: 4,
                        style: small,
                        selectedStyle: small.copyWith(
                            color: CupertinoTheme.of(context).primaryColor,
                            fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                ],
              ),
              if (data.showTimer)
                CupertinoListSection.insetGrouped(
                  header: Text(_SheetData.timerHeader.toUpperCase()),
                  footer: Text(data.timeStatus),
                  children: [
                    CupertinoListTile(
                      leading: const Icon(CupertinoIcons.timer),
                      title: const Text('Time limit'),
                      additionalInfo: Text('${data.minutes} min'),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                      child: Row(children: [
                        Text('${ReelLimit.min}', style: small),
                        Expanded(
                          child: CupertinoSlider(
                            value: data.minutes.toDouble(),
                            min: ReelLimit.min.toDouble(),
                            max: ReelLimit.max.toDouble(),
                            divisions: (ReelLimit.max - ReelLimit.min) ~/ ReelLimit.step,
                            onChanged: data.onMinutes,
                            onChangeEnd: data.onMinutesEnd,
                          ),
                        ),
                        Text('${ReelLimit.max}', style: small),
                      ]),
                    ),
                  ],
                ),
              CupertinoListSection.insetGrouped(
                header: Text(_SheetData.blockedHeader.toUpperCase()),
                footer: const Text(_SheetData.footer),
                children: [
                  for (final item in data.level.blocked)
                    CupertinoListTile(
                      leading: Icon(
                        data.level == BlockLevel.off
                            ? CupertinoIcons.check_mark_circled
                            : CupertinoIcons.nosign,
                        color: data.level == BlockLevel.off
                            ? CupertinoColors.systemGreen.resolveFrom(context)
                            : CupertinoColors.systemRed.resolveFrom(context),
                      ),
                      title: Text(item, maxLines: 2),
                    ),
                ],
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ---- Android --------------------------------------------------------------------

class _MaterialSheet extends StatelessWidget {
  const _MaterialSheet({required this.data, this.controller});

  final _SheetData data;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: nativeMaterialTheme(context),
      child: Builder(builder: (context) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final text = theme.textTheme;
        final small = text.labelMedium!.copyWith(color: scheme.onSurfaceVariant);
        return Material(
          color: scheme.surfaceContainerLow,
          child: ListView(
            controller: controller,
            padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(_SheetData.title, style: text.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(data.levelLabel,
                        style: text.labelLarge!.copyWith(color: scheme.primary)),
                    const SizedBox(height: 4),
                    Text(data.level.title, style: text.headlineSmall),
                    const SizedBox(height: 6),
                    Text(data.level.description,
                        style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
                child: Slider(
                  value: data.levelValue,
                  max: 4,
                  divisions: 4,
                  label: data.level.title,
                  onChanged: data.onLevel,
                  onChangeEnd: data.onLevelEnd,
                ),
              ),
              _TickLabels(
                selected: data.level.value,
                inset: 20,
                style: small,
                selectedStyle: small.copyWith(
                    color: scheme.primary, fontWeight: FontWeight.w700),
              ),
              if (data.showTimer) ...[
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Card.filled(
                    color: scheme.surfaceContainerHighest,
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.timer_outlined),
                            title: const Text(_SheetData.timerHeader),
                            trailing: Text('${data.minutes} min',
                                style: text.titleMedium!.copyWith(color: scheme.primary)),
                          ),
                          Slider(
                            value: data.minutes.toDouble(),
                            min: ReelLimit.min.toDouble(),
                            max: ReelLimit.max.toDouble(),
                            divisions: (ReelLimit.max - ReelLimit.min) ~/ ReelLimit.step,
                            label: '${data.minutes} min',
                            onChanged: data.onMinutes,
                            onChangeEnd: data.onMinutesEnd,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Text(data.timeStatus,
                                style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 4),
                child: Text(_SheetData.blockedHeader,
                    style: text.titleSmall!.copyWith(color: scheme.primary)),
              ),
              for (final item in data.level.blocked)
                ListTile(
                  leading: Icon(
                    data.level == BlockLevel.off
                        ? Icons.check_circle_outline
                        : Icons.block,
                    color: data.level == BlockLevel.off ? scheme.primary : scheme.error,
                  ),
                  title: Text(item),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: Text(_SheetData.footer,
                    style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant)),
              ),
            ],
          ),
        );
      }),
    );
  }
}
