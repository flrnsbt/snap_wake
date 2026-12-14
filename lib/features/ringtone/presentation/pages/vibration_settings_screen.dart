import 'dart:async';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:ai_alarm/core/utils/app_page_route.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/vibration_pattern_edit_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/vibration_timeline.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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
        ShadItem,
        ShadItemGroup,
        ShadItemSeparator,
        ShadSwitch,
        ShadTheme;
import 'package:vibration/vibration.dart';

/// Manages vibration preferences: global toggle, built-in patterns, and
/// user-created custom patterns.
class VibrationSettingsScreen extends StatefulWidget {
  const VibrationSettingsScreen({super.key});

  @override
  State<VibrationSettingsScreen> createState() =>
      _VibrationSettingsScreenState();
}

class _VibrationSettingsScreenState extends State<VibrationSettingsScreen> {
  List<VibrationPattern> _patterns = const [];
  String? _defaultPatternId;
  String? _testingPatternId;
  Timer? _testingTimer;

  VibrationRepository get _repository => context.read<VibrationRepository>();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _testingTimer?.cancel();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _patterns = _repository.getPatterns();
      _defaultPatternId = _repository.defaultPatternId;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final builtIn = _patterns.where((p) => !p.isCustom).toList();
    final custom = _patterns.where((p) => p.isCustom).toList();

