import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

class AlarmLocalDataSource {
  AlarmLocalDataSource({this.boxName = defaultBoxName});

  static const defaultBoxName = 'alarms';

  final String boxName;
  Box<dynamic>? _box;

  Future<List<AlarmConfig>> getAll() async {
    final box = await _openBox();
    final alarms = <AlarmConfig>[];

    for (final value in box.values) {
      if (value is! Map) continue;
      try {
        alarms.add(AlarmConfig.fromJson(Map<String, Object?>.from(value)));
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }

    return alarms;
  }

  Future<AlarmConfig?> getByUID(String uID) async {
    final box = await _openBox();
    final value = box.get(uID);
    if (value is! Map) return null;

    try {
      return AlarmConfig.fromJson(Map<String, Object?>.from(value));
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> save(AlarmConfig alarm, {String? previousUID}) async {
    final box = await _openBox();
    final previous = previousUID;
    if (previous != null && previous != alarm.uID) {
      await box.delete(previous);
    }
    await box.put(alarm.uID, alarm.toJson());
  }

  Future<void> delete(String uID) async {
    final box = await _openBox();
    await box.delete(uID);
  }

  Future<void> deleteAll() async {
    final box = await _openBox();
    await box.clear();
  }

  Future<Box<dynamic>> _openBox() async {
    final box = _box;
    if (box != null && box.isOpen) return box;
    if (Hive.isBoxOpen(boxName)) {
      return _box = Hive.box<dynamic>(boxName);
    }
    return _box = await Hive.openBox<dynamic>(boxName);
  }
}
