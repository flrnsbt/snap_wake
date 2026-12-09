import 'dart:typed_data';

import 'package:ai_alarm/features/ringtone/data/datasources/ringtone_local_data_source.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:flutter/services.dart' show rootBundle;

class RingtoneRepositoryImpl implements RingtoneRepository {
  RingtoneRepositoryImpl(this._dataSource);

  final RingtoneLocalDataSource _dataSource;

  /// Bundled ringtones ship as mp3 assets. [Ringtone.trimEndMs] keeps
  /// previews scoped to a short excerpt; native playback uses the full file.
  /// The first one is the fallback default when the user hasn't picked one.
  static const List<Ringtone> builtinRingtones = [
    Ringtone(
      id: 'builtin_loud_alarm',
      name: 'Loud Alarm',
      assetPath: 'assets/ringtones/loud_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_aerosmith_alarm',
      name: 'Aerosmith Alarm',
      assetPath: 'assets/ringtones/aerosmith_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_alarma',
      name: 'Alarma',
      assetPath: 'assets/ringtones/alarma.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_bat_les_couilles',
      name: 'Bat Les Couilles',
      assetPath: 'assets/ringtones/bat_les_couilles.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_benny_hill',
      name: 'Benny Hill',
      assetPath: 'assets/ringtones/benny_hill.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_bibbity_bobbity_boo',
      name: 'Bibbity Bobbity Boo',
      assetPath: 'assets/ringtones/bibbity_bobbity_boo.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_caesar_flickerman',
      name: 'Caesar Flickerman',
      assetPath: 'assets/ringtones/caesar_flickerman.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_car_alarm',
      name: 'Car Alarm',
      assetPath: 'assets/ringtones/car_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_eminem_ringtone',
      name: 'Eminem Ringtone',
      assetPath: 'assets/ringtones/eminem_ringtone.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_fnaf_alarm',
      name: 'Fnaf Alarm',
      assetPath: 'assets/ringtones/fnaf_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_get_up_electro_alarm',
      name: 'Get Up Electro Alarm',
      assetPath: 'assets/ringtones/get_up_electro_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_get_your_ass_up_alarm',
      name: 'Get Your Ass Up Alarm',
      assetPath: 'assets/ringtones/get_your_ass_up_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_harry_potter_theme',
      name: 'Harry Potter Theme',
      assetPath: 'assets/ringtones/harry_potter_theme.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_hawaii_5_0',
      name: 'Hawaii 5 0',
      assetPath: 'assets/ringtones/hawaii_5_0.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_il_est_l_heure_pour_toi',
      name: 'Il Est L Heure Pour Toi',
      assetPath: 'assets/ringtones/il_est_l_heure_pour_toi.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_imperial_march',
      name: 'Imperial March',
      assetPath: 'assets/ringtones/imperial_march.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_ip4_rooster_alarm',
      name: 'Ip4 Rooster Alarm',
      assetPath: 'assets/ringtones/ip4_rooster_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_iphone_alarm',
      name: 'Iphone Alarm',
      assetPath: 'assets/ringtones/iphone_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_james_bond_007_theme',
      name: 'James Bond 007 Theme',
      assetPath: 'assets/ringtones/james_bond_007_theme.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_les_visiiteurs',
      name: 'Les Visiiteurs',
      assetPath: 'assets/ringtones/les_visiiteurs.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_let_it_snow',
      name: 'Let It Snow',
      assetPath: 'assets/ringtones/let_it_snow.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_leve_toi_gros_connard',
      name: 'Leve Toi Gros Connard',
      assetPath: 'assets/ringtones/leve_toi_gros_connard.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_lhistoire_de_la_vie',
      name: 'Lhistoire De La Vie',
      assetPath: 'assets/ringtones/lhistoire_de_la_vie.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_metal_alarm',
      name: 'Metal Alarm',
      assetPath: 'assets/ringtones/metal_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_miku_alarm',
      name: 'Miku Alarm',
      assetPath: 'assets/ringtones/miku_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_mission_impossible',
      name: 'Mission Impossible',
      assetPath: 'assets/ringtones/mission_impossible.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_orc',
      name: 'Orc',
      assetPath: 'assets/ringtones/orc.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_peaceful_alarm',
      name: 'Peaceful Alarm',
      assetPath: 'assets/ringtones/peaceful_alarm.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_pink_panther',
      name: 'Pink Panther',
      assetPath: 'assets/ringtones/pink_panther.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_rabbi_jacobs',
      name: 'Rabbi Jacobs',
      assetPath: 'assets/ringtones/rabbi_jacobs.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_the_addams_family',
      name: 'The Addams Family',
      assetPath: 'assets/ringtones/the_addams_family.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_toc_toc',
      name: 'Toc Toc',
      assetPath: 'assets/ringtones/toc_toc.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_tokio_drift',
      name: 'Tokio Drift',
      assetPath: 'assets/ringtones/tokio_drift.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_tom_sawyer',
      name: 'Tom Sawyer',
      assetPath: 'assets/ringtones/tom_sawyer.mp3',
      trimEndMs: 4000,
    ),
    Ringtone(
      id: 'builtin_trumpet_alarm',
      name: 'Trumpet Alarm',
      assetPath: 'assets/ringtones/trumpet_alarm.mp3',
      trimEndMs: 4000,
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