    return MaxWidth(
      child: ShadScaffold(
        appBar: ShadAppBar(title: l10n.vibrationPatternsTitle),
        floatingActionButton: custom.isEmpty
            ? null
            : ShadButton(
                onPressed: _addPattern,
                leading: const Icon(LucideIcons.plus),
                child: Text(l10n.vibrationPatternAdd),
              ),
        body: SafeArea(
          child: BlocBuilder<VibrationCubit, bool>(
            builder: (context, vibrationEnabled) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 20,
                        children: [
                          _VibrationEnabledCard(enabled: vibrationEnabled),
                          if (!vibrationEnabled)
                            ShadAlert(
                              icon: const Icon(LucideIcons.circleAlert),
                              title: Text(l10n.vibrationEnabledTitle),
                              description: Text(l10n.vibrationDisabledHint),
                            ),
                          _PatternSection(
                            title: l10n.ringtoneSectionBuiltIn,
                            patterns: builtIn,
                            vibrationEnabled: vibrationEnabled,
                            testingPatternId: _testingPatternId,
                            defaultPatternId: _defaultPatternId,
                            onTest: _test,
                            onSetDefault: _setDefault,
                          ),
                          _PatternSection(
                            title: l10n.ringtoneSectionCustom,
                            patterns: custom,
                            vibrationEnabled: vibrationEnabled,
                            testingPatternId: _testingPatternId,
                            defaultPatternId: _defaultPatternId,
                            onTest: _test,
                            onSetDefault: _setDefault,
                            onEdit: _editPattern,
                            onDelete: _deletePattern,
                            emptyState: _CustomPatternsEmptyState(
                              onAddPattern: _addPattern,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _addPattern() async {
    final pattern = await Navigator.of(context).push<VibrationPattern>(
      appPageRoute((_) => const VibrationPatternEditScreen()),
    );
    if (pattern == null || !mounted) return;
    await _repository.saveCustomPattern(pattern);
    _reload();
  }

  Future<void> _editPattern(VibrationPattern pattern) async {
    final updated = await Navigator.of(context).push<VibrationPattern>(
      appPageRoute((_) => VibrationPatternEditScreen(pattern: pattern)),
    );
    if (updated == null || !mounted) return;
    await _repository.saveCustomPattern(updated);
    _reload();
  }

  Future<void> _deletePattern(VibrationPattern pattern) async {
    final l10n = context.tr;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: pattern.name,
      description: l10n.deleteVibrationConfirmationDescription,
      confirmLabel: l10n.deleteAlarm,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _repository.deleteCustomPattern(pattern.id);
    _reload();
  }

  Future<void> _setDefault(VibrationPattern pattern) async {
    await _repository.setDefaultPattern(pattern.id);
    _reload();
  }

  void _test(VibrationPattern pattern) {
    _testingTimer?.cancel();
    setState(() => _testingPatternId = pattern.id);
    unawaited(
      Vibration.vibrate(
        pattern: pattern.toVibrationPattern(),
        intensities: pattern.toVibrationIntensities(),
      ).catchError((Object e) {
        debugPrint('Vibration test failed: $e');
      }),
    );

    final durationMs = pattern.totalDurationMs.clamp(300, 10000);
    _testingTimer = Timer(Duration(milliseconds: durationMs), () {
      if (!mounted) return;
      setState(() => _testingPatternId = null);
    });
  }
}

class _VibrationEnabledCard extends StatelessWidget {
  const _VibrationEnabledCard({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return ShadCard(
      padding: EdgeInsets.zero,
      child: ShadItem(
        onPressed: () => context.read<VibrationCubit>().setEnabled(!enabled),
        media: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: enabled
                ? theme.colorScheme.primary.withValues(alpha: 0.12)
                : theme.colorScheme.muted,
            borderRadius: theme.radius,
            border: Border.all(
              color: enabled
                  ? theme.colorScheme.primary.withValues(alpha: 0.3)
                  : theme.colorScheme.border,
            ),
          ),
          child: Icon(
            LucideIcons.vibrate,
            size: 18,
            color: enabled
                ? theme.colorScheme.primary
                : theme.colorScheme.mutedForeground,
          ),
        ),
        title: Text(l10n.vibrationEnabledTitle),
        description: Text(l10n.vibrationEnabledDescription),
        actions: ShadSwitch(
          value: enabled,
          onChanged: (value) =>
              context.read<VibrationCubit>().setEnabled(value),
        ),
      ),
    );
  }
}

class _PatternSection extends StatelessWidget {
  const _PatternSection({
    required this.title,
    required this.patterns,
    required this.vibrationEnabled,
    required this.testingPatternId,
    required this.onTest,
    this.defaultPatternId,
    this.onSetDefault,
    this.onEdit,
    this.onDelete,
    this.emptyState,
  });

  final String title;
  final List<VibrationPattern> patterns;
  final bool vibrationEnabled;
  final String? testingPatternId;
  final String? defaultPatternId;
  final void Function(VibrationPattern pattern) onTest;
  final void Function(VibrationPattern pattern)? onSetDefault;
  final void Function(VibrationPattern pattern)? onEdit;
  final void Function(VibrationPattern pattern)? onDelete;
  final Widget? emptyState;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 8,
          children: [
            Text(title, style: theme.textTheme.large),
            ShadBadge.secondary(child: Text('${patterns.length}')),
          ],
        ),
        if (patterns.isEmpty)
          emptyState ?? const SizedBox.shrink()
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              border: Border.all(color: theme.colorScheme.border),
              borderRadius: theme.radius,
            ),
            child: ShadItemGroup(
              children: [
                for (var i = 0; i < patterns.length; i++) ...[
                  if (i > 0) const ShadItemSeparator(),
                  _VibrationPatternTile(
                    pattern: patterns[i],
                    vibrationEnabled: vibrationEnabled,
                    isTesting: testingPatternId == patterns[i].id,
                    isDefault: patterns[i].id == defaultPatternId,
                    onTap: onEdit != null
                        ? () => onEdit!(patterns[i])
                        : () => onTest(patterns[i]),
                    onTest: () => onTest(patterns[i]),
                    onSetDefault: onSetDefault != null
                        ? () => onSetDefault!(patterns[i])
                        : null,
                    onEdit: onEdit != null ? () => onEdit!(patterns[i]) : null,
                    onDelete: onDelete != null
                        ? () => onDelete!(patterns[i])
                        : null,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _VibrationPatternTile extends StatelessWidget {
  const _VibrationPatternTile({
    required this.pattern,
    required this.vibrationEnabled,
    required this.isTesting,
    required this.onTap,
    required this.onTest,
    this.isDefault = false,
    this.onSetDefault,
    this.onEdit,
    this.onDelete,
  });

  final VibrationPattern pattern;
  final bool vibrationEnabled;
  final bool isTesting;
  final bool isDefault;
  final VoidCallback onTap;
  final VoidCallback onTest;
  final VoidCallback? onSetDefault;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return ShadItem(
      onPressed: onTap,
      backgroundColor: isTesting
          ? theme.colorScheme.primary.withValues(alpha: 0.06)
          : null,
      media: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: isTesting
              ? theme.colorScheme.primary.withValues(alpha: 0.14)
              : theme.colorScheme.muted,
          borderRadius: theme.radius,
          border: Border.all(
            color: isTesting
                ? theme.colorScheme.primary.withValues(alpha: 0.35)
                : theme.colorScheme.border,
          ),
        ),
        child: Icon(
          isTesting ? LucideIcons.activity : LucideIcons.vibrate,
          size: 18,
          color: isTesting
              ? theme.colorScheme.primary
              : theme.colorScheme.foreground,
        ),
      ),
      title: Text(pattern.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      description: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: VibrationTimeline(
          segments: pattern.segments,
          height: 8,
          active: vibrationEnabled,
        ),
      ),
      actions: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Tooltip(
            message: l10n.vibrationPatternTest,
            child: isTesting
                ? ShadIconButton.secondary(
                    width: 34,
                    height: 34,
                    iconSize: 15,
                    icon: Icon(
                      LucideIcons.activity,
                      color: theme.colorScheme.primary,
                    ),
                    onPressed: onTest,
                  )
                : ShadIconButton.outline(
                    width: 34,
                    height: 34,
                    iconSize: 15,
                    icon: const Icon(LucideIcons.play),
                    onPressed: onTest,
                  ),
          ),
          if (onSetDefault != null)
            Tooltip(
              message: l10n.vibrationPatternSetDefault,
              child: isDefault
                  ? ShadIconButton.secondary(
                      width: 34,
                      height: 34,
                      iconSize: 16,
                      icon: Icon(
                        LucideIcons.star,
                        color: theme.colorScheme.primary,
                      ),
                      onPressed: onSetDefault,
                    )
                  : ShadIconButton.ghost(
                      width: 34,
                      height: 34,
                      iconSize: 16,
                      icon: Icon(
                        LucideIcons.star,
                        color: theme.colorScheme.mutedForeground,
                      ),
                      onPressed: onSetDefault,
                    ),
            ),
          if (onEdit != null)
            Tooltip(
              message: l10n.vibrationPatternEdit,
              child: ShadIconButton.ghost(
                width: 34,
                height: 34,
                iconSize: 15,
                icon: Icon(
                  LucideIcons.pencilLine,
                  color: theme.colorScheme.mutedForeground,
                ),
                onPressed: onEdit,
              ),
            ),
          if (onDelete != null)
            Tooltip(
              message: l10n.deleteAlarm,
              child: ShadIconButton.ghost(
                width: 34,
                height: 34,
                iconSize: 15,
                foregroundColor: theme.colorScheme.destructive,
                icon: const Icon(LucideIcons.trash2),
                onPressed: onDelete,
              ),
            ),
        ],
      ),
    );
  }
}

class _CustomPatternsEmptyState extends StatelessWidget {
  const _CustomPatternsEmptyState({required this.onAddPattern});

  final VoidCallback onAddPattern;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return ShadCard(
      columnCrossAxisAlignment: CrossAxisAlignment.stretch,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: theme.colorScheme.muted,
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.activity,
              size: 22,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.vibrationPatternEmpty,
            style: theme.textTheme.p.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.vibrationCustomEmptyDescription,
            style: theme.textTheme.muted,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ShadButton.outline(
            size: ShadButtonSize.sm,
            leading: const Icon(LucideIcons.plus, size: 15),
            onPressed: onAddPattern,
            child: Text(l10n.vibrationPatternAdd),
          ),
        ],
      ),
    );
  }
}
