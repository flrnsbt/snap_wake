import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/scan_reference_capture_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_display.dart';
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
        ShadSwitch,
        ShadTheme,
        ShadToggleGroup,
        ShadToggleGroupItem,
        ShadToggleVariant;

class AlarmConfigScreen extends StatelessWidget {
  const AlarmConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);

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

  String _title(AppLocalizations? localizations, AlarmEditState state) {
    final isEditing = state is AlarmEditReady && state.isEditing;
    return isEditing
        ? localizations?.editAlarm ?? 'Edit alarm'
        : localizations?.newAlarm ?? 'New alarm';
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
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);

    return switch (state) {
      AlarmEditLoading() => const Center(child: CircularProgressIndicator()),
      AlarmEditLoadFailure() => _AlarmEditErrorState(
        message: localizations?.alarmLoadFailed ?? 'Could not load alarms.',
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
                    title: Text(localizations?.alarmDetails ?? 'Alarm details'),
                    footer: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: 12,
                      children: [
                        ShadButton.outline(
                          onPressed: () => context.pop(),
                          child: Text(localizations?.cancel ?? 'Cancel'),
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
                          child: Text(localizations?.saveAlarm ?? 'Save'),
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
                          _AlarmChallengesField(alarm: alarm),
                          ShadSwitch(
                            value: alarm.isEnabled,
                            onChanged: (isEnabled) {
                              context.read<AlarmEditBloc>().add(
                                AlarmEditEnabledChanged(isEnabled),
                              );
                            },
                            label: Text(
                              localizations?.alarmEnabledLabel ?? 'Enabled',
                            ),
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
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(
          localizations?.alarmLabel ?? 'Label',
          style: theme.textTheme.small,
        ),
        ShadInput(
          key: ValueKey('alarm-label-${alarm.uID}'),
          initialValue: alarm.label,
          placeholder: Text(localizations?.alarmLabelHint ?? 'e.g. Wake up'),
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
    final picked = await showTimePicker(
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
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);
    final materialLocalizations = MaterialLocalizations.of(context);
    final time = materialLocalizations.formatTimeOfDay(
      TimeOfDay(hour: alarm.hour, minute: alarm.minute),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(
          localizations?.alarmTimeLabel ?? 'Time',
          style: theme.textTheme.small,
        ),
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
      if (days.length == entry.value.length &&
          days.containsAll(entry.value)) {
        return entry.key;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);
    final materialLocalizations = MaterialLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Text(
          localizations?.alarmRepeatLabel ?? 'Repeat',
          style: theme.textTheme.small,
        ),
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
              child: Text(
                localizations?.alarmDoesNotRepeat ?? 'Does not repeat',
              ),
            ),
            ShadToggleGroupItem(
              value: 'daily',
              child: Text(localizations?.alarmEveryDay ?? 'Every day'),
            ),
            ShadToggleGroupItem(
              value: 'weekdays',
              child: Text(localizations?.alarmWeekdays ?? 'Weekdays'),
            ),
            ShadToggleGroupItem(
              value: 'weekend',
              child: Text(localizations?.alarmWeekend ?? 'Weekend'),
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
        Text(
          formatAlarmRepeat(context, alarm),
          style: theme.textTheme.muted,
        ),
      ],
    );
  }
}

class _AlarmChallengesField extends StatelessWidget {
  const _AlarmChallengesField({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(
          localizations?.alarmChallengesLabel ?? 'Challenges',
          style: theme.textTheme.small,
        ),
        if (alarm.challenges.isEmpty)
          Text(
            localizations?.alarmChallengesEmpty ??
                'No challenges. The alarm can be snoozed freely.',
            style: theme.textTheme.muted,
          )
        else
          for (var i = 0; i < alarm.challenges.length; i++)
            _ChallengeTile(
              index: i,
              challenge: alarm.challenges[i],
              onRemove: () => _updateChallenges(
                context,
                [...alarm.challenges]..removeAt(i),
              ),
            ),
        Align(
          alignment: Alignment.centerLeft,
          child: ShadButton.outline(
            size: ShadButtonSize.sm,
            onPressed: () => _addChallenge(context, alarm),
            leading: const Icon(LucideIcons.plus),
            child: Text(
              localizations?.alarmAddChallenge ?? 'Add challenge',
            ),
          ),
        ),
      ],
    );
  }

  void _updateChallenges(BuildContext context, List<AlarmChallenge> challenges) {
    context.read<AlarmEditBloc>().add(AlarmEditChallengesChanged(challenges));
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
    final isWide = MediaQuery.sizeOf(context).width >= 600;
    if (isWide) {
      return showDialog<String>(
        context: context,
        builder: (dialogContext) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: const _ChallengePickerContent(),
          ),
        ),
      );
    }
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => const SafeArea(
        child: _ChallengePickerContent(),
      ),
    );
  }
}

