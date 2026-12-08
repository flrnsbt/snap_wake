import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Transcodes imported audio to AAC/M4A so stored ringtones stay small.
/// Returns `null` when compression is unavailable (web) or fails, in which
/// case callers should keep the original bytes.
class AudioCompressor {
  /// Compresses [bytes] to mono AAC at 96 kbps inside an M4A container.
  /// [sourceExtension] (e.g. `wav`, `mp3`) lets ffmpeg pick the right demuxer.
  Future<Uint8List?> compressToAac(
    Uint8List bytes, {
    required String sourceExtension,
  }) async {
    if (kIsWeb || bytes.isEmpty) return null;

    final tempDir = await getTemporaryDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final input = File('${tempDir.path}/ringtone_in_$stamp.$sourceExtension')
      ..createSync(recursive: true);
    final output = File('${tempDir.path}/ringtone_out_$stamp.m4a');

    try {
      await input.writeAsBytes(bytes, flush: true);
      final session = await FFmpegKit.execute(
        '-hide_banner -loglevel error -y '
        '-i "${input.path}" '
        '-vn -ac 1 -c:a aac -b:a 96k '
        '"${output.path}"',
      );
      final returnCode = await session.getReturnCode();
      if (!ReturnCode.isSuccess(returnCode) || !await output.exists()) {
        return null;
      }
      final compressed = await output.readAsBytes();
      return compressed.isEmpty ? null : compressed;
    } catch (_) {
      return null;
    } finally {
      if (await input.exists()) await input.delete();
      if (await output.exists()) await output.delete();
    }
  }
}
