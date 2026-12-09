import 'dart:typed_data';

/// Outcome of the trim editor. For WAV files [bytes] is the physically
/// trimmed audio; for other formats it is the original bytes and the trim
/// window is carried as playback offsets instead.
class AudioTrimResult {
  const AudioTrimResult({
    required this.bytes,
    this.trimStartMs,
    this.trimEndMs,
  });

  final Uint8List bytes;
  final int? trimStartMs;
  final int? trimEndMs;
}
