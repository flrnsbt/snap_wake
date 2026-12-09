import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/scan_reference_capture_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/scan_verification_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_preview_controller.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_tile.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/vibration_timeline.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadAlert,
        ShadButton,
        ShadButtonSize,
        ShadCard,
        ShadIconButton,
        ShadInput,
        ShadItem,
        ShadItemGroup,
        ShadItemMedia,
        ShadItemSeparator,
        ShadSwitch,
        ShadTheme,
        ShadToggleGroup,
        ShadToggleGroupItem,
        ShadToggleVariant;

class AlarmConfigScreen extends StatelessWidget {
  const AlarmConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return BlocConsumer<AlarmEditBloc, AlarmEditState>(
      listener: (context, state) {
        if (state is AlarmEditSaveSuccess || state is AlarmEditDeleteSuccess) {
          context.read<AlarmOverviewBloc>().add(
            const AlarmOverviewRefreshRequested(),
          );
          context.pop();
        }
      },
      builder: (context, state) {
        return MaxWidth(
          child: Scaffold(
            appBar: AppBar(
              title: Text(_title(localizations, state)),
              actions: [
                if (state is AlarmEditReady && state.isEditing)
                  ShadIconButton.destructive(
                    icon: const Icon(LucideIcons.trash2),
                    onPressed: state.isDeleting
                        ? null
                        : () => _deleteAlarm(context),
                  ),
              ],
            ),
            body: SafeArea(child: _AlarmConfigBody(state: state)),
          ),
        );
      },
    );
  }

  String _title(AppLocalizations localizations, AlarmEditState state) {
    final isEditing = state is AlarmEditReady && state.isEditing;
    return isEditing ? localizations.editAlarm : localizations.newAlarm;
  }

  Future<void> _deleteAlarm(BuildContext context) async {
    if (!await confirmAlarmDeletion(context) || !context.mounted) return;
    context.read<AlarmEditBloc>().add(const AlarmEditDeleteRequested());
  }
}

class _AlarmConfigBody extends StatelessWidget {
  const _AlarmConfigBody({required this.state});

  final AlarmEditState state;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return switch (state) {
      AlarmEditLoading() => const Center(child: CircularProgressIndicator()),
      AlarmEditLoadFailure() => _AlarmEditErrorState(
        message: localizations.alarmLoadFailed,
        onBack: () => context.pop(),
      ),
      AlarmEditReady(
        :final alarm,
        :final isSaving,
        :final isDeleting,
        :final error,
      ) =>
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: ShadAlert.destructive(
                        icon: const Icon(LucideIcons.circleAlert),
                        title: Text(_errorMessage(localizations, error)),
                      ),
                    ),
                  ShadCard(
                    footer: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: 12,
                      children: [
                        ShadButton.outline(
                          onPressed: () => context.pop(),
                          child: Text(localizations.cancel),
                        ),
                        ShadButton(
                          enabled: !isSaving && !isDeleting,
                          onPressed: () {
                            context.read<AlarmEditBloc>().add(
                              const AlarmEditSubmitted(),
                            );
                          },
                          leading: isSaving
                              ? SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: theme.colorScheme.primaryForeground,
                                  ),
                                )
                              : null,
                          child: Text(localizations.saveAlarm),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 20,
                        children: [
                          _AlarmLabelField(alarm: alarm),
                          _AlarmTimeField(alarm: alarm),
                          _AlarmRepeatField(alarm: alarm),
                          _AlarmSoundSection(alarm: alarm),
                                                    _AlarmChallengesField(alarm: alarm),

                          ShadSwitch(
                            value: alarm.isEnabled,
                            onChanged: (isEnabled) {
                              context.read<AlarmEditBloc>().add(
                                AlarmEditEnabledChanged(isEnabled),
                              );
                            },
                            label: Text(localizations.alarmEnabledLabel),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      AlarmEditSaveSuccess() ||
      AlarmEditDeleteSuccess() => const SizedBox.shrink(),
      _ => const SizedBox.shrink(),
    };
  }
}

class _AlarmLabelField extends StatelessWidget {
  const _AlarmLabelField({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(localizations.alarmLabel, style: theme.textTheme.small),
        ShadInput(
          key: ValueKey('alarm-label-${alarm.uID}'),
          initialValue: alarm.label,
          placeholder: Text(localizations.alarmLabelHint),
          onChanged: (label) {
            context.read<AlarmEditBloc>().add(AlarmEditLabelChanged(label));
          },
        ),
      ],
    );
  }
}

