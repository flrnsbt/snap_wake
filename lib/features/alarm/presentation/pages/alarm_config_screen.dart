import 'dart:convert';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:ai_alarm/core/utils/app_page_route.dart';
import 'package:ai_alarm/core/widgets/deferred_widget.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/repositories/registered_object_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/challenge_pin_service.dart';
import 'package:ai_alarm/features/alarm/data/services/permissions_monitor.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/math_challenge_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/challenge_pin_dialog.dart';
import 'package:ai_alarm/features/alarm/scan_challenge_feature.dart'
    deferred as scan_challenge;
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_preview_controller.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_tile.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/vibration_timeline.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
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
        ShadSonner,
        ShadTheme,
        ShadToast,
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
          child: ShadScaffold(
            appBar: ShadAppBar(
              title: _title(localizations, state),
              actions: [
                if (state is AlarmEditReady && state.isEditing)
                  Padding(
                    padding: const EdgeInsets.only(right: 12.0),
                    child: ShadIconButton.destructive(
                      icon: const Icon(LucideIcons.trash2),
                      onPressed: state.isDeleting
                          ? null
                          : () => _deleteAlarm(context),
                    ),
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
        Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        if (error != null)
                          ShadAlert.destructive(
                            icon: const Icon(LucideIcons.circleAlert),
                            title: Text(_errorMessage(localizations, error)),
                          ),
                        _ConfigSectionCard(
                          title: localizations.alarmTimeLabel,
                          child: _AlarmTimeButton(alarm: alarm),
                        ),
                        _ConfigSectionCard(
                          title: localizations.alarmLabel,
                          child: _AlarmLabelField(alarm: alarm),
                        ),
                        _ConfigSectionCard(
                          title: localizations.alarmRepeatLabel,
                          child: _AlarmRepeatField(alarm: alarm),
                        ),
                        _ConfigSectionCard(
                          title: localizations.alarmSoundLabel,
                          child: _AlarmSoundSection(alarm: alarm),
                        ),
                        _ConfigSectionCard(
                          title: localizations.alarmChallengesLabel,
                          titleTrailing: ShadButton.outline(
                            size: ShadButtonSize.sm,
                            onPressed: () =>
                                _AlarmChallengesField._addChallenge(
                                  context,
                                  alarm,
                                ),
                            leading: const Icon(LucideIcons.plus),
                            child: Text(localizations.alarmAddChallenge),
                          ),
                          child: _AlarmChallengesField(alarm: alarm),
                        ),
                        _ConfigSectionCard(
                          title: localizations.alarmEnabledLabel,
                          child: ShadSwitch(
                            value: alarm.isEnabled,
                            onChanged: (isEnabled) {
                              context.read<AlarmEditBloc>().add(
                                AlarmEditEnabledChanged(isEnabled),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _AlarmConfigActionBar(
              isSaving: isSaving,
              isDeleting: isDeleting,
              onCancel: () => context.pop(),
              onSave: () => _submitAlarm(context),
            ),
          ],
        ),
      AlarmEditSaveSuccess() ||
      AlarmEditDeleteSuccess() => const SizedBox.shrink(),
      _ => const SizedBox.shrink(),
    };
  }
}

/// Verifies the OS permissions needed for the alarm to actually fire before
/// submitting; prompts the user to fix them when missing.
Future<void> _submitAlarm(BuildContext context) async {
  final bloc = context.read<AlarmEditBloc>();
  final state = bloc.state;
  if (state is! AlarmEditReady) {
    bloc.add(const AlarmEditSubmitted());
    return;
  }

  final allowed = await ensureAlarmSchedulingPermissions(
    context,
    permissionService: context.read<PermissionService>(),
    alarm: state.alarm,
  );
  if (!context.mounted) return;
  if (allowed) {
    bloc.add(const AlarmEditSubmitted());
    return;
  }
  ShadSonner.of(context)
      .show(ShadToast(title: Text(context.tr.alarmRequiresPermissions)));
}

class _AlarmLabelField extends StatelessWidget {
  const _AlarmLabelField({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return ShadInput(
      key: ValueKey('alarm-label-${alarm.uID}'),
      initialValue: alarm.label,
      placeholder: Text(localizations.alarmLabelHint),
      onChanged: (label) {
        context.read<AlarmEditBloc>().add(AlarmEditLabelChanged(label));
      },
    );
  }
}

/// Prominent, tappable time display — the alarm's most important setting.
class _AlarmTimeButton extends StatelessWidget {
  const _AlarmTimeButton({required this.alarm});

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
      alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat,
    );

    return Column(
      spacing: 8,
      children: [
        ShadButton.outline(
          height: 64,
          onPressed: () => _pickTime(context),

          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.clock,
                size: 28,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 16),
              Flexible(
                child: Text(
                  time,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.h2,
                ),
              ),
              const SizedBox(width: 16),
              Icon(
                LucideIcons.chevronRight,
                color: theme.colorScheme.mutedForeground,
              ),
            ],
          ),
        ),
        Center(
          child: Text(
            localizations.alarmTimeChangeHint,
            style: theme.textTheme.muted,
          ),
        ),
      ],
    );
  }
}

