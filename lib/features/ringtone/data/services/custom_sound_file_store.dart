import 'dart:io';
import 'dart:typed_data';

import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:path_provider/path_provider.dart';

/// Materializes user-imported ringtones into stable files under the app's
/// support directory so the native alarm layers can play them while the app
/// is backgrounded or terminated (custom ringtones otherwise live only as
/// bytes inside the Dart-side repository).
class CustomSoundFileStore {
  CustomSoundFileStore(this._repository);

  final RingtoneRepository _repository;

  /// Returns the on-disk path for [soundId]'s audio, or null when the id is
  /// not a custom ringtone or its bytes can't be resolved.
  Future<String?> pathForSoundId(String? soundId) async {
    if (soundId == null || !soundId.startsWith('custom_')) return null;
    try {
      final ringtones = await _repository.getRingtones();
      final ringtone = ringtones.where((r) => r.id == soundId).firstOrNull;
      if (ringtone == null) return null;
      final bytes = await _repository.audioBytes(ringtone);
      return await _write(bytes, soundId);
    } catch (_) {
      return null;
    }
  }

  Future<String> _write(Uint8List bytes, String soundId) async {
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/custom_sounds',
    );
    await dir.create(recursive: true);
    final file = File('${dir.path}/$soundId.${_extensionFor(bytes)}');
    if (!await file.exists()) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.path;
  }

  /// Guesses a file extension from magic bytes so native players get a
  /// format hint for extension-sensitive decoders.
  static String _extensionFor(Uint8List bytes) {
    if (bytes.length < 12) return 'bin';
    String tag(int offset) =>
        String.fromCharCodes(bytes.sublist(offset, offset + 4));
    return switch (tag(0)) {
      'RIFF' => 'wav',
      'OggS' => 'ogg',
      'fLaC' => 'flac',
      'ID3' => 'mp3',
      _ when bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0 => 'mp3',
      _ when tag(4) == 'ftyp' => 'm4a',
      _ => 'bin',
    };
  }
}
