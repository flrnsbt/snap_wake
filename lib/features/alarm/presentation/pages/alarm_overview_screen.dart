import 'dart:async';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/permissions_monitor.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_display.dart';
import 'package:flutter/foundation.dart';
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
    final localizations = context.tr;

    return MaxWidth(
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          actions: [
            if (kDebugMode)
              Tooltip(
                message: localizations.cameraTitle,
                child: ShadIconButton.ghost(
                  icon: const Icon(LucideIcons.camera),
                  onPressed: () => context.push('/camera'),
                ),
              ),
            Tooltip(
              message: localizations.settingsTitle,
              child: ShadIconButton.ghost(
                icon: const Icon(LucideIcons.settings),
                onPressed: () => context.push('/settings'),
              ),
            ),
          ],
        ),
        floatingActionButton:
            BlocSelector<AlarmOverviewBloc, AlarmOverviewState, bool>(
              selector: (state) =>
                  state is AlarmOverviewLoaded && state.alarms.isEmpty,
              builder: (context, isEmpty) {
                // The empty state already has a prominent add button.
                if (isEmpty) {
                  return const SizedBox.shrink();
                }
                return ShadButton(
                  onPressed: () => context.push('/alarms/new'),
                  leading: const Icon(LucideIcons.plus),
                  child: Text(localizations.addAlarm),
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
    final localizations = context.tr;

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
            : ListView(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top,
                  bottom: 16,
                ),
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
                  ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: alarms.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final alarm = alarms[index];
                      return _AlarmTile(
                        alarm: alarm,
                        onEdit: () =>
                            context.push('/alarms/${alarm.uID}', extra: alarm),
                        onToggle: (isEnabled) =>
                            _toggleAlarm(context, alarm, isEnabled),
                        onDelete: () => _deleteAlarm(context, alarm),
                      );
                    },
                  ),
                ],
              ),
      _ => const SizedBox.shrink(),
    };
  }
}

class _AlarmTile extends StatefulWidget {
  const _AlarmTile({
    required this.alarm,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final AlarmConfig alarm;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final Future<void> Function() onDelete;

  @override
  State<_AlarmTile> createState() => _AlarmTileState();
}

class _AlarmTileState extends State<_AlarmTile> {
  Timer? _countdownTicker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(_AlarmTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.alarm != widget.alarm) _syncTicker();
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    super.dispose();
  }

  /// Rebuilds once per second while the alarm is enabled so the countdown
  /// stays live — seconds precision matters in the final minute.
  void _syncTicker() {
    final shouldTick =
        widget.alarm.isEnabled && nextAlarmOccurrence(widget.alarm) != null;
    if (shouldTick && _countdownTicker == null) {
      _countdownTicker = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else if (!shouldTick) {
      _countdownTicker?.cancel();
      _countdownTicker = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final alarm = widget.alarm;
    final onEdit = widget.onEdit;
    final onToggle = widget.onToggle;
    final onDelete = widget.onDelete;
    final theme = ShadTheme.of(context);
    final localizations = context.tr;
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
          countdown = localizations.alarmCountdownIn(formatted);
        }
      }
    }

    final description = [
      if (label.isNotEmpty) label,
      repeat,
      ?countdown,
    ].join(' • ');

    return Dismissible(
      key: ValueKey('alarm_${alarm.uID}'),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.3,
        DismissDirection.endToStart: 0.3,
      },
      // Swipes only trigger actions — the tile always snaps back and list
      // changes come from the bloc so a cancelled delete restores cleanly.
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onEdit();
        } else {
          await onDelete();
        }
        return false;
      },
      onDismissed: (_) {},
      background: _SwipeActionBackground(
        icon: LucideIcons.pencil,
        color: theme.colorScheme.primary,
        iconColor: theme.colorScheme.primaryForeground,
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: _SwipeActionBackground(
        icon: LucideIcons.trash2,
        color: theme.colorScheme.destructive,
        iconColor: theme.colorScheme.destructiveForeground,
        alignment: Alignment.centerRight,
      ),
      child: ShadItem.outline(
        onPressed: onEdit,
        media: ShadItemMedia.icon(
          child: Icon(
            alarm.isEnabled
                ? LucideIcons.alarmClock
                : LucideIcons.alarmClockOff,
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
              onPressed: () => onDelete(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwipeActionBackground extends StatelessWidget {
  const _SwipeActionBackground({
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.alignment,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ClipRRect(
      borderRadius: theme.radius,
      child: Container(
        color: color,
        alignment: alignment,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Icon(icon, color: iconColor, size: 22),
      ),
    );
  }
}

class _AlarmEmptyState extends StatelessWidget {
  const _AlarmEmptyState({required this.localizations});

  final AppLocalizations localizations;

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
              localizations.noAlarmsTitle,
              style: theme.textTheme.h4,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              localizations.noAlarmsDescription,
              style: theme.textTheme.muted,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ShadButton(
              onPressed: () => context.push('/alarms/new'),
              leading: const Icon(LucideIcons.plus),
              child: Text(localizations.addAlarm),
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
              onPressed: onRetry,
              child: Text(localizations.retry),
            ),
          ],
        ),
      ),
    );
  }
}

/// Verifies the OS permissions needed for the alarm to actually fire before
/// enabling it; prompts the user to fix them when missing.
Future<void> _toggleAlarm(
  BuildContext context,
  AlarmConfig alarm,
  bool isEnabled,
) async {
  if (isEnabled) {
    final allowed = await ensureAlarmSchedulingPermissions(
      context,
      permissionService: context.read<PermissionService>(),
      alarm: alarm.copyWith(isEnabled: true),
    );
    if (!context.mounted) return;
    if (!allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr.alarmRequiresPermissions)),
      );
      return;
    }
  }
  if (!context.mounted) return;
  context.read<AlarmOverviewBloc>().add(
    AlarmOverviewAlarmToggled(alarm: alarm, isEnabled: isEnabled),
  );
}

Future<void> _deleteAlarm(BuildContext context, AlarmConfig alarm) async {
  if (!await confirmAlarmDeletion(context) || !context.mounted) return;

  context.read<AlarmOverviewBloc>().add(AlarmOverviewAlarmDeleted(alarm.uID));
}

String _overviewErrorMessage(
  AppLocalizations localizations,
  AlarmOverviewError error,
) {
  return switch (error) {
    AlarmOverviewError.load => localizations.alarmLoadFailed,
    AlarmOverviewError.save => localizations.alarmSaveFailed,
    AlarmOverviewError.delete => localizations.alarmDeleteFailed,
  };
}
