import 'package:ai_alarm/features/alarm/data/datasources/alarm_local_data_source.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/ringtone_repository.dart';
import 'package:flutter/foundation.dart';

class AlarmRepositoryImpl implements AlarmRepository {
  AlarmRepositoryImpl(
    this._dataSource,
    this._ringtoneRepository, {
    this.scheduler,
  });

  final AlarmLocalDataSource _dataSource;
  final AlarmScheduler? scheduler;
  final RingtoneRepositoryImpl _ringtoneRepository;

  @override
  Future<List<AlarmConfig>> getAlarms() async {
    final alarms = await _dataSource.getAll();
    alarms.sort(_compareAlarms);
    return alarms;
  }

  @override
  Future<AlarmConfig?> getAlarm(String alarmUID) {
    return _dataSource.getByUID(alarmUID);
  }

  @override
  Future<AlarmConfig> saveAlarm(
    AlarmConfig alarm, {
    String? previousUID,
  }) async {
    if (alarm.ringtoneId != null && !kIsWeb)  {
      await _ringtoneRepository.ensureDownloaded(alarm.ringtoneId!);
    }
    await _dataSource.save(alarm, previousUID: previousUID);
    final scheduler = this.scheduler;
    if (scheduler != null) {
      if (previousUID != null && previousUID != alarm.uID) {
        await scheduler.cancelAlarm(previousUID);
      }
      if (alarm.isEnabled) {
        await scheduler.scheduleAlarm(alarm);
      } else {
        await scheduler.cancelAlarm(alarm.uID);
      }
    }
    return alarm;
  }

  @override
  Future<void> deleteAlarm(String alarmUID) async {
    await _dataSource.delete(alarmUID);
    await scheduler?.cancelAlarm(alarmUID);
  }

  @override
  Future<void> deleteAllAlarms() async {
    final scheduler = this.scheduler;
    if (scheduler != null) {
      final alarms = await _dataSource.getAll();
      for (final alarm in alarms) {
        await scheduler.cancelAlarm(alarm.uID);
      }
    }
    await _dataSource.deleteAll();
  }

  static int _compareAlarms(AlarmConfig first, AlarmConfig second) {
    final hourComparison = first.hour.compareTo(second.hour);
    if (hourComparison != 0) return hourComparison;

    final minuteComparison = first.minute.compareTo(second.minute);
    if (minuteComparison != 0) return minuteComparison;

    final labelComparison = first.label.toLowerCase().compareTo(
      second.label.toLowerCase(),
    );
    if (labelComparison != 0) return labelComparison;

    return first.uID.compareTo(second.uID);
  }
}