class _AlarmTimeField extends StatelessWidget {
  const _AlarmTimeField({required this.alarm});

  final AlarmConfig alarm;

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showAppTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: alarm.hour, minute: alarm.minute),
    );
    if (picked == null || !context.mounted) return;
    context.read<AlarmEditBloc>().add(
      AlarmEditTimeChanged(hour: picked.hour, minute: picked.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);
    final materialLocalizations = MaterialLocalizations.of(context);
    final time = materialLocalizations.formatTimeOfDay(
      TimeOfDay(hour: alarm.hour, minute: alarm.minute),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(localizations.alarmTimeLabel, style: theme.textTheme.small),
        ShadButton.outline(
          onPressed: () => _pickTime(context),
          leading: const Icon(LucideIcons.clock),
          child: Text(time),
        ),
      ],
    );
  }
}

class _AlarmRepeatField extends StatelessWidget {
  const _AlarmRepeatField({required this.alarm});

  final AlarmConfig alarm;

  static const _presetDays = {
    'none': <int>{},
    'daily': {1, 2, 3, 4, 5, 6, 7},
    'weekdays': {1, 2, 3, 4, 5},
    'weekend': {6, 7},
  };

  String? _activePreset() {
    final days = alarm.repeatDays.toSet();
    for (final entry in _presetDays.entries) {
      if (days.length == entry.value.length && days.containsAll(entry.value)) {
        return entry.key;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);
    final materialLocalizations = MaterialLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Text(localizations.alarmRepeatLabel, style: theme.textTheme.small),
        ShadToggleGroup<String>(
          key: ValueKey('alarm-repeat-preset-${alarm.uID}'),
          variant: ShadToggleVariant.outline,
          size: ShadButtonSize.sm,
          spacing: 4,
          initialValue: _activePreset(),
          allowDeselection: false,
          onChanged: (preset) {
            if (preset == null) return;
            context.read<AlarmEditBloc>().add(
              AlarmEditRepeatDaysChanged(_presetDays[preset]!),
            );
          },
          items: [
            ShadToggleGroupItem(
              value: 'none',
              child: Text(localizations.alarmDoesNotRepeat),
            ),
            ShadToggleGroupItem(
              value: 'daily',
              child: Text(localizations.alarmEveryDay),
            ),
            ShadToggleGroupItem(
              value: 'weekdays',
              child: Text(localizations.alarmWeekdays),
            ),
            ShadToggleGroupItem(
              value: 'weekend',
              child: Text(localizations.alarmWeekend),
            ),
          ],
        ),
        ShadToggleGroup<int>.multiple(
          key: ValueKey('alarm-repeat-${alarm.uID}'),
          variant: ShadToggleVariant.outline,
          size: ShadButtonSize.sm,
          spacing: 4,
          initialValues: alarm.repeatDays.toSet(),
          onChanged: (repeatDays) {
            context.read<AlarmEditBloc>().add(
              AlarmEditRepeatDaysChanged(repeatDays),
            );
          },
          items: List.generate(7, (index) {
            final day = index + 1;
            return ShadToggleGroupItem<int>(
              value: day,
              child: Text(materialLocalizations.narrowWeekdays[day % 7]),
            );
          }),
        ),
      ],
    );
  }
}

