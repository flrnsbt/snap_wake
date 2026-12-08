import 'dart:typed_data';

/// Parsed metadata for a RIFF/WAVE file.
class WavInfo {
  const WavInfo({
    required this.audioFormat,
    required this.channels,
    required this.sampleRate,
    required this.bitsPerSample,
    required this.blockAlign,
    required this.dataOffset,
    required this.dataLength,
  });

  /// 1 = integer PCM, 3 = IEEE float.
  final int audioFormat;
  final int channels;
  final int sampleRate;
  final int bitsPerSample;
  final int blockAlign;

  /// Byte offset of the audio payload inside the file.
  final int dataOffset;

  /// Byte length of the audio payload.
  final int dataLength;

  int get frameCount => blockAlign == 0 ? 0 : dataLength ~/ blockAlign;

  double get durationSeconds =>
      sampleRate == 0 ? 0 : frameCount / sampleRate;

  bool get isSupported => audioFormat == 1 || audioFormat == 3;
}

/// Result of trimming a WAV file.
class WavTrimResult {
  const WavTrimResult({required this.bytes, required this.info});

  final Uint8List bytes;
  final WavInfo info;
}

/// Minimal RIFF/WAVE utilities: parse metadata, decode sample peaks for a
/// waveform, and cut the payload at frame boundaries while fixing up the
/// RIFF sizes. Works for PCM int and IEEE float WAVs.
class WavAudio {
  WavAudio._();

  static const int _riffHeaderSize = 12;

