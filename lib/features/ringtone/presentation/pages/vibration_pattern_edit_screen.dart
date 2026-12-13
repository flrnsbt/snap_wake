import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/vibration_timeline.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadAlert,
        ShadBadge,
        ShadButton,
        ShadButtonSize,
        ShadCard,
        ShadIconButton,
        ShadInput,
        ShadTheme,
        ShadToggleGroup,
        ShadToggleGroupItem,
        ShadToggleVariant;
import 'package:vibration/vibration.dart';

/// Segment being edited: unique draft ID, duration controller, and buzz/pause flag.
class _SegmentDraft {
  _SegmentDraft({
    required this.id,
    required this.controller,
    required this.vibrate,
  });

  final int id;
  final TextEditingController controller;
  bool vibrate;

  int get durationMs {
    final value = int.tryParse(controller.text.trim());
    return value == null || value <= 0 ? 0 : value;
  }

  void setDuration(int ms) {
    final clamped = ms.clamp(50, 10000);
    controller.text = '$clamped';
  }

  void dispose() => controller.dispose();
}

/// Creates or edits a [VibrationPattern]. Pops with the pattern on save.
class VibrationPatternEditScreen extends StatefulWidget {
  const VibrationPatternEditScreen({super.key, this.pattern});

  final VibrationPattern? pattern;

  @override
  State<VibrationPatternEditScreen> createState() =>
      _VibrationPatternEditScreenState();
}