/// Button that opens the ringtone picker. Selecting returns a ringtone ID,
/// or null to use the default.
class _AlarmRingtoneField extends StatelessWidget {
  const _AlarmRingtoneField({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return BlocSelector<RingtoneBloc, RingtoneState, String>(
      selector: (state) {
        if (state is! RingtoneLoaded) return '…';
        Ringtone? selected;
        Ringtone? effectiveDefault;
        for (final ringtone in state.ringtones) {
          if (ringtone.id == alarm.ringtoneId) selected = ringtone;
          if (ringtone.id == state.defaultRingtoneId) {
            effectiveDefault = ringtone;
          }
        }
        return selected?.name ?? effectiveDefault?.name ?? '…';
      },
      builder: (context, displayName) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Row(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    localizations.alarmRingtoneLabel,
                    style: theme.textTheme.small,
                  ),
                ),
                ShadButton.outline(
                  onPressed: () => _pickRingtone(context, alarm),
                  leading: const Icon(LucideIcons.music),
                  child: Text(displayName),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _pickRingtone(BuildContext context, AlarmConfig alarm) async {
    final result = await _showRingtonePicker(context, alarm.ringtoneId);
    if (result == null || !context.mounted) return;
    // (picked, id): picked=false means dismissed; id=null means default.
    final (picked, id) = result;
    if (!picked) return;
    context.read<AlarmEditBloc>().add(AlarmEditRingtoneChanged(id));
  }

  /// Shows the ringtone picker as a centered dialog on wide screens
  /// (desktop/web) and a bottom sheet everywhere else.
  /// Returns (picked, ringtoneId) — id null selects the default.
  Future<(bool, String?)?> _showRingtonePicker(
    BuildContext context,
    String? selectedId,
  ) {
    return showAppAdaptiveDialog<(bool, String?)>(
      context: context,
      title: Text(context.tr.ringtonePickerTitle),
      contentBuilder: (_) => _RingtonePickerContent(selectedId: selectedId),
    );
  }
}

/// Groups the ringtone picker, per-alarm vibrate toggle and vibration
/// pattern picker under a single "Sound" section.
class _AlarmSoundSection extends StatelessWidget {
  const _AlarmSoundSection({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        _AlarmRingtoneField(alarm: alarm),
        _AlarmVibrateField(alarm: alarm),
      ],
    );
  }
}

class _AlarmVibrateField extends StatelessWidget {
  const _AlarmVibrateField({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return Row(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: Text(localizations.alarmVibrateLabel)),
        _AlarmVibrationPatternField(selectedId: alarm.vibrationPatternId),
      ],
    );
  }
}

/// Button that opens the vibration pattern picker. Null selection means
/// the default (first built-in) pattern.
class _AlarmVibrationPatternField extends StatelessWidget {
  const _AlarmVibrationPatternField({required this.selectedId});

  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final patterns = context.read<VibrationRepository>().getPatterns();

    VibrationPattern? selected;
    VibrationPattern? fallback;
    for (final pattern in patterns) {
      if (pattern.id == selectedId) selected = pattern;
      fallback ??= pattern;
    }

    return ShadButton.outline(
      onPressed: () => _pickPattern(context),
      leading: const Icon(LucideIcons.vibrate),
      child: Text(selected?.name ?? fallback?.name ?? '…'),
    );
  }

  Future<void> _pickPattern(BuildContext context) async {
    final patterns = context.read<VibrationRepository>().getPatterns();
    if (patterns.isEmpty) return;
    final result = await showAppAdaptiveDialog<String?>(
      context: context,
      title: Text(context.tr.vibrationPatternPickerTitle),
      contentBuilder: (_) => _VibrationPatternPickerContent(
        patterns: patterns,
        selectedId: selectedId,
      ),
    );
    if (result == null || !context.mounted) return;
    // Sentinel for "use default" vs dismissed.
    context.read<AlarmEditBloc>().add(
      AlarmEditVibrationPatternChanged(
        result == _VibrationPatternPickerContent.defaultValue ? null : result,
      ),
    );
  }
}

class _VibrationPatternPickerContent extends StatelessWidget {
  const _VibrationPatternPickerContent({
    required this.patterns,
    required this.selectedId,
  });

  static const defaultValue = '__default__';

