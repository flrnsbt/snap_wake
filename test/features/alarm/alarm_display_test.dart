import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('nextAlarmOccurrence', () {
    // 2026-12-08 is a Tuesday.
    final tuesday = DateTime(2026, 12, 8, 10, 0);

    test('returns today when the time is still ahead', () {
      const alarm = AlarmConfig(hour: 18, minute: 30);

      expect(
        nextAlarmOccurrence(alarm, now: tuesday),
        DateTime(2026, 12, 8, 18, 30),
      );
    });

    test('returns tomorrow when today\'s time already passed', () {
      const alarm = AlarmConfig(hour: 9, minute: 0);

      expect(
        nextAlarmOccurrence(alarm, now: tuesday),
        DateTime(2026, 12, 9, 9, 0),
      );
    });

    test('skips days not in repeatDays', () {
      // Tuesday only.
      const alarm = AlarmConfig(hour: 8, minute: 0, repeatDays: [2]);

      expect(
        nextAlarmOccurrence(alarm, now: tuesday),
        DateTime(2026, 12, 15, 8, 0),
      );
    });

    test('treats alarms without repeat days as daily', () {
      const alarm = AlarmConfig(hour: 23, minute: 59);

      expect(
        nextAlarmOccurrence(alarm, now: tuesday),
        DateTime(2026, 12, 8, 23, 59),
      );
    });

    test('finds the next matching weekday', () {
      // repeatDays [7] = Sunday; Tuesday -> next Sunday is 5 days away.
      const alarm = AlarmConfig(hour: 7, minute: 0, repeatDays: [7]);

      expect(
        nextAlarmOccurrence(alarm, now: tuesday),
        DateTime(2026, 12, 13, 7, 0),
      );
    });
  });

  group('formatAlarmCountdown', () {
    test('formats minutes', () {
      expect(formatAlarmCountdown(const Duration(minutes: 45)), '45m');
      expect(formatAlarmCountdown(const Duration(minutes: 1)), '1m');
    });

    test('formats seconds under a minute', () {
      expect(formatAlarmCountdown(const Duration(seconds: 45)), '45s');
      expect(formatAlarmCountdown(const Duration(seconds: 1)), '1s');
      expect(formatAlarmCountdown(Duration.zero), '0s');
    });

    test('formats hours and minutes', () {
      expect(
        formatAlarmCountdown(const Duration(hours: 3, minutes: 12)),
        '3h 12m',
      );
    });

    test('formats days and hours', () {
      expect(formatAlarmCountdown(const Duration(days: 2, hours: 4)), '2d 4h');
    });

    test('returns empty for negative durations', () {
      expect(formatAlarmCountdown(const Duration(minutes: -5)), '');
    });
  });
}
