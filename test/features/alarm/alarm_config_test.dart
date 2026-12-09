import 'package:ai_alarm/core/ml/virtual_environment_augmenter.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AlarmConfig', () {
    test('supports equality and copyWith', () {
      const alarm = AlarmConfig(
        label: 'Wake up',
        hour: 7,
        minute: 30,
        repeatDays: [1, 2, 3],
      );

      expect(
        alarm.copyWith(isEnabled: false),
        const AlarmConfig(
          label: 'Wake up',
          hour: 7,
          minute: 30,
          isEnabled: false,
          repeatDays: [1, 2, 3],
        ),
      );
    });

    test('normalizes repeat days', () {
      const alarm = AlarmConfig(hour: 7, minute: 30);

      final updated = alarm.copyWith(repeatDays: [5, 1, 5, 9, 0]);

      expect(updated.repeatDays, [1, 5]);
      expect(alarm.copyWith(repeatDays: const []).repeatDays, isEmpty);
    });

    test('derives a unique uID from the schedule', () {
      const alarm = AlarmConfig(
        label: 'Wake up',
        hour: 7,
        minute: 30,
        repeatDays: [1, 3, 5],
      );
      const sameSchedule = AlarmConfig(
        label: 'Other label',
        hour: 7,
        minute: 30,
        isEnabled: false,
        repeatDays: [5, 3, 1],
      );
      const differentTime = AlarmConfig(hour: 7, minute: 31);
      const differentDays = AlarmConfig(hour: 7, minute: 30, repeatDays: [1]);

      expect(alarm.uID, sameSchedule.uID);
      expect(alarm.uID, isNot(differentTime.uID));
      expect(alarm.uID, isNot(differentDays.uID));
    });

    test('round-trips through JSON', () {
      const alarm = AlarmConfig(
        label: 'Wake up',
        hour: 7,
        minute: 30,
        isEnabled: false,
        repeatDays: [1, 3, 5],
      );

      expect(AlarmConfig.fromJson(alarm.toJson()), alarm);
    });

    test('round-trips challenges through JSON', () {
      const challenge = AlarmScanChallenge(
        id: 'scan_1',
        name: 'Coffee mug',
        referenceImageBase64: 'aGVsbG8=',
        detectedLabel: 'mug',
      );
      const alarm = AlarmConfig(hour: 7, minute: 30, challenges: [challenge]);

      final restored = AlarmConfig.fromJson(alarm.toJson());

      expect(restored.challenges, [challenge]);
      expect(restored, alarm);
    });

    test(
      'round-trips multi-shot scan challenge with embeddings through JSON',
      () {
        const challenge = AlarmScanChallenge(
          id: 'scan_multi',
          name: 'Coffee mug',
          referenceImageBase64: 'c2hvdDE=',
          referenceImagesBase64: ['c2hvdDE=', 'c2hvdDI=', 'c2hvdDM='],
          referenceEmbeddings: [
            [0.1, 0.2],
            [0.3, 0.4],
            [0.5, 0.6],
          ],
          centerEmbeddings: [
            [0.7, 0.8],
            [0.9, 1.0],
          ],
          spatialEmbeddings: [
            [0.12, 0.34, 0.56],
          ],
          augmentedEmbeddings: [
            [0.11, 0.22],
          ],
          virtualEnvConfig: VirtualEnvironmentConfig.dimMorning,
          detectedLabel: 'mug',
        );
        const alarm = AlarmConfig(hour: 8, minute: 15, challenges: [challenge]);

        final restored = AlarmConfig.fromJson(alarm.toJson());
        final restoredChallenge =
            restored.challenges.single as AlarmScanChallenge;

        expect(restoredChallenge.shotCount, 3);
        expect(restoredChallenge.effectiveReferenceImagesBase64, [
          'c2hvdDE=',
          'c2hvdDI=',
          'c2hvdDM=',
        ]);
        expect(restoredChallenge.referenceEmbeddings, hasLength(3));
        expect(restored, alarm);
      },
    );

    test('round-trips ringtone and vibration through JSON', () {
      const alarm = AlarmConfig(
        hour: 7,
        minute: 30,
        ringtoneId: 'builtin_chime',
        vibrate: false,
      );

      final restored = AlarmConfig.fromJson(alarm.toJson());

      expect(restored.ringtoneId, 'builtin_chime');
      expect(restored.vibrate, isFalse);
      expect(restored, alarm);
    });

    test('round-trips vibration pattern through JSON', () {
      const alarm = AlarmConfig(
        hour: 7,
        minute: 30,
        vibrate: true,
        vibrationPatternId: 'builtin_sos',
      );

      final restored = AlarmConfig.fromJson(alarm.toJson());

      expect(restored.vibrationPatternId, 'builtin_sos');
      expect(restored, alarm);
    });

    test('defaults vibration pattern for legacy JSON', () {
      final alarm = AlarmConfig.fromJson(const {'hour': 7, 'minute': 30});

      expect(alarm.vibrationPatternId, isNull);
    });

    test('defaults ringtone and vibration for legacy JSON', () {
      final alarm = AlarmConfig.fromJson(const {'hour': 7, 'minute': 30});

      expect(alarm.ringtoneId, isNull);
      expect(alarm.vibrate, isTrue);
    });

    test('skips malformed challenges in JSON', () {
      final alarm = AlarmConfig.fromJson(const {
        'hour': 7,
        'minute': 30,
        'challenges': [
          {'type': 'unknown'},
          'not-a-map',
          {'type': 'scan', 'id': 'scan_1', 'referenceImageBase64': 'aGVsbG8='},
          {'type': 'scan', 'id': 'missing-image'},
        ],
      });

      expect(alarm.challenges, hasLength(1));
      expect(alarm.challenges.single, isA<AlarmScanChallenge>());
    });

    test('defaults to no challenges for legacy JSON', () {
      final alarm = AlarmConfig.fromJson(const {'hour': 7, 'minute': 30});

      expect(alarm.challenges, isEmpty);
    });

    test('rejects invalid JSON', () {
      expect(() => AlarmConfig.fromJson(const {}), throwsFormatException);
      expect(
        () => AlarmConfig.fromJson(const {'hour': 7}),
        throwsFormatException,
      );
      expect(
        () => AlarmConfig.fromJson(const {'hour': 25, 'minute': 0}),
        throwsFormatException,
      );
      expect(
        () => AlarmConfig.fromJson(const {'hour': 7, 'minute': 60}),
        throwsFormatException,
      );
    });
  });
}
