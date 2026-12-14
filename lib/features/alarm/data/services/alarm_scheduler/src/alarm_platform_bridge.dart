import 'dart:async';

import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart' show EventChannel;

abstract final class AlarmBridgeChannels {
  static const alarmMethodChannel = 'top.floriansabate.snapwake/alarm';
  static const alarmEventChannel = 'top.floriansabate.snapwake/alarm_events';
}

enum AlarmBridgeEventType {
  fired('fired'),
  ringing('ringing'),
  stopped('stopped'),
  notificationOpened('notification_opened');

  const AlarmBridgeEventType(this.wireValue);

  final String wireValue;

  static AlarmBridgeEventType? fromWire(String? raw) {
    for (final value in values) {
      if (value.wireValue == raw) return value;
    }
    return null;
  }
}

/// Event emitted from Android/iOS native alarm layers over [EventChannel].
class AlarmBridgeEvent extends Equatable {
  const AlarmBridgeEvent({
    required this.type,
    required this.alarmId,
    this.challengeType,
    this.targetObjectId,
    this.soundId,
    this.triggerAtMillis,
    this.isRinging = false,
  });

  final AlarmBridgeEventType type;
  final String alarmId;
  final String? challengeType;
  final String? targetObjectId;
  final String? soundId;
  final int? triggerAtMillis;
  final bool isRinging;

  static AlarmBridgeEvent? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final type = AlarmBridgeEventType.fromWire(raw['type'] as String?);
    final alarmId = raw['alarmId'] as String?;
    if (type == null || alarmId == null || alarmId.isEmpty) {
      return null;
    }
    final triggerRaw = raw['triggerAtMillis'];
    return AlarmBridgeEvent(
      type: type,
      alarmId: alarmId,
      challengeType: raw['challengeType'] as String?,
      targetObjectId: raw['targetObjectId'] as String?,
      soundId: raw['soundId'] as String?,
      triggerAtMillis: triggerRaw is num ? triggerRaw.toInt() : null,
      isRinging: raw['isRinging'] == true,
    );
  }

  ActiveRingingAlarm toActiveRingingAlarm() => ActiveRingingAlarm(
    alarmId: alarmId,
    challengeType: challengeType,
    targetObjectId: targetObjectId,
    soundId: soundId,
    triggerAtMillis: triggerAtMillis,
  );

  @override
  List<Object?> get props => [
    type,
    alarmId,
    challengeType,
    targetObjectId,
    soundId,
    triggerAtMillis,
    isRinging,
  ];
}

/// Snapshot of an alarm that is currently ringing (or waiting for challenge
/// completion) in native storage.
class ActiveRingingAlarm extends Equatable {
  const ActiveRingingAlarm({
    required this.alarmId,
    this.challengeType,
    this.targetObjectId,
    this.soundId,
    this.triggerAtMillis,
  });

  final String alarmId;
  final String? challengeType;
  final String? targetObjectId;
  final String? soundId;
  final int? triggerAtMillis;

  bool get requiresScanChallenge =>
      challengeType == AlarmScanChallenge.typeValue;

  static ActiveRingingAlarm? fromMap(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final alarmId = raw['alarmId'] as String?;
    if (alarmId == null || alarmId.isEmpty) return null;
    final triggerRaw = raw['triggerAtMillis'];
    return ActiveRingingAlarm(
      alarmId: alarmId,
      challengeType: raw['challengeType'] as String?,
      targetObjectId: raw['targetObjectId'] as String?,
      soundId: raw['soundId'] as String?,
      triggerAtMillis: triggerRaw is num ? triggerRaw.toInt() : null,
    );
  }

  @override
  List<Object?> get props => [
    alarmId,
    challengeType,
    targetObjectId,
    soundId,
    triggerAtMillis,
  ];
}

/// Contract for low-level native alarm scheduling, ringing audio, and events.
abstract interface class AlarmScheduler {
  Stream<AlarmBridgeEvent> get events;
  Future<bool> scheduleAlarm(AlarmConfig alarm);
  Future<bool> cancelAlarm(String alarmId);
  Future<void> syncAllAlarms(List<AlarmConfig> alarms);
  Future<bool> startRingingAudio({required String alarmId, String? soundId});
  Future<bool> stopRingingAudio({required String alarmId});
  Future<bool> completeAlarmChallenge({required String alarmId});
  Future<ActiveRingingAlarm?> getActiveRingingAlarm();
}

/// Computes the next local trigger [DateTime] for [alarm].
DateTime computeNextTrigger(AlarmConfig alarm, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final todayCandidate = DateTime(
    reference.year,
    reference.month,
    reference.day,
    alarm.hour,
    alarm.minute,
  );

  if (alarm.repeatDays.isEmpty) {
    if (todayCandidate.isAfter(reference)) {
      return todayCandidate;
    }
    return todayCandidate.add(const Duration(days: 1));
  }

  final allowedWeekdays = alarm.repeatDays.toSet();
  for (var offset = 0; offset <= 7; offset++) {
    final candidate = DateTime(
      reference.year,
      reference.month,
      reference.day + offset,
      alarm.hour,
      alarm.minute,
    );
    if (allowedWeekdays.contains(candidate.weekday) &&
        candidate.isAfter(reference)) {
      return candidate;
    }
  }

  return todayCandidate.add(const Duration(days: 1));
}