  final List<VibrationPattern> patterns;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);
    final fallback = patterns.isEmpty ? null : patterns.first;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: theme.colorScheme.border),
          borderRadius: theme.radius,
        ),
        child: ShadItemGroup(
          children: [
            ShadItem(
              onPressed: () => Navigator.of(context).pop(defaultValue),
              media: const ShadItemMedia.icon(child: Icon(LucideIcons.star)),
              title: Text(
                localizations.ringtonePickerDefault(fallback?.name ?? ''),
              ),
              actions: selectedId == null
                  ? Icon(
                      LucideIcons.check,
                      size: 18,
                      color: theme.colorScheme.primary,
                    )
                  : null,
            ),
            for (final pattern in patterns) ...[
              const ShadItemSeparator(),
              ShadItem(
                onPressed: () => Navigator.of(context).pop(pattern.id),
                media: const ShadItemMedia.icon(
                  child: Icon(LucideIcons.vibrate),
                ),
                title: Text(pattern.name),
                description: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: VibrationTimeline(segments: pattern.segments, height: 6),
                ),
                actions: pattern.id == selectedId
                    ? Icon(
                        LucideIcons.check,
                        size: 18,
                        color: theme.colorScheme.primary,
                      )
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Ringtone picker content shared by the dialog and bottom sheet. Pops with
/// (true, ringtoneId) on selection — ringtoneId null means the default.
class _RingtonePickerContent extends StatefulWidget {
  const _RingtonePickerContent({this.selectedId});
  final String? selectedId;

  @override
  State<_RingtonePickerContent> createState() => _RingtonePickerContentState();
}

class _RingtonePickerContentState extends State<_RingtonePickerContent> {
  late final RingtonePreviewController _preview;

  @override
  void initState() {
    super.initState();
    _preview = RingtonePreviewController(context.read<RingtoneRepository>());
  }

  @override
  void dispose() {
    _preview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return BlocBuilder<RingtoneBloc, RingtoneState>(
      builder: (context, state) {
        if (state is! RingtoneLoaded) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.border),
              borderRadius: theme.radius,
            ),
            child: ShadItemGroup(
              children: [
                // Default option: resolves to null ringtoneId.
                ShadItem(
                  onPressed: () => Navigator.of(context).pop((true, null)),
                  media: const ShadItemMedia.icon(
                    child: Icon(LucideIcons.star),
                  ),
                  title: Text(
                    localizations.ringtonePickerDefault(
                      state.defaultRingtone?.name ?? '',
                    ),
                  ),
                  actions: widget.selectedId == null
                      ? Icon(
                          LucideIcons.check,
                          size: 18,
                          color: theme.colorScheme.primary,
                        )
                      : null,
                ),
                for (final ringtone in state.ringtones) ...[
                  const ShadItemSeparator(),
                  RingtoneTile(
                    ringtone: ringtone,
                    isDefault: ringtone.id == state.defaultRingtoneId,
                    preview: _preview,
                    selected: ringtone.id == widget.selectedId,
                    onTap: () => Navigator.of(context).pop((true, ringtone.id)),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AlarmChallengesField extends StatelessWidget {
  const _AlarmChallengesField({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return Row(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                localizations.alarmChallengesLabel,
                style: theme.textTheme.small,
              ),
              if (alarm.challenges.isEmpty)
                Text(
                  localizations.alarmChallengesEmpty,
                  style: theme.textTheme.small.copyWith(fontSize: 11.5),
                )
              else
                for (var i = 0; i < alarm.challenges.length; i++)
                  _ChallengeTile(
                    index: i,
                    challenge: alarm.challenges[i],
                    onTest: alarm.challenges[i] is AlarmScanChallenge
                        ? () => _testScanChallenge(
                            context,
                            alarm.challenges[i] as AlarmScanChallenge,
                          )
                        : null,
                    onRemove: () => _updateChallenges(
                      context,
                      [...alarm.challenges]..removeAt(i),
                    ),
                  ),
            ],
          ),
        ),
        ShadButton.outline(
          size: ShadButtonSize.sm,
          onPressed: () => _addChallenge(context, alarm),
          leading: const Icon(LucideIcons.plus),
          child: Text(localizations.alarmAddChallenge),
        ),
      ],
    );
  }

  void _updateChallenges(
    BuildContext context,
    List<AlarmChallenge> challenges,
  ) {
    context.read<AlarmEditBloc>().add(AlarmEditChallengesChanged(challenges));
  }

  Future<void> _testScanChallenge(
    BuildContext context,
    AlarmScanChallenge challenge,
  ) async {
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ScanVerificationScreen(challenge: challenge),
      ),
    );
    if (verified != true || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr.scanVerifySuccessMessage)),
    );
  }

  Future<void> _addChallenge(BuildContext context, AlarmConfig alarm) async {
    final type = await _showChallengePicker(context);
    if (type != 'scan' || !context.mounted) return;

    final challenge = await Navigator.of(context).push<AlarmScanChallenge>(
      MaterialPageRoute(builder: (_) => const ScanReferenceCaptureScreen()),
    );
    if (challenge == null || !context.mounted) return;

    _updateChallenges(context, [...alarm.challenges, challenge]);
  }

  /// Shows the challenge type picker as a centered dialog on wide screens
  /// (desktop/web) and a bottom sheet everywhere else.
  Future<String?> _showChallengePicker(BuildContext context) {
    return showAppAdaptiveDialog<String>(
      context: context,
      contentBuilder: (_) => const _ChallengePickerContent(),
    );
  }
}

/// Content shared by the challenge picker dialog and bottom sheet.
class _ChallengePickerContent extends StatelessWidget {
  const _ChallengePickerContent();

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.target,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizations.challengePickerTitle,
                    style: theme.textTheme.h4,
                  ),
                  Text(
                    localizations.challengePickerDescription,
                    style: theme.textTheme.muted,
                  ),
                ],
              ),
            ),
          ],
        ),
        _HowItWorksCard(localizations: localizations),
        _ChallengeOptionTile(
          icon: LucideIcons.scanLine,
          title: localizations.challengeScanObject,
          description: localizations.challengeScanDescription,
          badge: null,
          onTap: () => Navigator.of(context).pop('scan'),
        ),
        _ChallengeOptionTile(
          icon: LucideIcons.calculator,
          title: localizations.challengeMathTitle,
          description: localizations.challengeMathDescription,
          badge: localizations.challengeComingSoon,
          onTap: null,
        ),
        _ChallengeOptionTile(
          icon: LucideIcons.vibrate,
          title: localizations.challengeShakeTitle,
          description: localizations.challengeShakeDescription,
          badge: localizations.challengeComingSoon,
          onTap: null,
        ),
      ],
    );
  }
}

