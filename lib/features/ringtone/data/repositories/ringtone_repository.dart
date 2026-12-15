import 'dart:async';
import 'dart:typed_data';

import 'package:ai_alarm/core/services/file_fetch_service/file_fetch_service.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/ringtone/data/datasources/ringtone_local_data_source.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:flutter/foundation.dart';

class RingtoneRepositoryImpl implements RingtoneRepository {
  RingtoneRepositoryImpl(this._dataSource, this._fileFetchService);

  final RingtoneLocalDataSource _dataSource;
  final FileFetchService _fileFetchService;

  /// Bundled ringtones ship as assets. [Ringtone.trimEndMs] keeps
  /// previews scoped to a short excerpt; native playback uses the full file.
  /// The first one is the fallback default when the user hasn't picked one.
  static const Map<String, Ringtone> builtinRingtones = {
    'builtin_miku_alarm': Ringtone(
      id: 'builtin_miku_alarm',
      name: 'Miku Alarm',
      ringtonePath: 'ringtones/miku_alarm',
      trimEndMs: 4000,
    ),
    'builtin_loud_alarm': Ringtone(
      id: 'builtin_loud_alarm',
      name: 'Loud Alarm',
      ringtonePath: 'ringtones/loud_alarm',
      trimEndMs: 4000,
    ),
    'builtin_aerosmith_alarm': Ringtone(
      id: 'builtin_aerosmith_alarm',
      name: 'Aerosmith Alarm',
      ringtonePath: 'ringtones/aerosmith_alarm',
      trimEndMs: 4000,
    ),
    'builtin_alarma': Ringtone(
      id: 'builtin_alarma',
      name: 'Alarma',
      ringtonePath: 'ringtones/alarma',
      trimEndMs: 4000,
    ),
    'builtin_bat_les_couilles': Ringtone(
      id: 'builtin_bat_les_couilles',
      name: 'Bat Les Couilles',
      ringtonePath: 'ringtones/bat_les_couilles',
      trimEndMs: 4000,
    ),
    'builtin_benny_hill': Ringtone(
      id: 'builtin_benny_hill',
      name: 'Benny Hill',
      ringtonePath: 'ringtones/benny_hill',
      trimEndMs: 4000,
    ),
    'builtin_bibbity_bobbity_boo': Ringtone(
      id: 'builtin_bibbity_bobbity_boo',
      name: 'Bibbity Bobbity Boo',
      ringtonePath: 'ringtones/bibbity_bobbity_boo',
      trimEndMs: 4000,
    ),
    'builtin_caesar_flickerman': Ringtone(
      id: 'builtin_caesar_flickerman',
      name: 'Caesar Flickerman',
      ringtonePath: 'ringtones/caesar_flickerman',
      trimEndMs: 4000,
    ),
    'builtin_car_alarm': Ringtone(
      id: 'builtin_car_alarm',
      name: 'Car Alarm',
      ringtonePath: 'ringtones/car_alarm',
      trimEndMs: 4000,
    ),
    'builtin_eminem_ringtone': Ringtone(
      id: 'builtin_eminem_ringtone',
      name: 'Eminem Ringtone',
      ringtonePath: 'ringtones/eminem_ringtone',
      trimEndMs: 4000,
    ),
    'builtin_fnaf_alarm': Ringtone(
      id: 'builtin_fnaf_alarm',
      name: 'Fnaf Alarm',
      ringtonePath: 'ringtones/fnaf_alarm',
      trimEndMs: 4000,
    ),
    'builtin_get_up_electro_alarm': Ringtone(
      id: 'builtin_get_up_electro_alarm',
      name: 'Get Up Electro Alarm',
      ringtonePath: 'ringtones/get_up_electro_alarm',
      trimEndMs: 4000,
    ),
    'builtin_get_your_ass_up_alarm': Ringtone(
      id: 'builtin_get_your_ass_up_alarm',
      name: 'Get Your Ass Up Alarm',
      ringtonePath: 'ringtones/get_your_ass_up_alarm',
      trimEndMs: 4000,
    ),
    'builtin_harry_potter_theme': Ringtone(
      id: 'builtin_harry_potter_theme',
      name: 'Harry Potter Theme',
      ringtonePath: 'ringtones/harry_potter_theme',
      trimEndMs: 4000,
    ),
    'builtin_hawaii_5_0': Ringtone(
      id: 'builtin_hawaii_5_0',
      name: 'Hawaii 5 0',
      ringtonePath: 'ringtones/hawaii_5_0',
      trimEndMs: 4000,
    ),
    'builtin_il_est_l_heure_pour_toi': Ringtone(
      id: 'builtin_il_est_l_heure_pour_toi',
      name: 'Il Est L Heure Pour Toi',
      ringtonePath: 'ringtones/il_est_l_heure_pour_toi',
      trimEndMs: 4000,
    ),
    'builtin_imperial_march': Ringtone(
      id: 'builtin_imperial_march',
      name: 'Imperial March',
      ringtonePath: 'ringtones/imperial_march',
      trimEndMs: 4000,
    ),
    'builtin_ip4_rooster_alarm': Ringtone(
      id: 'builtin_ip4_rooster_alarm',
      name: 'Ip4 Rooster Alarm',
      ringtonePath: 'ringtones/ip4_rooster_alarm',
      trimEndMs: 4000,
    ),
    'builtin_iphone_alarm': Ringtone(
      id: 'builtin_iphone_alarm',
      name: 'Iphone Alarm',
      ringtonePath: 'ringtones/iphone_alarm',
      trimEndMs: 4000,
    ),
    'builtin_james_bond_007_theme': Ringtone(
      id: 'builtin_james_bond_007_theme',
      name: 'James Bond 007 Theme',
      ringtonePath: 'ringtones/james_bond_007_theme',
      trimEndMs: 4000,
    ),
    'builtin_les_visiiteurs': Ringtone(
      id: 'builtin_les_visiuteurs',
      name: 'Les Visiiteurs',
      ringtonePath: 'ringtones/les_visiiteurs',
      trimEndMs: 4000,
    ),
    'builtin_let_it_snow': Ringtone(
      id: 'builtin_let_it_snow',
      name: 'Let It Snow',
      ringtonePath: 'ringtones/let_it_snow',
      trimEndMs: 4000,
    ),
    'builtin_leve_toi_gros_connard': Ringtone(
      id: 'builtin_leve_toi_gros_connard',
      name: 'Leve Toi Gros Connard',
      ringtonePath: 'ringtones/leve_toi_gros_connard',
      trimEndMs: 4000,
    ),
    'builtin_lhistoire_de_la_vie': Ringtone(
      id: 'builtin_lhistoire_de_la_vie',
      name: 'Lhistoire De La Vie',
      ringtonePath: 'ringtones/lhistoire_de_la_vie',
      trimEndMs: 4000,
    ),
    'builtin_metal_alarm': Ringtone(
      id: 'builtin_metal_alarm',
      name: 'Metal Alarm',
      ringtonePath: 'ringtones/metal_alarm',
      trimEndMs: 4000,
    ),
    'builtin_mission_impossible': Ringtone(
      id: 'builtin_mission_impossible',
      name: 'Mission Impossible',
      ringtonePath: 'ringtones/mission_impossible',
      trimEndMs: 4000,
    ),
    'builtin_orc': Ringtone(
      id: 'builtin_orc',
      name: 'Orc',
      ringtonePath: 'ringtones/orc',
      trimEndMs: 4000,
    ),
    'builtin_peaceful_alarm': Ringtone(
      id: 'builtin_peaceful_alarm',
      name: 'Peaceful Alarm',
      ringtonePath: 'ringtones/peaceful_alarm',
      trimEndMs: 4000,
    ),
    'builtin_pink_panther': Ringtone(
      id: 'builtin_pink_panther',
      name: 'Pink Panther',
      ringtonePath: 'ringtones/pink_panther',
      trimEndMs: 4000,
    ),
    'builtin_rabbi_jacobs': Ringtone(
      id: 'builtin_rabbi_jacobs',
      name: 'Rabbi Jacobs',
      ringtonePath: 'ringtones/rabbi_jacobs',
      trimEndMs: 4000,
    ),
    'builtin_the_addams_family': Ringtone(
      id: 'builtin_the_addams_family',
      name: 'The Addams Family',
      ringtonePath: 'ringtones/the_addams_family',
      trimEndMs: 4000,
    ),
    'builtin_toc_toc': Ringtone(
      id: 'builtin_toc_toc',
      name: 'Toc Toc',
      ringtonePath: 'ringtones/toc_toc',
      trimEndMs: 4000,
    ),
    'builtin_tokio_drift': Ringtone(
      id: 'builtin_tokio_drift',
      name: 'Tokio Drift',
      ringtonePath: 'ringtones/tokio_drift',
      trimEndMs: 4000,
    ),
    'builtin_tom_sawyer': Ringtone(
      id: 'builtin_tom_sawyer',
      name: 'Tom Sawyer',
      ringtonePath: 'ringtones/tom_sawyer',
      trimEndMs: 4000,
    ),
    'builtin_trumpet_alarm': Ringtone(
      id: 'builtin_trumpet_alarm',
      name: 'Trumpet Alarm',
      ringtonePath: 'ringtones/trumpet_alarm',
      trimEndMs: 4000,
    ),
  };

  @override
  Future<List<Ringtone>> getRingtones() async {
    final custom = await _dataSource.getAll();
    return [
      ...builtinRingtones.values,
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
    if (ringtone.ringtoneLocalPath != null) {
      return _fileFetchService.get(
        RemoteFile(localPath: ringtone.ringtoneLocalPath!),
      );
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

  Future<void> ensureAlarmRingtonesDownloaded(List<AlarmConfig> alarms) {
    return Future.wait(
      [
        if (!kIsWeb)
          for (final alarm in alarms)
            if (alarm.ringtoneId != null)
              ensureDownloaded(alarm.ringtoneId!).silentError(),
      ].whereType(),
    );
  }

  FutureOr<void> ensureDownloaded(String ringtoneId) {
    final ringtone = builtinRingtones[ringtoneId];
    final ringtoneLocalPath = ringtone?.ringtoneLocalPath;
    if (ringtoneLocalPath != null) {
      return _fileFetchService.ensureDownloaded(
        RemoteFile(localPath: ringtoneLocalPath),
      );
    }
  }
}

extension on FutureOr<void> {
  Future<void> silentError() async {
    try {
      await this;
    } catch (e) {
      debugPrint('error silented: $e');
    }
  }
}
