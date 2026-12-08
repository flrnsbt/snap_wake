import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VibrationPattern', () {
    test('round-trips through JSON', () {
      const pattern = VibrationPattern(
        id: 'custom_1',
        name: 'Wake up',
        isCustom: true,
        segments: [
          VibrationSegment(durationMs: 300, vibrate: true),
          VibrationSegment(durationMs: 200, vibrate: false),
          VibrationSegment(durationMs: 600, vibrate: true),
        ],
      );

      expect(VibrationPattern.fromJson(pattern.toJson()), pattern);
    });

    test('computes total duration', () {
      const pattern = VibrationPattern(
        id: 'p',
        name: 'P',
        segments: [
          VibrationSegment(durationMs: 300, vibrate: true),
          VibrationSegment(durationMs: 200, vibrate: false),
        ],
      );

      expect(pattern.totalDurationMs, 500);
    });

    test('builds an Android-style vibration pattern', () {
      const pattern = VibrationPattern(
        id: 'p',
        name: 'P',
        segments: [
          VibrationSegment(durationMs: 300, vibrate: true),
          VibrationSegment(durationMs: 200, vibrate: false),
          VibrationSegment(durationMs: 300, vibrate: true),
        ],
      );

      expect(pattern.toVibrationPattern(), [0, 300, 200, 300]);
    });

    test('accumulates leading pauses into the first wait', () {
      const pattern = VibrationPattern(
        id: 'p',
        name: 'P',
        segments: [
          VibrationSegment(durationMs: 100, vibrate: false),
          VibrationSegment(durationMs: 300, vibrate: true),
        ],
      );

      expect(pattern.toVibrationPattern(), [100, 300]);
    });
  });
}
