import 'package:hive_ce_flutter/hive_ce_flutter.dart';

class StorageService {
  StorageService(this._box);

  static const _boxName = 'local_preferences';

  final Box<dynamic> _box;

  static Future<StorageService> initialize({
    Future<void> Function()? onFreshStorage,
  }) async {
    await Hive.initFlutter();
    if (onFreshStorage != null && !(await Hive.boxExists(_boxName))) {
      await onFreshStorage();
    }
    final box = await Hive.openBox<dynamic>(_boxName);
    return StorageService(box);
  }

  T? getValue<T>(String key) {
    final value = _box.get(key);
    return value is T ? value : null;
  }

  Future<void> setValue(String key, Object? value) async {
    await _box.put(key, value);
  }

  Future<void> removeValue(String key) async {
    await _box.delete(key);
  }
}
