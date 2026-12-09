import 'dart:async';

import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Plays short ringtone previews through a single [AudioPlayer]. Screens
/// create one instance and dispose it with their state.
class RingtonePreviewController extends ChangeNotifier {
  RingtonePreviewController(this._repository);

  final RingtoneRepository _repository;
  AudioPlayer? _player;
  StreamSubscription<Duration>? _positionSubscription;
  String? _playingId;

  String? get playingId => _playingId;

  bool isPlaying(String id) => _playingId == id;

  Future<void> toggle(Ringtone ringtone) async {
    if (_playingId == ringtone.id) {
      await stop();
      return;
    }
    await _play(ringtone);
  }

  Future<void> _play(Ringtone ringtone) async {
    await stop();
    try {
      final player = _player ??= AudioPlayer();
      final assetPath = ringtone.assetPath;
      final Source source;
      if (assetPath != null) {
        // AudioCache re-adds the 'assets/' prefix itself and preserves the
        // file extension — required for AVPlayer on iOS, which cannot
        // identify the format of an extensionless temp file.
        final cachePath = assetPath.startsWith('assets/')
            ? assetPath.substring('assets/'.length)
            : assetPath;
        source = AssetSource(cachePath);
      } else {
        final bytes = await _repository.audioBytes(ringtone);
        source = BytesSource(bytes, mimeType: _mimeTypeFor(bytes));
      }
      await player.play(source);
      final trimStart = ringtone.trimStartMs;
      if (trimStart != null && trimStart > 0) {
        await player.seek(Duration(milliseconds: trimStart));
      }
      final trimEnd = ringtone.trimEndMs;
      _positionSubscription?.cancel();
      if (trimEnd != null) {
        _positionSubscription = player.onPositionChanged.listen((position) {
          if (position.inMilliseconds >= trimEnd) {
            stop();
          }
        });
      }
      _playingId = ringtone.id;
      notifyListeners();
      player.onPlayerComplete.first.then((_) => stop());
    } catch (_) {
      _playingId = null;
      notifyListeners();
    }
  }

  /// Guesses the container format from magic bytes so iOS AVPlayer gets a
  /// usable MIME type for extensionless temp files.
  static String? _mimeTypeFor(Uint8List bytes) {
    if (bytes.length < 12) return null;
    String tag(int offset) =>
        String.fromCharCodes(bytes.sublist(offset, offset + 4));
    return switch (tag(0)) {
      'RIFF' => 'audio/wav',
      'OggS' => 'audio/ogg',
      'fLaC' => 'audio/flac',
      'ID3' => 'audio/mpeg',
      _ when bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0 => 'audio/mpeg',
      _ when tag(4) == 'ftyp' => 'audio/mp4',
      _ => null,
    };
  }

  Future<void> stop() async {
    _playingId = null;
    notifyListeners();
    _positionSubscription?.cancel();
    await _player?.stop();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _player?.dispose();
    super.dispose();
  }
}