/// Content shared by the challenge picker dialog and bottom sheet.
class _ChallengePickerContent extends StatelessWidget {
  const _ChallengePickerContent();

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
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
                      localizations?.challengePickerTitle ??
                          'Choose a challenge',
                      style: theme.textTheme.h4,
                    ),
                    Text(
                      localizations?.challengePickerDescription ??
                          'Challenges must all be completed, in order, '
                              'before the alarm can be snoozed.',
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
            title:
                localizations?.challengeScanObject ?? 'Scan an object',
            description:
                localizations?.challengeScanDescription ??
                'Capture a photo of an object. At alarm time you must '
                    'show that object to the camera.',
            badge: null,
            onTap: () => Navigator.of(context).pop('scan'),
          ),
          _ChallengeOptionTile(
            icon: LucideIcons.calculator,
            title:
                localizations?.challengeMathTitle ??
                'Solve a math problem',
            description:
                localizations?.challengeMathDescription ??
                'Answer a quick calculation to prove you\'re awake.',
            badge: localizations?.challengeComingSoon ?? 'Coming soon',
            onTap: null,
          ),
          _ChallengeOptionTile(
            icon: LucideIcons.vibrate,
            title:
                localizations?.challengeShakeTitle ?? 'Shake to dismiss',
            description:
                localizations?.challengeShakeDescription ??
                'Shake the phone to snooze the alarm.',
            badge: localizations?.challengeComingSoon ?? 'Coming soon',
            onTap: null,
          ),
        ],
      ),
    );
  }
}

class _HowItWorksCard extends StatelessWidget {
  const _HowItWorksCard({required this.localizations});

  final AppLocalizations? localizations;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final steps = [
      localizations?.challengeStepCapture ??
          'Capture a reference photo of any object',
      localizations?.challengeStepShow ??
          'When the alarm rings, show the object to the camera',
      localizations?.challengeStepOrder ??
          'All challenges must be completed in order',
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
          Text(
            localizations?.challengeHowItWorks ?? 'How it works',
            style: theme.textTheme.small,
          ),
          for (var i = 0; i < steps.length; i++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  '${i + 1}.',
                  style: theme.textTheme.muted,
                ),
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

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: theme.colorScheme.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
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
      ),
    );
  }
}

class _ChallengeTile extends StatelessWidget {
  const _ChallengeTile({
    required this.index,
    required this.challenge,
    required this.onRemove,
  });

  final int index;
  final AlarmChallenge challenge;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);

    final (icon, title, subtitle) = switch (challenge) {
      AlarmScanChallenge(:final name, :final detectedLabel) => (
        LucideIcons.scanLine,
        name.isNotEmpty
            ? name
            : localizations?.challengeScanObject ?? 'Scan an object',
        detectedLabel,
      ),
      _ => (LucideIcons.circleHelp, 'Challenge', null),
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
                Text('$index. $title', style: theme.textTheme.small),
                if (subtitle != null)
                  Text(subtitle, style: theme.textTheme.muted),
              ],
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
    final localizations = AppLocalizations.of(context);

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
              child: Text(localizations?.cancel ?? 'Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

String _errorMessage(AppLocalizations? localizations, AlarmEditError error) {
  return switch (error) {
    AlarmEditError.load =>
      localizations?.alarmLoadFailed ?? 'Could not load alarms.',
    AlarmEditError.save =>
      localizations?.alarmSaveFailed ?? 'Could not save the alarm.',
    AlarmEditError.delete =>
      localizations?.alarmDeleteFailed ?? 'Could not delete the alarm.',
  };
}
