import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadIconButton, ShadInput;
import 'package:vibration/vibration.dart';

/// Segment being edited: duration text + buzz/pause flag.
class _SegmentDraft {
  _SegmentDraft({required this.controller, required this.vibrate});

  final TextEditingController controller;
  bool vibrate;

  int get durationMs {
    final value = int.tryParse(controller.text.trim());
    return value == null || value <= 0 ? 0 : value;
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
  late final TextEditingController _nameController;
  late final List<_SegmentDraft> _segments;

  bool get _isEditing => widget.pattern != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.pattern?.name ?? '');
    _segments = [
      for (final segment in widget.pattern?.segments ?? const [])
        _SegmentDraft(
          controller: TextEditingController(text: '${segment.durationMs}'),
          vibrate: segment.vibrate,
        ),
    ];
    if (_segments.isEmpty) _segments.add(_SegmentDraft(controller: TextEditingController(text: '300'), vibrate: true));
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (final segment in _segments) {
      segment.dispose();
    }
    super.dispose();
  }

  VibrationPattern? _buildPattern() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return null;

    final segments = <VibrationSegment>[
      for (final draft in _segments)
        if (draft.durationMs > 0)
          VibrationSegment(
            durationMs: draft.durationMs,
            vibrate: draft.vibrate,
          ),
    ];
    if (segments.isEmpty || segments.every((s) => !s.vibrate)) return null;

    return VibrationPattern(
      id: widget.pattern?.id ??
          'custom_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      isCustom: true,
      segments: segments,
    );
  }

  void _test() {
    final pattern = _buildPattern();
    if (pattern == null) return;
    Vibration.vibrate(pattern: pattern.toVibrationPattern());
  }

  void _save() {
    final pattern = _buildPattern();
    if (pattern == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr.vibrationPatternNameRequired)),
      );
      return;
    }
    Navigator.of(context).pop(pattern);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? widget.pattern!.name : l10n.vibrationPatternNew,
        ),
      ),
      body: MaxWidth(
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
                    ShadInput(
                      controller: _nameController,
                      placeholder: Text(l10n.vibrationPatternNameHint),
                    ),
                    for (var i = 0; i < _segments.length; i++)
                      _SegmentTile(
                        draft: _segments[i],
                        onVibrateChanged: (vibrate) => setState(
                          () => _segments[i].vibrate = vibrate,
                        ),
                        onDelete: _segments.length > 1
                            ? () => setState(() {
                                _segments[i].dispose();
                                _segments.removeAt(i);
                              })
                            : null,
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(
                          () => _segments.add(
                            _SegmentDraft(
                              controller: TextEditingController(
                                text: '200',
                              ),
                              vibrate: false,
                            ),
                          ),
                        ),
                        icon: const Icon(LucideIcons.plus),
                        label: Text(l10n.vibrationPatternAddSegment),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: 12,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _test,
                          icon: const Icon(LucideIcons.vibrate),
                          label: Text(l10n.vibrationPatternTest),
                        ),
                        FilledButton(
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
    );
  }
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({
    required this.draft,
    required this.onVibrateChanged,
    this.onDelete,
  });

  final _SegmentDraft draft;
  final ValueChanged<bool> onVibrateChanged;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;

    return Row(
      spacing: 8,
      children: [
        SizedBox(
          width: 96,
          child: TextFormField(
              controller: draft.controller,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                isDense: true,
                suffixText: 'ms',
                border: const OutlineInputBorder(),
              ),
              validator: (value) {
                final ms = int.tryParse(value?.trim() ?? '');
                return ms == null || ms <= 0 ? ' ' : null;
              },
            ),
        ),
        Expanded(
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: true,
                icon: const Icon(LucideIcons.vibrate, size: 16),
                label: Text(l10n.vibrationSegmentBuzz),
              ),
              ButtonSegment(
                value: false,
                icon: const Icon(LucideIcons.pause, size: 16),
                label: Text(l10n.vibrationSegmentPause),
              ),
            ],
            selected: {draft.vibrate},
            onSelectionChanged: (selection) =>
                onVibrateChanged(selection.first),
          ),
        ),
        if (onDelete != null)
          ShadIconButton.destructive(
            icon: const Icon(LucideIcons.trash2, size: 18),
            onPressed: onDelete,
          ),
      ],
    );
  }
}