  /// Returns parsed [WavInfo] or null when [bytes] is not a WAV file.
  static WavInfo? parse(Uint8List bytes) {
    if (bytes.length < _riffHeaderSize) return null;
    if (_ascii(bytes, 0, 4) != 'RIFF' || _ascii(bytes, 8, 4) != 'WAVE') {
      return null;
    }

    var offset = _riffHeaderSize;
    int? audioFormat;
    int? channels;
    int? sampleRate;
    int? bitsPerSample;
    int? blockAlign;
    int? dataOffset;
    int? dataLength;

    while (offset + 8 <= bytes.length) {
      final chunkId = _ascii(bytes, offset, 4);
      final chunkSize = _u32(bytes, offset + 4);
      final payloadOffset = offset + 8;
      if (payloadOffset + chunkSize > bytes.length) break;

      if (chunkId == 'fmt ' && chunkSize >= 16) {
        audioFormat = _u16(bytes, payloadOffset);
        channels = _u16(bytes, payloadOffset + 2);
        sampleRate = _u32(bytes, payloadOffset + 4);
        blockAlign = _u16(bytes, payloadOffset + 12);
        bitsPerSample = _u16(bytes, payloadOffset + 14);
      } else if (chunkId == 'data') {
        dataOffset = payloadOffset;
        dataLength = chunkSize;
      }

      // Chunks are padded to even sizes.
      offset = payloadOffset + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (audioFormat == null ||
        channels == null ||
        sampleRate == null ||
        bitsPerSample == null ||
        blockAlign == null ||
        dataOffset == null ||
        dataLength == null) {
      return null;
    }

    return WavInfo(
      audioFormat: audioFormat,
      channels: channels,
      sampleRate: sampleRate,
      bitsPerSample: bitsPerSample,
      blockAlign: blockAlign,
      dataOffset: dataOffset,
      dataLength: dataLength,
    );
  }

  /// Decodes the payload into per-bucket peak amplitudes in [0, 1] for
  /// waveform rendering. Returns an empty list for unsupported formats.
  static List<double> waveformPeaks(
    Uint8List bytes,
    WavInfo info, {
    int buckets = 160,
  }) {
    if (!info.isSupported || info.frameCount == 0) return const [];

    final data = ByteData.sublistView(bytes);
    final peaks = List<double>.filled(buckets, 0);
    final framesPerBucket = (info.frameCount / buckets).ceil();

    for (var bucket = 0; bucket < buckets; bucket++) {
      final startFrame = bucket * framesPerBucket;
      if (startFrame >= info.frameCount) break;
      final endFrame = (startFrame + framesPerBucket).clamp(
        0,
        info.frameCount,
      );

      var max = 0.0;
      for (var frame = startFrame; frame < endFrame; frame++) {
        final frameOffset = info.dataOffset + frame * info.blockAlign;
        if (frameOffset + info.blockAlign > bytes.length) break;
        for (var channel = 0; channel < info.channels; channel++) {
          final sampleOffset =
              frameOffset + channel * (info.bitsPerSample ~/ 8);
          final sample = _sampleAt(data, sampleOffset, info);
          final magnitude = sample.abs();
          if (magnitude > max) max = magnitude;
        }
      }
      peaks[bucket] = max.clamp(0.0, 1.0);
    }
    return peaks;
  }

  /// Cuts [bytes] to the [startSeconds]–[endSeconds] window at frame
  /// boundaries and fixes the RIFF/data chunk sizes. Throws
  /// [ArgumentError] for invalid windows or unsupported files.
  static WavTrimResult trim(
    Uint8List bytes,
    WavInfo info, {
    required double startSeconds,
    required double endSeconds,
  }) {
    if (!info.isSupported) {
      throw ArgumentError('Unsupported WAV format');
    }
    if (endSeconds <= startSeconds) {
      throw ArgumentError('Trim window is empty');
    }

    final startFrame = (startSeconds * info.sampleRate)
        .round()
        .clamp(0, info.frameCount);
    var endFrame = (endSeconds * info.sampleRate)
        .round()
        .clamp(0, info.frameCount);
    if (endFrame <= startFrame) endFrame = startFrame + 1;
    endFrame = endFrame.clamp(0, info.frameCount);
    if (endFrame <= startFrame) {
      throw ArgumentError('Trim window is empty');
    }

    final payloadStart = info.dataOffset;
    final payloadEnd = info.dataOffset + info.dataLength;
    final cutStart = payloadStart + startFrame * info.blockAlign;
    final cutEnd = payloadStart + endFrame * info.blockAlign;
    final newPayloadLength = cutEnd - cutStart;

    // Rebuild: everything up to the payload size field, new size + payload,
    // then whatever follows the old payload (including its pad byte).
    final out = BytesBuilder(copy: false);
    out.add(bytes.sublist(0, payloadStart - 4));
    _writeU32(out, newPayloadLength);
    out.add(bytes.sublist(cutStart, cutEnd));
    final oldPayloadEndPadded = payloadEnd + (info.dataLength.isOdd ? 1 : 0);
    out.add(bytes.sublist(oldPayloadEndPadded));

    final result = Uint8List.fromList(out.toBytes());

    // Fix the RIFF chunk size (file size - 8) at offset 4.
    _writeU32At(result, 4, result.length - 8);

    final newInfo = WavInfo(
      audioFormat: info.audioFormat,
      channels: info.channels,
      sampleRate: info.sampleRate,
      bitsPerSample: info.bitsPerSample,
      blockAlign: info.blockAlign,
      dataOffset: info.dataOffset,
      dataLength: newPayloadLength,
    );
    return WavTrimResult(bytes: result, info: newInfo);
  }

  /// Reads one sample at [offset] as a double in roughly [-1, 1].
  static double _sampleAt(ByteData data, int offset, WavInfo info) {
    switch (info.audioFormat) {
      case 1: // PCM integer
        return switch (info.bitsPerSample) {
          8 => (data.getUint8(offset) - 128) / 128.0,
          16 => data.getInt16(offset, Endian.little) / 32768.0,
          24 => _getInt24(data, offset) / 8388608.0,
          32 => data.getInt32(offset, Endian.little) / 2147483648.0,
          _ => 0,
        };
      case 3: // IEEE float
        return switch (info.bitsPerSample) {
          32 => data.getFloat32(offset, Endian.little),
          64 => data.getFloat64(offset, Endian.little),
          _ => 0,
        };
      default:
        return 0;
    }
  }

  static int _getInt24(ByteData data, int offset) {
    var value =
        data.getUint8(offset) |
        (data.getUint8(offset + 1) << 8) |
        (data.getUint8(offset + 2) << 16);
    if (value & 0x800000 != 0) value |= ~0xFFFFFF;
    return value;
  }

  static int _u16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);

  static int _u32(Uint8List b, int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

  static String _ascii(Uint8List b, int o, int len) {
    return String.fromCharCodes(b.sublist(o, o + len));
  }

  static void _writeU32(BytesBuilder out, int value) {
    out.add([
      value & 0xFF,
      (value >> 8) & 0xFF,
      (value >> 16) & 0xFF,
      (value >> 24) & 0xFF,
    ]);
  }

  static void _writeU32At(Uint8List b, int offset, int value) {
    b[offset] = value & 0xFF;
    b[offset + 1] = (value >> 8) & 0xFF;
    b[offset + 2] = (value >> 16) & 0xFF;
    b[offset + 3] = (value >> 24) & 0xFF;
  }
}
