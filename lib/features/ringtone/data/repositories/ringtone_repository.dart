import 'dart:typed_data';

import 'package:ai_alarm/features/ringtone/data/datasources/ringtone_local_data_source.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:flutter/services.dart' show rootBundle;

class RingtoneRepositoryImpl implements RingtoneRepository {
  RingtoneRepositoryImpl(this._dataSource);

  final RingtoneLocalDataSource _dataSource;

  /// Bundled ringtones shipped with the app. The first one is the fallback
  /// default when the user hasn't picked one.
  static const List<Ringtone> builtinRingtones = [
    Ringtone(
      id: 'builtin_classic',
      name: 'Classic',
      assetPath: 'assets/ringtones/classic.wav',
    ),
    Ringtone(
      id: 'builtin_digital',
      name: 'Digital',
      assetPath: 'assets/ringtones/digital.wav',
    ),
    Ringtone(
      id: 'builtin_chime',
      name: 'Chime',
      assetPath: 'assets/ringtones/chime.wav',
    ),
  ];

  @override
  Future<List<Ringtone>> getRingtones() async {
    final custom = await _dataSource.getAll();
    return [
      ...builtinRingtones,
      for (final entry in custom)
        if (entry['id'] is String && entry['name'] is String)
          Ringtone(
            id: entry['id']! as String,
            name: entry['name']! as String,
            isCustom: true,
            trimStartMs: entry['trimStartMs'] is int
                ? entry['trimStartMs']! as int
                : null,
            trimEndMs: entry['trimEndMs'] is int
                ? entry['trimEndMs']! as int
                : null,
          ),
    ];
  }

  @override
  Future<String?> getDefaultRingtoneID() => _dataSource.getDefaultID();

  @override
  Future<Uint8List> audioBytes(Ringtone ringtone) async {
    final assetPath = ringtone.assetPath;
    if (assetPath != null) {
      final data = await rootBundle.load(assetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }

    final stored = await _dataSource.getByID(ringtone.id);
    final bytes = stored?['bytes'];
    if (bytes is Uint8List) return bytes;
    if (bytes is List<int>) return Uint8List.fromList(bytes);
    throw StateError('No audio stored for ringtone ${ringtone.id}');
  }

  @override
  Future<Ringtone> addCustomRingtone({
    required String name,
    required Uint8List bytes,
    int? trimStartMs,
    int? trimEndMs,
  }) async {
    final id =
        'custom_${DateTime.now().microsecondsSinceEpoch}_${bytes.length}';
    await _dataSource.save(id, {
      'id': id,
      'name': name,
      'bytes': bytes,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
    });
    return Ringtone(
      id: id,
      name: name,
      isCustom: true,
      trimStartMs: trimStartMs,
      trimEndMs: trimEndMs,
    );
  }

  @override
  Future<void> deleteRingtone(String id) async {
    await _dataSource.delete(id);
    if (await _dataSource.getDefaultID() == id) {
      await _dataSource.setDefaultID(null);
    }
  }

  @override
  Future<void> setDefaultRingtone(String? id) {
    return _dataSource.setDefaultID(id);
  }
}
