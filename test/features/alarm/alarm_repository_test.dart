@TestOn('vm')
import 'dart:io';

import 'package:ai_alarm/core/services/ringtone_fetch_service/ringtone_fetch_service.dart';
import 'package:ai_alarm/features/alarm/data/datasources/alarm_local_data_source.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/ringtone/data/datasources/ringtone_local_data_source.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/ringtone_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory testDirectory;
  late AlarmLocalDataSource dataSource;
  late AlarmRepositoryImpl repository;

  const firstAlarm = AlarmConfig(label: 'Wake up', hour: 7, minute: 30);
  const secondAlarm = AlarmConfig(
    label: 'Workout',
    hour: 6,
    minute: 0,
    isEnabled: false,
    repeatDays: [1, 2, 3, 4, 5],
  );

  setUpAll(() async {
    testDirectory = await Directory.systemTemp.createTemp('ai_alarm_alarms');
    Hive.init(testDirectory.path);
    dataSource = AlarmLocalDataSource();
    final ringtoneRepository = RingtoneRepositoryImpl(
      RingtoneLocalDataSource(),
      RingtoneFetchService(),
    );
    repository = AlarmRepositoryImpl(dataSource, ringtoneRepository);
  });

  setUp(() async {
    final box = await Hive.openBox<dynamic>(
      AlarmLocalDataSource.defaultBoxName,
    );
    await box.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await testDirectory.delete(recursive: true);
  });

  test('returns an empty list when no alarms are stored', () async {
    expect(await repository.getAlarms(), isEmpty);
  });

  test('saves alarms sorted by time', () async {
    await repository.saveAlarm(firstAlarm);
    await repository.saveAlarm(secondAlarm);

    final alarms = await repository.getAlarms();

    expect(alarms.map((alarm) => alarm.uID), [secondAlarm.uID, firstAlarm.uID]);
    expect(await repository.getAlarm(firstAlarm.uID), firstAlarm);
  });

  test('updates an existing alarm without duplicating it', () async {
    await repository.saveAlarm(firstAlarm);
    await repository.saveAlarm(
      firstAlarm.copyWith(label: 'Morning', isEnabled: false),
    );

    final alarms = await repository.getAlarms();

    expect(alarms, hasLength(1));
    expect(alarms.single.label, 'Morning');
    expect(alarms.single.isEnabled, isFalse);
  });

  test('keeps a single alarm per uID', () async {
    const duplicateSchedule = AlarmConfig(
      label: 'Different label',
      hour: 7,
      minute: 30,
    );

    await repository.saveAlarm(firstAlarm);
    await repository.saveAlarm(duplicateSchedule);

    final alarms = await repository.getAlarms();

    expect(alarms, hasLength(1));
    expect(alarms.single.label, 'Different label');
  });

  test('moves the stored alarm when its uID changes', () async {
    final rescheduled = firstAlarm.copyWith(hour: 8, minute: 15);

    await repository.saveAlarm(firstAlarm);
    await repository.saveAlarm(rescheduled, previousUID: firstAlarm.uID);

    final alarms = await repository.getAlarms();

    expect(alarms, [rescheduled]);
    expect(await repository.getAlarm(firstAlarm.uID), isNull);
    expect(await repository.getAlarm(rescheduled.uID), rescheduled);
  });

  test('deletes an alarm', () async {
    await repository.saveAlarm(firstAlarm);
    await repository.deleteAlarm(firstAlarm.uID);

    expect(await repository.getAlarms(), isEmpty);
    expect(await repository.getAlarm(firstAlarm.uID), isNull);
  });

  test('deletes all alarms', () async {
    await repository.saveAlarm(firstAlarm);
    await repository.saveAlarm(secondAlarm);
    await repository.deleteAllAlarms();

    expect(await repository.getAlarms(), isEmpty);
  });

  test('saves an alarm with a custom ringtone without downloading', () async {
    const alarm = AlarmConfig(
      label: 'Custom sound',
      hour: 9,
      minute: 0,
      ringtoneId: 'custom_123_456',
    );

    await repository.saveAlarm(alarm);

    expect(await repository.getAlarm(alarm.uID), alarm);
  });

  test('ignores malformed stored alarms', () async {
    final box = Hive.box<dynamic>(AlarmLocalDataSource.defaultBoxName);
    await box.put('malformed', {'unexpected': 'value'});
    await box.put(firstAlarm.uID, firstAlarm.toJson());

    expect(await repository.getAlarms(), [firstAlarm]);
  });
}
