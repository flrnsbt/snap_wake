import 'dart:typed_data';

import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';

abstract interface class RingtoneRepository {
  /// All available ringtones: built-ins first, then user-added ones.
  Future<List<Ringtone>> getRingtones();

  /// ID of the user-selected default, or null when unset.
  Future<String?> getDefaultRingtoneID();

  /// Audio bytes for playback: asset bytes for built-ins, stored bytes for
  /// custom ringtones.
  Future<Uint8List> audioBytes(Ringtone ringtone);

  Future<Ringtone> addCustomRingtone({
    required String name,
    required Uint8List bytes,
    int? trimStartMs,
    int? trimEndMs,
  });

  Future<void> deleteRingtone(String id);

  /// Pass null to clear the override and fall back to the first built-in.
  Future<void> setDefaultRingtone(String? id);
}
