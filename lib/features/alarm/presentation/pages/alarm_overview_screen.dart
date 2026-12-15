import 'dart:async';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/permissions_monitor.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_display.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadAlert,
        ShadBorder,
        ShadButton,
        ShadDecoration,
        ShadIconButton,
        ShadItem,
        ShadSwitch,
        ShadSonner,
        ShadTheme,
        ShadToast;

class AlarmOverviewScreen extends StatelessWidget {
  const AlarmOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return MaxWidth(
      child: ShadScaffold(
        appBar: ShadAppBar(
          automaticallyImplyLeading: false,
          actions: [
            ShadIconButton.ghost(
              icon: const Icon(LucideIcons.settings),
              onPressed: () => context.push('/settings'),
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
        body: Column(
          children: [
            if (kIsWeb)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: ShadAlert(
                  icon: const Icon(LucideIcons.info),
                  title: Text(localizations.webAlarmDemoTitle),
                  description: Text(localizations.webAlarmDemoDescription),
                ),
              ),
            Expanded(
              child: BlocBuilder<AlarmOverviewBloc, AlarmOverviewState>(
                builder: (context, state) => _AlarmOverviewBody(state: state),
              ),
            ),
          ],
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

    Widget bottomPadding(Widget child) {
      if (!kIsWeb) {
        return Padding(
          padding: EdgeInsets.only(bottom: kToolbarHeight),
          child: child,
        );
      }
      return child;
    }

    return switch (state) {
      AlarmOverviewInitial() || AlarmOverviewLoading() => bottomPadding(
        const Center(child: CircularProgressIndicator()),
      ),
      AlarmOverviewFailure(:final error) => bottomPadding(
        _AlarmErrorState(
          message: _overviewErrorMessage(localizations, error),
          onRetry: () => context.read<AlarmOverviewBloc>().add(
            const AlarmOverviewRefreshRequested(),
          ),
        ),
      ),
      AlarmOverviewLoaded(:final alarms, :final error) =>
        alarms.isEmpty
            ? bottomPadding(_AlarmEmptyState(localizations: localizations))
            : _AlarmList(alarms: alarms, error: error),
      _ => const SizedBox.shrink(),
    };
  }
}

class _AlarmList extends StatefulWidget {
  const _AlarmList({required this.alarms, this.error});

  final List<AlarmConfig> alarms;
  final AlarmOverviewError? error;

  @override
  State<_AlarmList> createState() => _AlarmListState();
}

class _AlarmListState extends State<_AlarmList> {
  Timer? _countdownTicker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(_AlarmList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.alarms != widget.alarms) _syncTicker();
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    super.dispose();
  }

  void _syncTicker() {
    if (widget.alarms.any((alarm) => alarm.isEnabled)) {
      _countdownTicker ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _countdownTicker?.cancel();
      _countdownTicker = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final localizations = context.tr;
    final now = DateTime.now();
    final occurrences = <String, DateTime>{};
    AlarmConfig? nextAlarm;
    DateTime? nextOccurrence;
    for (final alarm in widget.alarms) {
      if (!alarm.isEnabled) continue;
      final occurrence = nextAlarmOccurrence(alarm, now: now);
      if (occurrence == null) continue;
      occurrences[alarm.uID] = occurrence;

      if (nextOccurrence == null || occurrence.isBefore(nextOccurrence)) {
        nextAlarm = alarm;
        nextOccurrence = occurrence;
      }
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverList.list(
            children: [
              if (widget.error case final error?) ...[
                ShadAlert.destructive(
                  icon: const Icon(LucideIcons.circleAlert),
                  title: Text(_overviewErrorMessage(localizations, error)),
                ),
                const SizedBox(height: 12),
              ],
              if (nextAlarm != null && nextOccurrence != null) ...[
                _NextAlarmCard(
                  alarm: nextAlarm,
                  occurrence: nextOccurrence,
                  remaining: nextOccurrence.difference(now),
                ),
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  child: Text(
                    localizations.allAlarmsTitle,
                    style: theme.textTheme.h4,
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            72 + MediaQuery.paddingOf(context).bottom,
          ),
          sliver: SliverList.separated(
            itemCount: widget.alarms.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final alarm = widget.alarms[index];
              return _AlarmTile(
                key: ValueKey(alarm.uID),
                alarm: alarm,
                remaining: occurrences[alarm.uID]?.difference(now),
                onEdit: () =>
                    context.push('/alarms/${alarm.uID}', extra: alarm),
                onToggle: (isEnabled) =>
                    _toggleAlarm(context, alarm, isEnabled),
                onDelete: () => _deleteAlarm(context, alarm),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _NextAlarmCard extends StatelessWidget {
  const _NextAlarmCard({
    required this.alarm,
    required this.occurrence,
    required this.remaining,
  });

  final AlarmConfig alarm;
  final DateTime occurrence;
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final localizations = context.tr;
    final materialLocalizations = MaterialLocalizations.of(context);
    final time = materialLocalizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(occurrence),
      alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat,
    );
    final date = materialLocalizations.formatMediumDate(occurrence);
    final label = alarm.label.trim();
    const foreground = Color(0xFFFFFFFF);
    const secondary = Color(0xFFE9E1FF);

    return Container(
      height: 144,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: theme.radius + BorderRadius.circular(8),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF22183E), Color(0xFF5834A3)],
        ),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.alarmClock, color: secondary, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      localizations.nextAlarmTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.small.copyWith(color: secondary),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    color: const Color(0x26FFFFFF),
                  ),
                  child: Text(
                    localizations.alarmCountdownIn(
                      formatAlarmCountdown(remaining),
                    ),
                    style: theme.textTheme.small.copyWith(color: foreground),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              time,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.h1.copyWith(
                color: foreground,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label.isEmpty ? date : '$date • $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.small.copyWith(color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlarmTile extends StatelessWidget {
  const _AlarmTile({
    super.key,
    required this.alarm,
    required this.remaining,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  static const double height = 100;
  static const double borderWidth = 1;

  final AlarmConfig alarm;
  final Duration? remaining;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final localizations = context.tr;
    final colors = theme.colorScheme;
    final label = alarm.label.trim();
    final description = [
      formatAlarmRepeat(context, alarm),
      if (remaining case final duration?)
        localizations.alarmCountdownIn(formatAlarmCountdown(duration)),
    ].join(' • ');
    final timeColor = alarm.isEnabled
        ? colors.foreground
        : colors.mutedForeground;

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
      child: SizedBox(
        height: height,
        child: ShadItem.outline(
          padding: EdgeInsets.zero,
          decoration: ShadDecoration(
            border: ShadBorder.all(width: borderWidth),
          ),
          onPressed: onEdit,
          header: SizedBox(
            height: height - 2 * borderWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.muted,
                      borderRadius: theme.radius,
                    ),
                    child: Icon(
                      alarm.isEnabled
                          ? LucideIcons.alarmClock
                          : LucideIcons.alarmClockOff,
                      size: 18,
                      color: timeColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatAlarmTime(context, alarm),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.h3.copyWith(
                              color: timeColor,
                            ),
                          ),
                          if (label.isNotEmpty)
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.small,
                            ),
                          Text(
                            description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.small.copyWith(
                              color: colors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ShadSwitch(value: alarm.isEnabled, onChanged: onToggle),
                  const SizedBox(width: 4),
                  ShadIconButton.ghost(
                    icon: const Icon(LucideIcons.trash2),
                    onPressed: () => onDelete(),
                  ),
                ],
              ),
            ),
          ),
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
              color: theme.colorScheme.primary,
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
      ShadSonner.of(context)
          .show(ShadToast(title: Text(context.tr.alarmRequiresPermissions)));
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
