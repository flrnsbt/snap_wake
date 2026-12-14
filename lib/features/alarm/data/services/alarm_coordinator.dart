import 'dart:async';

import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:flutter/widgets.dart';

/// Coordinates native alarm events, startup/resume recovery of an active
/// ringing alarm, and completion updates (one-shot disable vs repeat
/// re-schedule).
class AlarmCoordinator with WidgetsBindingObserver {
  AlarmCoordinator({
    required this._scheduler,
    required this._alarmRepository,
    required this._onAlarmActivated,
    this._onAlarmStopped,
  });

  final AlarmScheduler _scheduler;
  final AlarmRepository _alarmRepository;
  final void Function(ActiveRingingAlarm alarm) _onAlarmActivated;
  final void Function(String alarmId)? _onAlarmStopped;

  StreamSubscription<AlarmBridgeEvent>? _subscription;
  String? _activeRouteAlarmId;
  bool _initialized = false;

  /// Subscribes to native events, observes app resume transitions, and checks
  /// whether an alarm is already actively ringing.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    WidgetsBinding.instance.addObserver(this);
    _subscription = _scheduler.events.listen(_handleEvent);

    await checkActiveRingingAlarm();
  }

  /// Queries native storage for an active ringing alarm and opens the ringing /
  /// scan challenge screen if present.
  Future<ActiveRingingAlarm?> checkActiveRingingAlarm() async {
    final active = await _scheduler.getActiveRingingAlarm();
    if (active != null) {
      _notifyActivated(active);
    }
    return active;
  }

  /// Marks an alarm challenge (or simple dismiss) as completed, stopping native
  /// ringing/notifications and disabling one-shot alarms.
  Future<void> completeAlarm(String alarmId) async {
    _activeRouteAlarmId = null;
    await _scheduler.completeAlarmChallenge(alarmId: alarmId);
    await _scheduler.stopRingingAudio(alarmId: alarmId);

    final alarm = await _alarmRepository.getAlarm(alarmId);
    if (alarm == null) return;

    if (alarm.repeatDays.isEmpty) {
      await _alarmRepository.saveAlarm(alarm.copyWith(isEnabled: false));
    } else if (alarm.isEnabled) {
      await _scheduler.scheduleAlarm(alarm);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(checkActiveRingingAlarm());
    }
  }

  void _handleEvent(AlarmBridgeEvent event) {
    switch (event.type) {
      case AlarmBridgeEventType.fired:
      case AlarmBridgeEventType.ringing:
      case AlarmBridgeEventType.notificationOpened:
        _notifyActivated(event.toActiveRingingAlarm());
      case AlarmBridgeEventType.stopped:
        if (_activeRouteAlarmId == event.alarmId) {
          _activeRouteAlarmId = null;
        }
        _onAlarmStopped?.call(event.alarmId);
    }
  }

  void _notifyActivated(ActiveRingingAlarm active) {
    if (_activeRouteAlarmId == active.alarmId) return;
    _activeRouteAlarmId = active.alarmId;
    _onAlarmActivated(active);
  }

  Future<void> dispose() async {
    if (_initialized) {
      WidgetsBinding.instance.removeObserver(this);
      await _subscription?.cancel();
      _subscription = null;
      _initialized = false;
    }
  }
}
