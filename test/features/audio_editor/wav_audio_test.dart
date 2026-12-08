import 'dart:math';
import 'dart:typed_data';

import 'package:ai_alarm/features/audio_editor/data/services/wav_audio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a minimal 16-bit PCM mono WAV with a sine-ish payload.
Uint8List _buildWav({
  required int sampleRate,
  required int seconds,
  int channels = 1,
  int bitsPerSample = 16,
}) {
  final frames = sampleRate * seconds;
  final blockAlign = channels * (bitsPerSample ~/ 8);
  final dataLength = frames * blockAlign;
  final byteRate = sampleRate * blockAlign;

  final out = BytesBuilder(copy: false);
  void ascii(String s) => out.add(s.codeUnits);
  void u16(int v) => out.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(int v) => out.add([
    v & 0xFF,
    (v >> 8) & 0xFF,
    (v >> 16) & 0xFF,
    (v >> 24) & 0xFF,
  ]);

  ascii('RIFF');
  u32(36 + dataLength);
  ascii('WAVE');
  ascii('fmt ');
  u32(16);
  u16(1); // PCM
  u16(channels);
  u32(sampleRate);
  u32(byteRate);
  u16(blockAlign);
  u16(bitsPerSample);
  ascii('data');
  u32(dataLength);

  final rng = Random(42);
  for (var i = 0; i < frames; i++) {
    for (var c = 0; c < channels; c++) {
      final sample = (rng.nextDouble() * 2 - 1) * 20000;
      final v = sample.round();
      out.add([v & 0xFF, (v >> 8) & 0xFF]);
    }
  }
  return out.toBytes();
}

void main() {
  group('WavAudio.parse', () {
    test('parses a PCM WAV header', () {
      final bytes = _buildWav(sampleRate: 8000, seconds: 1);
      final info = WavAudio.parse(bytes);

      expect(info, isNotNull);
      expect(info!.audioFormat, 1);
      expect(info.channels, 1);
      expect(info.sampleRate, 8000);
      expect(info.bitsPerSample, 16);
      expect(info.blockAlign, 2);
      expect(info.frameCount, 8000);
      expect(info.durationSeconds, closeTo(1.0, 0.001));
      expect(info.isSupported, isTrue);
    });

    test('returns null for non-WAV bytes', () {
      expect(WavAudio.parse(Uint8List.fromList([1, 2, 3])), isNull);
      expect(
        WavAudio.parse(Uint8List.fromList('ID3'.codeUnits)),
        isNull,
      );
    });
  });

  group('WavAudio.waveformPeaks', () {
    test('returns normalized peaks', () {
      final bytes = _buildWav(sampleRate: 8000, seconds: 1);
      final info = WavAudio.parse(bytes)!;
      final peaks = WavAudio.waveformPeaks(bytes, info, buckets: 40);

      expect(peaks, hasLength(40));
      expect(peaks.every((p) => p >= 0 && p <= 1), isTrue);
      expect(peaks.reduce(max), greaterThan(0.3));
    });
  });

  group('WavAudio.trim', () {
    test('cuts the payload and fixes chunk sizes', () {
      final bytes = _buildWav(sampleRate: 8000, seconds: 2);
      final info = WavAudio.parse(bytes)!;

      final result = WavAudio.trim(
        bytes,
        info,
        startSeconds: 0.5,
        endSeconds: 1.5,
      );

      final newInfo = WavAudio.parse(result.bytes)!;
      expect(newInfo.frameCount, 8000); // 1 second
      expect(newInfo.dataLength, 16000);
      expect(result.bytes.length, lessThan(bytes.length));

      // RIFF size = file size - 8
      final riffSize = ByteData.sublistView(
        result.bytes,
      ).getUint32(4, Endian.little);
      expect(riffSize, result.bytes.length - 8);
    });

    test('throws for empty windows', () {
      final bytes = _buildWav(sampleRate: 8000, seconds: 1);
      final info = WavAudio.parse(bytes)!;

      expect(
        () => WavAudio.trim(
          bytes,
          info,
          startSeconds: 0.5,
          endSeconds: 0.5,
        ),
        throwsArgumentError,
      );
    });
  });
}
