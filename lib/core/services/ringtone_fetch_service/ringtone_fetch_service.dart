import 'dart:typed_data';

import 'src/io.dart' if (dart.library.js_interop) 'src/web.dart' as src;

import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:http/http.dart' as http;

final class RingtoneFetchService {
  http.Client? _httpClient;

  Future<Uint8List> _fetchRingtone(Ringtone ringtone) {
    return (_httpClient ??= http.Client())
        .get(ringtone.ringtoneURL!)
        .then((v) => v.bodyBytes)
        .then((data) async {
          await _saveRingtone(ringtone.ringtoneLocalPath!, data);
          return data;
        });
  }

  Future<void> _saveRingtone(String path, Uint8List bytes) {
    return src.saveRingtone(path, bytes);
  }

  Future<Uint8List?> _getCachedRingtone(String path) {
    return src.getCachedRingtone(path);
  }

  Future<bool> _hasCachedRingtone(String path) {
    return src.hasCachedRingtone(path);
  }

  Future<void> ensureDownloaded(Ringtone ringtone) async {
    assert(ringtone.ringtoneLocalPath != null);
    if (!await _hasCachedRingtone(ringtone.ringtoneLocalPath!)) {
      await _fetchRingtone(ringtone);
    }
  }

  Future<Uint8List> get(Ringtone ringtone) async {
    if (!ringtone.isBuiltin) {
      throw UnsupportedError(
        'Ringtone fetches only available for built-in tracks',
      );
    }
    return (await _getCachedRingtone(ringtone.ringtoneLocalPath!)) ??
        _fetchRingtone(ringtone);
  }
}
