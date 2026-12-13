import 'dart:io';
import 'dart:typed_data';

import 'package:ai_alarm/features/audio_editor/data/services/audio_compressor.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:path_provider/path_provider.dart';

/// Materializes user-imported ringtones into stable files under the app's
/// support directory so the native alarm layers can play them while the app
/// is backgrounded or terminated (custom ringtones otherwise live only as
/// bytes inside the Dart-side repository).
///
/// Containers the native players can't decode (ogg, flac, unknown blobs) are
/// transcoded to AAC/M4A up front — in-app preview works for any format via
/// MIME hints, but AVAudioPlayer/MediaPlayer need a real container.
class CustomSoundFileStore {
  CustomSoundFileStore(this._repository, {AudioCompressor? compressor})
    : _compressor = compressor ?? AudioCompressor();

  final RingtoneRepository _repository;
  final AudioCompressor _compressor;

  /// Sound ids whose transcode already failed this session — prevents
  /// re-running ffmpeg on every schedule call for unconvertible files.
  final Set<String> _transcodeFailed = {};

  /// Extensions AVAudioPlayer (iOS) and MediaPlayer (Android) decode
  /// natively from a file path. Ogg/Flac/unknown containers are transcoded.
  static const _nativeSafeExtensions = {
    'm4a',
    'mp4',
    'm4b',
    'aac',
    'mp3',
    'wav',
    'caf',
    'aif',
    'aiff',
  };

  /// Returns the on-disk path for [soundId]'s audio, or null when the id is
  /// not a custom ringtone or its bytes can't be resolved.
  Future<String?> pathForSoundId(String? soundId) async {
    if (soundId == null || !soundId.startsWith('custom_')) return null;
    try {
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/custom_sounds',
      );
      await dir.create(recursive: true);

      // Reuse an already-materialized file when its container is playable
      // natively — repeat schedule calls stay cheap.
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith('$soundId.')) continue;
        final ext = name.contains('.')
            ? name.substring(name.lastIndexOf('.') + 1).toLowerCase()
            : '';
        if (_nativeSafeExtensions.contains(ext)) return entity.path;
      }

      final ringtones = await _repository.getRingtones();
      final ringtone = ringtones.where((r) => r.id == soundId).firstOrNull;
      if (ringtone == null) return null;
      final bytes = await _repository.audioBytes(ringtone);

      var payload = bytes;
      var ext = _extensionFor(bytes);
      if (!_nativeSafeExtensions.contains(ext) &&
          !_transcodeFailed.contains(soundId)) {
        final compressed = await _compressor.compressToAac(
          bytes,
          sourceExtension: ext,
        );
        if (compressed != null) {
          payload = compressed;
          ext = 'm4a';
        } else {
          _transcodeFailed.add(soundId);
        }
      }
      return await _write(payload, soundId, ext);
    } catch (_) {
      return null;
    }
  }

  Future<String> _write(
    Uint8List bytes,
    String soundId, [
    String? extension,
  ]) async {
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/custom_sounds',
    );
    await dir.create(recursive: true);
    final file = File(
      '${dir.path}/$soundId.${extension ?? _extensionFor(bytes)}',
    );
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
      'FORM' => 'aif',
      'ID3' => 'mp3',
      // AAC ADTS sync (0xFFFx) must be checked before generic MP3 frames.
      _ when bytes[0] == 0xFF && (bytes[1] & 0xF6) == 0xF0 => 'aac',
      _ when bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0 => 'mp3',
      _ when tag(4) == 'ftyp' => 'm4a',
      _ => 'bin',
    };
  }
}