/// Titled card used to group each alarm setting section.
class _ConfigSectionCard extends StatelessWidget {
  const _ConfigSectionCard({
    required this.title,
    required this.child,
    this.titleTrailing,
  });

  final String title;
  final Widget child;
  final Widget? titleTrailing;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final titleText = Text(title, style: theme.textTheme.large);
    return ShadCard(
      title: titleTrailing == null
          ? titleText
          : Row(
              children: [
                Expanded(child: titleText),
                titleTrailing!,
              ],
            ),
      child: Padding(padding: const EdgeInsets.only(top: 12), child: child),
    );
  }
}

/// Pinned bottom bar with Cancel / Save actions.
class _AlarmConfigActionBar extends StatelessWidget {
  const _AlarmConfigActionBar({
    required this.isSaving,
    required this.isDeleting,
    required this.onCancel,
    required this.onSave,
  });

  final bool isSaving;
  final bool isDeleting;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: ShadButton.outline(
                onPressed: onCancel,
                child: Text(localizations.cancel, textAlign: TextAlign.center),
              ),
            ),
            Expanded(
              flex: 2,
              child: ShadButton(
                enabled: !isSaving && !isDeleting,
                onPressed: onSave,
                leading: isSaving
                    ? SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.primaryForeground,
                        ),
                      )
                    : null,
                child: Text(
                  localizations.saveAlarm,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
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
    final materialLocalizations = MaterialLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ShadToggleGroup<String>(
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
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ShadToggleGroup<int>.multiple(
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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  localizations.alarmRingtoneLabel,
                  style: theme.textTheme.small,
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
    final localizations = context.tr;
    return showAppAdaptiveDialog<(bool, String?)>(
      context: context,
      title: Text(localizations.ringtonePickerTitle),
      actions: [
        ShadButton.ghost(
          onPressed: () {
            context.push('/ringtones');
          },
          leading: const Icon(LucideIcons.settings2, size: 16),
          child: Text(localizations.ringtonePickerSettings),
        ),
      ],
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
        _AlarmFadeInField(alarm: alarm),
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
    final theme = ShadTheme.of(context);

    return Row(
      spacing: 24,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            localizations.alarmVibrateLabel,
            style: theme.textTheme.small,
          ),
        ),
        Row(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.center,

          children: [
            _AlarmVibrationPatternField(
              selectedId: alarm.vibrationPatternId,
              enabled: alarm.vibrate,
            ),
            ShadSwitch(
              value: alarm.vibrate,
              onChanged: (value) => context.read<AlarmEditBloc>().add(
                AlarmEditVibrateChanged(value),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Per-alarm fade-in toggle. The effective value sent to native playback is
/// `alarm.fadeIn || global fade-in preference`.
class _AlarmFadeInField extends StatelessWidget {
  const _AlarmFadeInField({required this.alarm});

  final AlarmConfig alarm;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return Row(
      spacing: 24,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            localizations.alarmFadeInLabel,
            style: theme.textTheme.small,
          ),
        ),
        ShadSwitch(
          value: alarm.fadeIn,
          onChanged: (value) =>
              context.read<AlarmEditBloc>().add(AlarmEditFadeInChanged(value)),
        ),
      ],
    );
  }
}

/// Button that opens the vibration pattern picker. Null selection means
/// the default (first built-in) pattern.
class _AlarmVibrationPatternField extends StatelessWidget {
  const _AlarmVibrationPatternField({
    required this.selectedId,
    this.enabled = true,
  });

  final String? selectedId;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<VibrationRepository>();
    final name = repository.resolvePattern(selectedId).name;

    return ShadButton.outline(
      onPressed: enabled ? () => _pickPattern(context) : null,
      leading: const Icon(LucideIcons.vibrate),
      child: Text(name),
    );
  }

  Future<void> _pickPattern(BuildContext context) async {
    final patterns = context.read<VibrationRepository>().getPatterns();
    if (patterns.isEmpty) return;
    final localizations = context.tr;
    final result = await showAppAdaptiveDialog<String?>(
      context: context,
      title: Text(localizations.vibrationPatternPickerTitle),
      actions: [
        ShadButton.ghost(
          onPressed: () {
            context.push('/vibrations');
          },
          leading: const Icon(LucideIcons.settings2, size: 16),
          child: Text(localizations.vibrationPatternPickerSettings),
        ),
      ],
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
    final fallback = context
        .read<VibrationRepository>()
        .resolvePattern(null)
        .name;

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
              title: Text(localizations.ringtonePickerDefault(fallback)),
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
                  child: VibrationTimeline(
                    segments: pattern.segments,
                    height: 6,
                  ),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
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
              onTest: switch (alarm.challenges[i]) {
                AlarmScanChallenge() => () => _testScanChallenge(
                  context,
                  alarm.challenges[i] as AlarmScanChallenge,
                ),
                AlarmMathChallenge() => () => _testMathChallenge(
                  context,
                  alarm.challenges[i] as AlarmMathChallenge,
                ),
                _ => null,
              },
              onRemove: () => _updateChallenges(
                context,
                [...alarm.challenges]..removeAt(i),
              ),
            ),
      ],
    );
  }

  static void _updateChallenges(
    BuildContext context,
    List<AlarmChallenge> challenges,
  ) {
    context.read<AlarmEditBloc>().add(AlarmEditChallengesChanged(challenges));
  }

  static Future<void> _testScanChallenge(
    BuildContext context,
    AlarmScanChallenge challenge,
  ) async {
    final verified = await Navigator.of(context).push<bool>(
      appPageRoute<bool>(
        (_) => DeferredWidget(
          loader: scan_challenge.loadLibrary,
          builder: (_) =>
              scan_challenge.ScanVerificationScreen(challenge: challenge),
        ),
      ),
    );
    if (verified != true || !context.mounted) return;
    ShadSonner.of(context)
        .show(ShadToast(title: Text(context.tr.scanVerifySuccessMessage)));
  }

  static Future<void> _testMathChallenge(
    BuildContext context,
    AlarmMathChallenge challenge,
  ) async {
    final solved = await Navigator.of(context).push<bool>(
      appPageRoute<bool>((_) => MathChallengeScreen(challenge: challenge)),
    );
    if (solved != true || !context.mounted) return;
    ShadSonner.of(context)
        .show(ShadToast(title: Text(context.tr.scanVerifySuccessMessage)));
  }

  static Future<void> _addChallenge(
    BuildContext context,
    AlarmConfig alarm,
  ) async {
    final type = await _AlarmChallengesField._showChallengePicker(context);
    if (type == null || !context.mounted) return;

    // Challenges can trap the user in an alarm they cannot solve, so a safety
    // PIN is required to unlock the emergency cancel button. Offer to create
    // one on first use; an existing PIN is reused silently.
    final pinService = _optionalPinService(context);
    var needsPinSetup = false;
    if (pinService != null) {
      try {
        needsPinSetup = !await pinService.hasPin();
      } catch (e) {
        debugPrint('Failed to check challenge PIN status: $e');
      }
    }
    if (needsPinSetup) {
      if (!context.mounted) return;
      final pinResult = await showChallengePinSetupDialog(
        context,
        allowSkip: true,
      );
      if (pinResult == ChallengePinSetupResult.cancelled || !context.mounted) {
        return;
      }
    }

    if (type == AlarmMathChallenge.typeValue) {
      if (!context.mounted) return;
      _updateChallenges(context, [
        ...alarm.challenges,
        AlarmMathChallenge(id: AlarmChallenge.newId('math')),
      ]);
      return;
    }
    if (type != 'scan' || !context.mounted) return;

    final registeredRepo = _optionalRegisteredRepo(context);
    final availableObjects = await _loadRegisteredObjects(
      context,
      alarm,
      registeredRepo,
    );
    if (!context.mounted) return;

    AlarmScanChallenge? selectedChallenge;
    var shouldScanNew = availableObjects.isEmpty;

    if (availableObjects.isNotEmpty) {
      final pickResult = await _showRegisteredObjectPicker(
        context,
        availableObjects,
        registeredRepo,
      );
      if (pickResult == null || !context.mounted) return;
      final (scanNew, picked) = pickResult;
      shouldScanNew = scanNew;
      if (!scanNew && picked != null) {
        selectedChallenge = AlarmScanChallenge(
          id: AlarmChallenge.newId('scan'),
          name: picked.name,
          referenceImageBase64: picked.primaryReferenceImageBase64,
          referenceImagesBase64: picked.effectiveReferenceImagesBase64,
          referenceEmbeddings: picked.referenceEmbeddings,
          centerEmbeddings: picked.centerEmbeddings,
          spatialEmbeddings: picked.spatialEmbeddings,
          augmentedEmbeddings: picked.augmentedEmbeddings,
          virtualEnvConfig: picked.virtualEnvConfig,
          detectedLabel: picked.detectedLabel,
          cameraLens: picked.cameraLens,
        );
      }
    }

    if (shouldScanNew) {
      if (availableObjects.length >=
          RegisteredObjectRepository.maxSavedObjects) {
        final l10n = context.tr;
        final proceed = await showAppAdaptiveDialog<bool>(
          context: context,
          title: Text(l10n.scanTooManyObjectsTitle),
          description: Text(l10n.scanTooManyObjectsMessage),
          contentBuilder: (_) => const SizedBox.shrink(),
          actions: [
            ShadButton.outline(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            ShadButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.scanTooManyObjectsContinue),
            ),
          ],
        );
        if (proceed != true || !context.mounted) return;
      }
      final captured = await Navigator.of(context).push<AlarmScanChallenge>(
        appPageRoute(
          (_) => DeferredWidget(
            loader: scan_challenge.loadLibrary,
            builder: (_) => scan_challenge.ScanReferenceCaptureScreen(),
          ),
        ),
      );
      if (captured == null || !context.mounted) return;
      await registeredRepo?.saveObject(captured);
      selectedChallenge = captured;
    }

    if (selectedChallenge == null || !context.mounted) return;
    _updateChallenges(context, [...alarm.challenges, selectedChallenge]);
  }

  static ChallengePinService? _optionalPinService(BuildContext context) {
    try {
      return context.read<ChallengePinService>();
    } catch (_) {
      return null;
    }
  }

  static RegisteredObjectRepository? _optionalRegisteredRepo(
    BuildContext context,
  ) {
    try {
      return context.read<RegisteredObjectRepository>();
    } catch (_) {
      return null;
    }
  }

  static Future<List<AlarmScanChallenge>> _loadRegisteredObjects(
    BuildContext context,
    AlarmConfig alarm,
    RegisteredObjectRepository? registeredRepo,
  ) async {
    if (registeredRepo != null) {
      return registeredRepo.getAvailableObjects(
        alarmRepository: context.read<AlarmRepository>(),
        draftChallenges: alarm.challenges,
      );
    }

    final collected = <AlarmScanChallenge>[
      for (final c in alarm.challenges)
        if (c is AlarmScanChallenge) c,
    ];
    try {
      final alarms = await context.read<AlarmRepository>().getAlarms();
      for (final stored in alarms) {
        for (final c in stored.challenges) {
          if (c is AlarmScanChallenge) collected.add(c);
        }
      }
    } catch (e) {
      debugPrint('Failed to load registered objects: $e');
    }
    return RegisteredObjectRepository.deduplicateObjects(collected);
  }

  /// Shows available registered objects or lets the user scan a new one.
  /// Returns `(true, null)` to scan a new object, or `(false, picked)` to reuse
  /// an existing registered item.
  static Future<(bool, AlarmScanChallenge?)?> _showRegisteredObjectPicker(
    BuildContext context,
    List<AlarmScanChallenge> objects,
    RegisteredObjectRepository? registeredRepo,
  ) {
    final l10n = context.tr;
    return showAppAdaptiveDialog<(bool, AlarmScanChallenge?)>(
      context: context,
      title: Text(l10n.challengePickObjectTitle),
      description: Text(l10n.challengePickObjectDescription),
      contentBuilder: (_) => _RegisteredObjectPickerContent(
        initialObjects: objects,
        onDeleteObject: registeredRepo == null
            ? null
            : (obj) => registeredRepo.deleteObject(obj),
      ),
    );
  }

  /// Shows the challenge type picker as a centered dialog on wide screens
  /// (desktop/web) and a bottom sheet everywhere else.
  static Future<String?> _showChallengePicker(BuildContext context) {
    return showAppAdaptiveDialog<String>(
      context: context,
      contentBuilder: (_) => const _ChallengePickerContent(),
    );
  }
}

