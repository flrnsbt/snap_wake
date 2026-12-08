import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_alarm_repository.dart';

void main() {
  const existingAlarm = AlarmConfig(
    label: 'Wake up',
    hour: 7,
    minute: 30,
    repeatDays: [1, 2, 3, 4, 5],
  );

  late FakeAlarmRepository repository;
  late AlarmEditBloc bloc;

  tearDown(() async {
    await bloc.close();
  });

  test('creates a new alarm draft', () async {
    repository = FakeAlarmRepository();
    bloc = AlarmEditBloc(alarmRepository: repository);

    bloc.add(const AlarmEditStarted());
    final ready = await bloc.stream.firstWhere(
      (state) => state is AlarmEditReady,
    ) as AlarmEditReady;

    expect(ready.isEditing, isFalse);
    expect(ready.alarm.uID, isNotEmpty);
    expect(ready.alarm.isEnabled, isTrue);
  });

  test('loads an existing alarm by uID', () async {
    repository = FakeAlarmRepository([existingAlarm]);
    bloc = AlarmEditBloc(
      alarmRepository: repository,
      alarmUID: existingAlarm.uID,
    );

    bloc.add(const AlarmEditStarted());
    final ready = await bloc.stream.firstWhere(
      (state) => state is AlarmEditReady,
    ) as AlarmEditReady;

    expect(ready.isEditing, isTrue);
    expect(ready.alarm, existingAlarm);
    expect(repository.getAlarmCalls, 1);
  });

  test('updates the draft from edit events', () async {
    repository = FakeAlarmRepository([existingAlarm]);
    bloc = AlarmEditBloc(
      alarmRepository: repository,
      alarmUID: existingAlarm.uID,
      initialConfig: existingAlarm,
    );

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditReady);

    bloc
      ..add(const AlarmEditLabelChanged('Morning run'))
      ..add(const AlarmEditTimeChanged(hour: 6, minute: 15))
      ..add(const AlarmEditRepeatDaysChanged({6, 7}))
      ..add(const AlarmEditEnabledChanged(false));

    final ready = await bloc.stream.firstWhere(
      (state) =>
          state is AlarmEditReady &&
          state.alarm.label == 'Morning run' &&
          state.alarm.hour == 6 &&
          state.alarm.minute == 15 &&
          state.alarm.repeatDays.length == 2 &&
          state.alarm.isEnabled == false,
    ) as AlarmEditReady;

    expect(ready.alarm.repeatDays, [6, 7]);
  });

  test('updates challenges from edit events', () async {
    repository = FakeAlarmRepository();
    bloc = AlarmEditBloc(alarmRepository: repository);

    const challenge = AlarmScanChallenge(
      id: 'scan_1',
      name: 'Coffee mug',
      referenceImageBase64: 'aGVsbG8=',
    );

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditReady);

    bloc.add(const AlarmEditChallengesChanged([challenge]));

    final ready = await bloc.stream.firstWhere(
      (state) =>
          state is AlarmEditReady && state.alarm.challenges.length == 1,
    ) as AlarmEditReady;

    expect(ready.alarm.challenges.single, challenge);
  });

  test('updates ringtone and vibration from edit events', () async {
    repository = FakeAlarmRepository();
    bloc = AlarmEditBloc(alarmRepository: repository);

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditReady);

    bloc
      ..add(const AlarmEditRingtoneChanged('builtin_chime'))
      ..add(const AlarmEditVibrateChanged(false));

    final ready = await bloc.stream.firstWhere(
      (state) =>
          state is AlarmEditReady &&
          state.alarm.ringtoneId == 'builtin_chime' &&
          state.alarm.vibrate == false,
    ) as AlarmEditReady;

    expect(ready.alarm.ringtoneId, 'builtin_chime');
    expect(ready.alarm.vibrate, isFalse);
  });

  test('saves the trimmed alarm and emits success', () async {
    repository = FakeAlarmRepository();
    bloc = AlarmEditBloc(alarmRepository: repository);

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditReady);

    bloc
      ..add(const AlarmEditLabelChanged('  Wake up  '))
      ..add(const AlarmEditTimeChanged(hour: 6, minute: 45))
      ..add(const AlarmEditRepeatDaysChanged({1, 2, 3, 4, 5}))
      ..add(const AlarmEditSubmitted());

    final success = await bloc.stream.firstWhere(
      (state) => state is AlarmEditSaveSuccess,
    ) as AlarmEditSaveSuccess;

    expect(success.alarm.label, 'Wake up');
    expect(success.alarm.hour, 6);
    expect(success.alarm.minute, 45);
    expect(success.alarm.repeatDays, [1, 2, 3, 4, 5]);
    expect(repository.alarms.single, success.alarm);
  });

  test('replaces the stored alarm when its schedule changes', () async {
    repository = FakeAlarmRepository([existingAlarm]);
    bloc = AlarmEditBloc(
      alarmRepository: repository,
      alarmUID: existingAlarm.uID,
      initialConfig: existingAlarm,
    );

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditReady);

    bloc
      ..add(const AlarmEditTimeChanged(hour: 8, minute: 0))
      ..add(const AlarmEditSubmitted());

    await bloc.stream.firstWhere((state) => state is AlarmEditSaveSuccess);

    expect(repository.alarms, hasLength(1));
    expect(repository.alarms.single.hour, 8);
    expect(repository.alarms.single.uID, isNot(existingAlarm.uID));
  });

  test('emits a save error when saving fails', () async {
    repository = FakeAlarmRepository([existingAlarm]);
    bloc = AlarmEditBloc(
      alarmRepository: repository,
      alarmUID: existingAlarm.uID,
      initialConfig: existingAlarm,
    );
    repository.saveAlarmError = Exception('save failed');

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditReady);

    bloc.add(const AlarmEditSubmitted());
    final failed = await bloc.stream.firstWhere(
      (state) =>
          state is AlarmEditReady &&
          state.error == AlarmEditError.save &&
          !state.isSaving,
    ) as AlarmEditReady;

    expect(failed.error, AlarmEditError.save);
  });

  test('deletes an existing alarm and emits success', () async {
    repository = FakeAlarmRepository([existingAlarm]);
    bloc = AlarmEditBloc(
      alarmRepository: repository,
      alarmUID: existingAlarm.uID,
      initialConfig: existingAlarm,
    );

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditReady);

    bloc.add(const AlarmEditDeleteRequested());
    await bloc.stream.firstWhere((state) => state is AlarmEditDeleteSuccess);

    expect(repository.alarms, isEmpty);
    expect(repository.deleteAlarmCalls, 1);
  });

  test('emits load failure for a missing alarm', () async {
    repository = FakeAlarmRepository();
    bloc = AlarmEditBloc(alarmRepository: repository, alarmUID: 'missing');

    bloc.add(const AlarmEditStarted());
    await bloc.stream.firstWhere((state) => state is AlarmEditLoadFailure);

    expect(repository.getAlarmCalls, 1);
  });
}
