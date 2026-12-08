import 'package:ai_alarm/features/alarm/data/datasources/alarm_local_data_source.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';

class AlarmRepositoryImpl implements AlarmRepository {
  AlarmRepositoryImpl(this._dataSource);

  final AlarmLocalDataSource _dataSource;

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
    await _dataSource.save(alarm, previousUID: previousUID);
    return alarm;
  }

  @override
  Future<void> deleteAlarm(String alarmUID) {
    return _dataSource.delete(alarmUID);
  }

  @override
  Future<void> deleteAllAlarms() {
    return _dataSource.deleteAll();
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