class _HowItWorksCard extends StatelessWidget {
  const _HowItWorksCard({required this.localizations});

  final AppLocalizations localizations;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final steps = [
      localizations.challengeStepCapture,
      localizations.challengeStepShow,
      localizations.challengeStepOrder,
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(localizations.challengeHowItWorks, style: theme.textTheme.small),
          for (var i = 0; i < steps.length; i++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text('${i + 1}.', style: theme.textTheme.muted),
                Expanded(child: Text(steps[i], style: theme.textTheme.muted)),
              ],
            ),
        ],
      ),
    );
  }
}

class _ChallengeOptionTile extends StatelessWidget {
  const _ChallengeOptionTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final enabled = onTap != null;

    return ShadItem.outline(
      onPressed: onTap,
      // borderRadius: BorderRadius.circular(8),
      child:  Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(
              icon,
              color: enabled
                  ? theme.colorScheme.primary
                  : theme.colorScheme.muted,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.small.copyWith(
                            color: enabled
                                ? theme.colorScheme.foreground
                                : theme.colorScheme.muted,
                          ),
                        ),
                      ),
                      if (badge != null)
                        Text(badge!, style: theme.textTheme.muted),
                    ],
                  ),
                  Text(description, style: theme.textTheme.muted),
                ],
              ),
            ),
            if (enabled) Icon(LucideIcons.chevronRight, size: 18),
          ],
        
      ),
    );
  }
}

class _ChallengeTile extends StatelessWidget {
  const _ChallengeTile({
    required this.index,
    required this.challenge,
    required this.onRemove,
    this.onTest,
  });

  final int index;
  final AlarmChallenge challenge;
  final VoidCallback onRemove;
  final VoidCallback? onTest;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    final (icon, title, subtitle) = switch (challenge) {
      AlarmScanChallenge(:final name, :final detectedLabel, :final shotCount) =>
        (
          LucideIcons.scanLine,
          name.isNotEmpty ? name : localizations.challengeScanObject,
          [
            if (detectedLabel != null && detectedLabel.isNotEmpty) detectedLabel,
            if (shotCount > 0) localizations.scanShotsCount(shotCount),
          ].join(' • '),
        ),
      _ => (LucideIcons.circleHelp, 'Challenge', ''),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${index + 1}. $title', style: theme.textTheme.small),
                if (subtitle.isNotEmpty)
                  Text(subtitle, style: theme.textTheme.muted),
              ],
            ),
          ),
          if (onTest != null)
            Tooltip(
              message: localizations.scanVerifyTestAction,
              child: ShadIconButton.ghost(
                icon: const Icon(LucideIcons.scanEye, size: 16),
                onPressed: onTest,
              ),
            ),
          ShadIconButton.ghost(
            icon: const Icon(LucideIcons.x, size: 16),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _AlarmEditErrorState extends StatelessWidget {
  const _AlarmEditErrorState({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ShadAlert.destructive(
              icon: const Icon(LucideIcons.circleAlert),
              title: Text(message),
            ),
            const SizedBox(height: 16),
            ShadButton.outline(
              onPressed: onBack,
              child: Text(localizations.cancel),
            ),
          ],
        ),
      ),
    );
  }
}

String _errorMessage(AppLocalizations localizations, AlarmEditError error) {
  return switch (error) {
    AlarmEditError.load => localizations.alarmLoadFailed,
    AlarmEditError.save => localizations.alarmSaveFailed,
    AlarmEditError.delete => localizations.alarmDeleteFailed,
  };
}
