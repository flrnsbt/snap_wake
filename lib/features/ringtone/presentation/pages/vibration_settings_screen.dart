import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/vibration_pattern_edit_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons, ShadIconButton, ShadTheme;
import 'package:vibration/vibration.dart';

/// Manages vibration patterns: built-ins plus user-created ones.
class VibrationSettingsScreen extends StatefulWidget {
  const VibrationSettingsScreen({super.key});

  @override
  State<VibrationSettingsScreen> createState() =>
      _VibrationSettingsScreenState();
}

class _VibrationSettingsScreenState extends State<VibrationSettingsScreen> {
  List<VibrationPattern> _patterns = const [];

  VibrationRepository get _repository => context.read<VibrationRepository>();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() => _patterns = _repository.getPatterns());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final builtIn = _patterns.where((p) => !p.isCustom).toList();
    final custom = _patterns.where((p) => p.isCustom).toList();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.vibrationPatternsTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addPattern,
        icon: const Icon(LucideIcons.plus),
        label: Text(l10n.vibrationPatternAdd),
      ),
      body: MaxWidth(
        child: ListView(
          children: [
            _Section(
              title: l10n.ringtoneSectionBuiltIn,
              patterns: builtIn,
              onTest: _test,
              onEdit: null,
              onDelete: null,
            ),
            _Section(
              title: l10n.ringtoneSectionCustom,
              patterns: custom,
              emptyLabel: l10n.vibrationPatternEmpty,
              onTest: _test,
              onEdit: _editPattern,
              onDelete: _deletePattern,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addPattern() async {
    final pattern = await Navigator.of(context).push<VibrationPattern>(
      MaterialPageRoute(builder: (_) => const VibrationPatternEditScreen()),
    );
    if (pattern == null || !mounted) return;
    await _repository.saveCustomPattern(pattern);
    _reload();
  }

  Future<void> _editPattern(VibrationPattern pattern) async {
    final updated = await Navigator.of(context).push<VibrationPattern>(
      MaterialPageRoute(
        builder: (_) => VibrationPatternEditScreen(pattern: pattern),
      ),
    );
    if (updated == null || !mounted) return;
    await _repository.saveCustomPattern(updated);
    _reload();
  }

  Future<void> _deletePattern(VibrationPattern pattern) async {
    final l10n = context.tr;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(pattern.name),
        content: Text(l10n.deleteAlarmConfirmationDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.deleteAlarm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _repository.deleteCustomPattern(pattern.id);
    _reload();
  }

  void _test(VibrationPattern pattern) {
    Vibration.vibrate(pattern: pattern.toVibrationPattern());
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.patterns,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
    this.emptyLabel,
  });

  final String title;
  final List<VibrationPattern> patterns;
  final void Function(VibrationPattern pattern) onTest;
  final void Function(VibrationPattern pattern)? onEdit;
  final void Function(VibrationPattern pattern)? onDelete;
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final l10n = context.tr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(title, style: theme.textTheme.muted),
        ),
        if (patterns.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              emptyLabel ?? l10n.vibrationPatternEmpty,
              style: theme.textTheme.muted,
            ),
          )
        else
          for (final pattern in patterns)
            ListTile(
              leading: const Icon(LucideIcons.vibrate),
              title: Text(pattern.name),
              subtitle: Text(_summarize(pattern)),
              onTap: onEdit == null ? null : () => onEdit!(pattern),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l10n.vibrationPatternTest,
                    icon: const Icon(LucideIcons.play),
                    onPressed: () => onTest(pattern),
                  ),
                  if (onDelete != null)
                    ShadIconButton.destructive(
                      icon: const Icon(LucideIcons.trash2, size: 18),
                      onPressed: () => onDelete!(pattern),
                    ),
                ],
              ),
            ),
      ],
    );
  }

  String _summarize(VibrationPattern pattern) {
    return pattern.segments
        .map(
          (s) =>
              '${s.vibrate ? 'Buzz' : 'Pause'} ${s.durationMs}ms',
        )
        .join('  •  ');
  }
}
