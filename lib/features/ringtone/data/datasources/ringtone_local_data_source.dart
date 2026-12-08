
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// Persists user-added ringtones (raw audio bytes + name) in a Hive box.
/// Built-in ringtones are bundled assets and are not stored here.
class RingtoneLocalDataSource {
  RingtoneLocalDataSource({this.boxName = defaultBoxName});

  static const defaultBoxName = 'ringtones';
  static const _defaultKey = '__default__';

  final String boxName;
  Box<dynamic>? _box;

  Future<List<Map<String, Object?>>> getAll() async {
    final box = await _openBox();
    final ringtones = <Map<String, Object?>>[];

    for (final entry in box.toMap().entries) {
      final key = entry.key;
      final value = entry.value;
      if (key == _defaultKey || value is! Map) continue;
      try {
        ringtones.add(Map<String, Object?>.from(value));
      } on TypeError {
        continue;
      }
    }
    return ringtones;
  }

  Future<Map<String, Object?>?> getByID(String id) async {
    final box = await _openBox();
    final value = box.get(id);
    if (value is! Map) return null;
    return Map<String, Object?>.from(value);
  }

  Future<void> save(String id, Map<String, Object?> ringtone) async {
    final box = await _openBox();
    await box.put(id, ringtone);
  }

  Future<void> delete(String id) async {
    final box = await _openBox();
    await box.delete(id);
  }

  Future<String?> getDefaultID() async {
    final box = await _openBox();
    final value = box.get(_defaultKey);
    return value is String ? value : null;
  }

  Future<void> setDefaultID(String? id) async {
    final box = await _openBox();
    if (id == null) {
      await box.delete(_defaultKey);
    } else {
      await box.put(_defaultKey, id);
    }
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