class _RegisteredObjectPickerContent extends StatefulWidget {
  const _RegisteredObjectPickerContent({
    required this.initialObjects,
    this.onDeleteObject,
  });

  final List<AlarmScanChallenge> initialObjects;
  final Future<void> Function(AlarmScanChallenge object)? onDeleteObject;

  @override
  State<_RegisteredObjectPickerContent> createState() =>
      _RegisteredObjectPickerContentState();
}

class _RegisteredObjectPickerContentState
    extends State<_RegisteredObjectPickerContent> {
  late List<AlarmScanChallenge> _objects;

  @override
  void initState() {
    super.initState();
    _objects = List.of(widget.initialObjects);
  }

  Future<void> _deleteObject(AlarmScanChallenge item) async {
    await widget.onDeleteObject?.call(item);
    if (!mounted) return;
    setState(() => _objects.removeWhere((o) => o.id == item.id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          ShadItem.outline(
            onPressed: () => Navigator.of(context).pop((true, null)),
            media: const ShadItemMedia.icon(child: Icon(LucideIcons.camera)),
            title: Text(l10n.challengeScanNewObject),
            description: Text(l10n.challengeScanNewObjectHint),
            actions: Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          if (_objects.isNotEmpty) ...[
            Text(
              l10n.challengeRegisteredObjectsLabel,
              style: theme.textTheme.small,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.border),
                borderRadius: theme.radius,
              ),
              child: ShadItemGroup(
                children: [
                  for (var i = 0; i < _objects.length; i++) ...[
                    if (i > 0) const ShadItemSeparator(),
                    _RegisteredObjectTile(
                      object: _objects[i],
                      onSelect: () =>
                          Navigator.of(context).pop((false, _objects[i])),
                      onDelete: widget.onDeleteObject != null
                          ? () => _deleteObject(_objects[i])
                          : null,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RegisteredObjectTile extends StatelessWidget {
  const _RegisteredObjectTile({
    required this.object,
    required this.onSelect,
    this.onDelete,
  });

  final AlarmScanChallenge object;
  final VoidCallback onSelect;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    Widget thumbnail = const ShadItemMedia.icon(
      child: Icon(LucideIcons.scanLine),
    );
    final b64 = object.primaryReferenceImageBase64;
    if (b64.isNotEmpty) {
      try {
        final bytes = base64Decode(b64);
        thumbnail = ClipRRect(
          borderRadius: theme.radius,
          child: Image.memory(
            bytes,
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                const ShadItemMedia.icon(child: Icon(LucideIcons.scanLine)),
          ),
        );
      } catch (e) {
        debugPrint('Failed to decode object thumbnail: $e');
      }
    }

    final title = object.name.isNotEmpty
        ? object.name
        : object.detectedLabel ?? l10n.challengeScanObject;
    final details = [
      if (object.detectedLabel != null && object.detectedLabel!.isNotEmpty)
        object.detectedLabel!,
      if (object.shotCount > 0) l10n.scanShotsCount(object.shotCount),
    ].join(' • ');

    return ShadItem(
      onPressed: onSelect,
      media: thumbnail,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      description: details.isNotEmpty ? Text(details) : null,
      actions: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (onDelete != null)
            ShadIconButton.ghost(
              width: 32,
              height: 32,
              iconSize: 15,
              foregroundColor: theme.colorScheme.destructive,
              icon: const Icon(LucideIcons.trash2),
              onPressed: onDelete,
            ),
          Icon(
            LucideIcons.chevronRight,
            size: 16,
            color: theme.colorScheme.mutedForeground,
          ),
        ],
      ),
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
              child: Icon(LucideIcons.target, color: theme.colorScheme.primary),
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
          badge: null,
          onTap: () => Navigator.of(context).pop(AlarmMathChallenge.typeValue),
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
          detectedLabel,
        ),
      AlarmMathChallenge() => (
        LucideIcons.calculator,
        localizations.challengeMathTitle,
        localizations.challengeMathDescription,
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
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: theme.textTheme.muted.copyWith(fontSize: 10),
                    maxLines: 1,
                  ),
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
