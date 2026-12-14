import 'dart:async';

import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';

/// In-memory scheduler for the web demo. The host supplies tab visibility and
/// playback so the timer can run only while the tab is visible.
class WebForegroundAlarmScheduler implements AlarmScheduler {
  WebForegroundAlarmScheduler({
    required this._play,
    required this._stop,
    required this._isVisible,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Future<void> Function(AlarmConfig) _play;
  final void Function() _stop;
  final bool Function() _isVisible;
  final DateTime Function() _now;
  final _events = StreamController<AlarmBridgeEvent>.broadcast();
  final _scheduled = <String, ({AlarmConfig alarm, DateTime at})>{};

  Timer? _timer;
  AlarmBridgeEvent? _activeEvent;
  AlarmConfig? _activeAlarm;
  String? _ringingRouteId;
  bool _wantsAudio = false;

  @override
  Stream<AlarmBridgeEvent> get events => _events.stream;

  @override
  Future<bool> scheduleAlarm(AlarmConfig alarm) async {
    if (!alarm.isEnabled) return cancelAlarm(alarm.uID);
    _schedule(alarm, _now());
    _armTimer();
    return true;
  }

  @override
  Future<bool> cancelAlarm(String alarmId) async {
    _scheduled.remove(alarmId);
    _armTimer();
    return true;
  }

  @override
  Future<void> syncAllAlarms(List<AlarmConfig> alarms) async {
    _scheduled.clear();
    final now = _now();
    for (final alarm in alarms) {
      if (alarm.isEnabled) _schedule(alarm, now);
    }
    _armTimer();
  }

  void _schedule(AlarmConfig alarm, DateTime now) {
    _scheduled[alarm.uID] = (
      alarm: alarm,
      at: computeNextTrigger(alarm, now: now),
    );
  }

  void visibilityChanged() {
    if (_isVisible()) {
      final now = _now();
      // Occurrences elapsed while away are skipped. A challenge already in
      // progress stays open and can resume its sound when the tab is visible.
      _scheduled.updateAll(
        (_, entry) => entry.at.isAfter(now)
            ? entry
            : (
                alarm: entry.alarm,
                at: computeNextTrigger(entry.alarm, now: now),
              ),
      );
      final active = _activeAlarm;
      if (_wantsAudio && active != null) unawaited(_play(active));
    } else {
      _stop();
    }
    _armTimer();
  }

  void _armTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_isVisible() || _ringingRouteId != null) return;

    ({AlarmConfig alarm, DateTime at})? earliest;
    for (final entry in _scheduled.values) {
      if (earliest == null || entry.at.isBefore(earliest.at)) earliest = entry;
    }
    final next = earliest;
    if (next != null) {
      _timer = Timer(
        next.at.difference(_now()),
        () => _fire(next.alarm, next.at),
      );
    }
  }

  void _fire(AlarmConfig alarm, DateTime at) {
    if (!_isVisible()) return;
    final now = _now();
    if (now.isBefore(at)) {
      _armTimer();
      return;
    }
    _schedule(alarm, now);
    final firstChallenge = alarm.challenges.firstOrNull;
    final event = AlarmBridgeEvent(
      type: AlarmBridgeEventType.fired,
      alarmId: alarm.uID,
      triggerAtMillis: at.millisecondsSinceEpoch,
      challengeType: firstChallenge?.type,
      targetObjectId: firstChallenge is AlarmScanChallenge
          ? firstChallenge.id
          : null,
      soundId: alarm.ringtoneId,
      isRinging: true,
    );
    _activeAlarm = alarm;
    _activeEvent = event;
    _ringingRouteId = alarm.uID;
    _events.add(event);
  }

  bool isRinging(String alarmId) => _activeAlarm?.uID == alarmId;

  @override
  Future<ActiveRingingAlarm?> getActiveRingingAlarm() async =>
      _isVisible() ? _activeEvent?.toActiveRingingAlarm() : null;

  @override
  Future<bool> startRingingAudio({
    required String alarmId,
    String? soundId,
  }) async {
    final alarm = _activeAlarm;
    if (alarm == null || alarm.uID != alarmId) return false;
    if (!_wantsAudio) {
      _wantsAudio = true;
      if (_isVisible()) unawaited(_play(alarm));
    }
    return true;
  }

  @override
  Future<bool> stopRingingAudio({required String alarmId}) async {
    if (_ringingRouteId != alarmId) return false;
    _wantsAudio = false;
    _stop();
    return true;
  }

  @override
  Future<bool> completeAlarmChallenge({required String alarmId}) async {
    return _finish(alarmId);
  }

  bool _finish(String alarmId) {
    if (!isRinging(alarmId)) return false;
    _wantsAudio = false;
    _stop();
    _activeAlarm = null;
    _activeEvent = null;
    _events.add(
      AlarmBridgeEvent(type: AlarmBridgeEventType.stopped, alarmId: alarmId),
    );
    return true;
  }

  /// Wait until the current ringing route exits before presenting another alarm.
  void leaveRingingRoute(String alarmId) {
    if (_ringingRouteId != alarmId) return;
    _finish(alarmId);
    _ringingRouteId = null;
    _armTimer();
  }

  Future<void> dispose() {
    _timer?.cancel();
    _stop();
    return _events.close();
  }
}
