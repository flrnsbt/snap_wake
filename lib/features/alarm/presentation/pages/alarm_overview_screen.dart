import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_display.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadAlert,
        ShadButton,
        ShadIconButton,
        ShadItem,
        ShadItemActions,
        ShadItemMedia,
        ShadSwitch,
        ShadTheme;

class AlarmOverviewScreen extends StatelessWidget {
  const AlarmOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);

    return MaxWidth(
      child: Scaffold(
        appBar: AppBar(
          title: Text(localizations?.alarmsTitle ?? 'Alarms'),
          actions: [
            Tooltip(
              message: localizations?.cameraTitle ?? 'Camera',
              child: ShadIconButton.ghost(
                icon: const Icon(LucideIcons.camera),
                onPressed: () => context.push('/camera'),
              ),
            ),
            Tooltip(
              message: localizations?.settingsTitle ?? 'Settings',
              child: ShadIconButton.ghost(
                icon: const Icon(LucideIcons.settings),
                onPressed: () => context.push('/settings'),
              ),
            ),
          ],
        ),
        floatingActionButton: BlocBuilder<AlarmOverviewBloc, AlarmOverviewState>(
          builder: (context, state) {
            // The empty state already has a prominent add button.
            if (state is AlarmOverviewLoaded && state.alarms.isEmpty) {
              return const SizedBox.shrink();
            }
            return ShadButton(
              onPressed: () => context.push('/alarms/new'),
              leading: const Icon(LucideIcons.plus),
              child: Text(localizations?.addAlarm ?? 'Add alarm'),
            );
          },
        ),
        body: BlocBuilder<AlarmOverviewBloc, AlarmOverviewState>(
          builder: (context, state) {
            return _AlarmOverviewBody(state: state);
          },
        ),
      ),
    );
  }
}

class _AlarmOverviewBody extends StatelessWidget {
  const _AlarmOverviewBody({required this.state});

  final AlarmOverviewState state;

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);

    return switch (state) {
      AlarmOverviewInitial() || AlarmOverviewLoading() => const Center(
        child: CircularProgressIndicator(),
      ),
      AlarmOverviewFailure(:final error) => _AlarmErrorState(
        message: _overviewErrorMessage(localizations, error),
        onRetry: () => context.read<AlarmOverviewBloc>().add(
          const AlarmOverviewRefreshRequested(),
        ),
      ),
      AlarmOverviewLoaded(:final alarms, :final error) =>
        alarms.isEmpty
            ? _AlarmEmptyState(localizations: localizations)
            : Column(
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: ShadAlert.destructive(
                        icon: const Icon(LucideIcons.circleAlert),
                        title: Text(
                          _overviewErrorMessage(localizations, error),
                        ),
                      ),
                    ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: alarms.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final alarm = alarms[index];
                        return _AlarmTile(
                          alarm: alarm,
                          onEdit: () => context.push(
                            '/alarms/${alarm.uID}',
                            extra: alarm,
                          ),
                          onToggle: (isEnabled) {
                            context.read<AlarmOverviewBloc>().add(
                              AlarmOverviewAlarmToggled(
                                alarm: alarm,
                                isEnabled: isEnabled,
                              ),
                            );
                          },
                          onDelete: () => _deleteAlarm(context, alarm),
                        );
                      },
                    ),
                  ),
                ],
              ),
      _ => const SizedBox.shrink(),
    };
  }
}

class _AlarmTile extends StatelessWidget {
  const _AlarmTile({
    required this.alarm,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final AlarmConfig alarm;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final localizations = AppLocalizations.of(context);
    final label = alarm.label.trim();
    final repeat = formatAlarmRepeat(context, alarm);

    String? countdown;
    if (alarm.isEnabled) {
      final occurrence = nextAlarmOccurrence(alarm);
      if (occurrence != null) {
        final formatted = formatAlarmCountdown(
          occurrence.difference(DateTime.now()),
        );
        if (formatted.isNotEmpty) {
          countdown =
              localizations?.alarmCountdownIn(formatted) ?? 'in $formatted';
        }
      }
    }

    final description = [
      if (label.isNotEmpty) label,
      repeat,
      ?countdown,
    ].join(' • ');

    return ShadItem.outline(
      onPressed: onEdit,
      media: ShadItemMedia.icon(
        child: Icon(
          alarm.isEnabled ? LucideIcons.alarmClock : LucideIcons.alarmClockOff,
        ),
      ),
      title: Text(
        formatAlarmTime(context, alarm),
        style: theme.textTheme.h3.copyWith(
          color: alarm.isEnabled
              ? theme.colorScheme.foreground
              : theme.colorScheme.muted,
        ),
      ),
      description: Text(description),
      actions: ShadItemActions(
        children: [
          ShadSwitch(value: alarm.isEnabled, onChanged: onToggle),
          ShadIconButton.ghost(
            icon: const Icon(LucideIcons.trash2),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _AlarmEmptyState extends StatelessWidget {
  const _AlarmEmptyState({required this.localizations});

  final AppLocalizations? localizations;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.alarmClock,
              size: 48,
              color: theme.colorScheme.muted,
            ),
            const SizedBox(height: 16),
            Text(
              localizations?.noAlarmsTitle ?? 'No alarms yet',
              style: theme.textTheme.h4,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              localizations?.noAlarmsDescription ??
                  'Create your first alarm to get started.',
              style: theme.textTheme.muted,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ShadButton(
              onPressed: () => context.push('/alarms/new'),
              leading: const Icon(LucideIcons.plus),
              child: Text(localizations?.addAlarm ?? 'Add alarm'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlarmErrorState extends StatelessWidget {
  const _AlarmErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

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
              onPressed: onRetry,
              child: Text(localizations?.retry ?? 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _deleteAlarm(BuildContext context, AlarmConfig alarm) async {
  if (!await confirmAlarmDeletion(context) || !context.mounted) return;

  context.read<AlarmOverviewBloc>().add(AlarmOverviewAlarmDeleted(alarm.uID));
}

String _overviewErrorMessage(
  AppLocalizations? localizations,
  AlarmOverviewError error,
) {
  return switch (error) {
    AlarmOverviewError.load =>
      localizations?.alarmLoadFailed ?? 'Could not load alarms.',
    AlarmOverviewError.save =>
      localizations?.alarmSaveFailed ?? 'Could not save the alarm.',
    AlarmOverviewError.delete =>
      localizations?.alarmDeleteFailed ?? 'Could not delete the alarm.',
  };
}