class _VibrationPatternEditScreenState
    extends State<VibrationPatternEditScreen> {
  static const _durationPresets = [150, 300, 600, 1000];

  late final TextEditingController _nameController;
  late final List<_SegmentDraft> _segments;
  int _nextDraftId = 0;
  String? _validationError;

  bool get _isEditing => widget.pattern != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.pattern?.name ?? '');
    _segments = [
      for (final segment in widget.pattern?.segments ?? const [])
        _createDraft(durationMs: segment.durationMs, vibrate: segment.vibrate),
    ];
    if (_segments.isEmpty) {
      _segments.add(_createDraft(durationMs: 300, vibrate: true));
    }
  }

  _SegmentDraft _createDraft({required int durationMs, required bool vibrate}) {
    final controller = TextEditingController(text: '$durationMs')
      ..addListener(_onDraftChanged);
    return _SegmentDraft(
      id: _nextDraftId++,
      controller: controller,
      vibrate: vibrate,
    );
  }

  void _onDraftChanged() {
    if (!mounted) return;
    setState(() {
      _validationError = null;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (final segment in _segments) {
      segment.controller.removeListener(_onDraftChanged);
      segment.dispose();
    }
    super.dispose();
  }

  List<VibrationSegment> get _validSegments => [
    for (final draft in _segments)
      if (draft.durationMs > 0)
        VibrationSegment(durationMs: draft.durationMs, vibrate: draft.vibrate),
  ];

  bool get _hasValidBuzz => _validSegments.any((s) => s.vibrate);

  VibrationPattern? _buildPattern() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return null;

    final segments = _validSegments;
    if (segments.isEmpty || segments.every((s) => !s.vibrate)) return null;

    return VibrationPattern(
      id:
          widget.pattern?.id ??
          'custom_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      isCustom: true,
      segments: segments,
    );
  }

  void _test() {
    final segments = _validSegments;
    if (segments.isEmpty || segments.every((s) => !s.vibrate)) return;
    final temp = VibrationPattern(
      id: 'preview',
      name: 'preview',
      segments: segments,
    );
    Vibration.vibrate(pattern: temp.toVibrationPattern());
  }

  void _save() {
    final l10n = context.tr;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _validationError = l10n.vibrationPatternNameRequired);
      return;
    }
    final pattern = _buildPattern();
    if (pattern == null) {
      setState(() => _validationError = l10n.vibrationPatternNeedBuzz);
      return;
    }
    Navigator.of(context).pop(pattern);
  }

  void _addSegment({required bool vibrate}) {
    setState(() {
      _validationError = null;
      _segments.add(
        _createDraft(durationMs: vibrate ? 300 : 200, vibrate: vibrate),
      );
    });
  }

  void _moveSegment(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _segments.length) return;
    setState(() {
      final item = _segments.removeAt(index);
      _segments.insert(target, item);
    });
  }

  void _deleteSegment(int index) {
    if (_segments.length <= 1) return;
    setState(() {
      final removed = _segments.removeAt(index);
      removed.controller.removeListener(_onDraftChanged);
      removed.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);
    final validSegments = _validSegments;
    final totalDurationMs = validSegments.fold<int>(
      0,
      (sum, segment) => sum + segment.durationMs,
    );

    return MaxWidth(
      child: ShadScaffold(
        appBar: ShadAppBar(
          title: _isEditing ? widget.pattern!.name : l10n.vibrationPatternNew,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      if (_validationError != null)
                        ShadAlert.destructive(
                          icon: const Icon(LucideIcons.circleAlert),
                          title: Text(_validationError!),
                        ),
                      ShadCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 8,
                          children: [
                            Text(
                              l10n.vibrationPatternNameLabel,
                              style: theme.textTheme.small,
                            ),
                            ShadInput(
                              controller: _nameController,
                              placeholder: Text(l10n.vibrationPatternNameHint),
                              onChanged: (_) {
                                if (_validationError != null) {
                                  setState(() => _validationError = null);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      ShadCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            Row(
                              spacing: 8,
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.vibrationPatternPreviewLabel,
                                    style: theme.textTheme.small,
                                  ),
                                ),
                                ShadBadge.secondary(
                                  child: Text(
                                    l10n.vibrationPatternTotalDuration(
                                      totalDurationMs,
                                    ),
                                  ),
                                ),
                                ShadBadge.outline(
                                  child: Text(
                                    l10n.vibrationPatternStepCount(
                                      validSegments.length,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            VibrationTimeline(
                              segments: validSegments,
                              height: 14,
                            ),
                            if (validSegments.isNotEmpty)
                              Text(
                                formatVibrationSegmentsSummary(
                                  context,
                                  validSegments,
                                ),
                                style: theme.textTheme.muted,
                              ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: ShadButton.outline(
                                size: ShadButtonSize.sm,
                                enabled: _hasValidBuzz,
                                onPressed: _test,
                                leading: const Icon(
                                  LucideIcons.vibrate,
                                  size: 15,
                                ),
                                child: Text(l10n.vibrationPatternTest),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.vibrationPatternSegmentsLabel,
                              style: theme.textTheme.large,
                            ),
                          ),
                          ShadButton.outline(
                            size: ShadButtonSize.sm,
                            onPressed: () => _addSegment(vibrate: true),
                            leading: const Icon(LucideIcons.plus, size: 14),
                            child: Text(l10n.vibrationPatternAddBuzz),
                          ),
                          const SizedBox(width: 8),
                          ShadButton.outline(
                            size: ShadButtonSize.sm,
                            onPressed: () => _addSegment(vibrate: false),
                            leading: const Icon(LucideIcons.plus, size: 14),
                            child: Text(l10n.vibrationPatternAddPause),
                          ),
                        ],
                      ),
                      for (var i = 0; i < _segments.length; i++)
                        _SegmentCard(
                          key: ValueKey('segment-${_segments[i].id}'),
                          index: i,
                          totalCount: _segments.length,
                          draft: _segments[i],
                          presets: _durationPresets,
                          onVibrateChanged: (vibrate) => setState(() {
                            _validationError = null;
                            _segments[i].vibrate = vibrate;
                          }),
                          onDurationChanged: (ms) => setState(() {
                            _validationError = null;
                            _segments[i].setDuration(ms);
                          }),
                          onMoveUp: i > 0 ? () => _moveSegment(i, -1) : null,
                          onMoveDown: i < _segments.length - 1
                              ? () => _moveSegment(i, 1)
                              : null,
                          onDelete: _segments.length > 1
                              ? () => _deleteSegment(i)
                              : null,
                        ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        spacing: 12,
                        children: [
                          ShadButton.outline(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(l10n.cancel),
                          ),
                          ShadButton(
                            onPressed: _save,
                            child: Text(l10n.saveAlarm),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentCard extends StatelessWidget {
  const _SegmentCard({
    super.key,
    required this.index,
    required this.totalCount,
    required this.draft,
    required this.presets,
    required this.onVibrateChanged,
    required this.onDurationChanged,
    this.onMoveUp,
    this.onMoveDown,
    this.onDelete,
  });

  final int index;
  final int totalCount;
  final _SegmentDraft draft;
  final List<int> presets;
  final ValueChanged<bool> onVibrateChanged;
  final ValueChanged<int> onDurationChanged;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);
    final currentMs = draft.durationMs;

    return ShadCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: draft.vibrate
                      ? theme.colorScheme.primary.withValues(alpha: 0.14)
                      : theme.colorScheme.muted,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${index + 1}',
                  style: theme.textTheme.small.copyWith(
                    fontWeight: FontWeight.w600,
                    color: draft.vibrate
                        ? theme.colorScheme.primary
                        : theme.colorScheme.mutedForeground,
                  ),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ShadToggleGroup<bool>(
                    key: ValueKey('toggle-${draft.id}-${draft.vibrate}'),
                    variant: ShadToggleVariant.outline,
                    size: ShadButtonSize.sm,
                    initialValue: draft.vibrate,
                    allowDeselection: false,
                    onChanged: (value) {
                      if (value != null) onVibrateChanged(value);
                    },
                    items: [
                      ShadToggleGroupItem(
                        value: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            const Icon(LucideIcons.vibrate, size: 14),
                            Text(l10n.vibrationSegmentBuzz),
                          ],
                        ),
                      ),
                      ShadToggleGroupItem(
                        value: false,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            const Icon(LucideIcons.pause, size: 14),
                            Text(l10n.vibrationSegmentPause),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (totalCount > 1) ...[
                ShadIconButton.ghost(
                  width: 30,
                  height: 30,
                  iconSize: 15,
                  enabled: onMoveUp != null,
                  icon: const Icon(LucideIcons.arrowUp),
                  onPressed: onMoveUp,
                ),
                ShadIconButton.ghost(
                  width: 30,
                  height: 30,
                  iconSize: 15,
                  enabled: onMoveDown != null,
                  icon: const Icon(LucideIcons.arrowDown),
                  onPressed: onMoveDown,
                ),
              ],
              if (onDelete != null)
                ShadIconButton.ghost(
                  width: 30,
                  height: 30,
                  iconSize: 15,
                  foregroundColor: theme.colorScheme.destructive,
                  icon: const Icon(LucideIcons.trash2),
                  onPressed: onDelete,
                ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              ShadIconButton.outline(
                width: 36,
                height: 36,
                iconSize: 15,
                icon: const Icon(LucideIcons.minus),
                onPressed: () =>
                    onDurationChanged((currentMs > 0 ? currentMs : 100) - 50),
              ),
              Expanded(
                child: ShadInput(
                  controller: draft.controller,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textAlign: TextAlign.center,
                  trailing: Text('ms', style: theme.textTheme.muted),
                ),
              ),
              ShadIconButton.outline(
                width: 36,
                height: 36,
                iconSize: 15,
                icon: const Icon(LucideIcons.plus),
                onPressed: () =>
                    onDurationChanged((currentMs > 0 ? currentMs : 50) + 50),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in presets)
                currentMs == preset
                    ? ShadButton.secondary(
                        size: ShadButtonSize.sm,
                        onPressed: () => onDurationChanged(preset),
                        child: Text(l10n.vibrationDurationMs(preset)),
                      )
                    : ShadButton.outline(
                        size: ShadButtonSize.sm,
                        onPressed: () => onDurationChanged(preset),
                        child: Text(l10n.vibrationDurationMs(preset)),
                      ),
            ],
          ),
        ],
      ),
    );
  }
}
