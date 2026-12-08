import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_alarm_repository.dart';

void main() {
  const alarm = AlarmConfig(label: 'Wake up', hour: 7, minute: 30);

  late FakeAlarmRepository repository;
  late AlarmOverviewBloc bloc;

  setUp(() {
    repository = FakeAlarmRepository([alarm]);
    bloc = AlarmOverviewBloc(alarmRepository: repository);
  });

  tearDown(() async {
    await bloc.close();
  });

  test('loads alarms on start', () async {
    final states = <AlarmOverviewState>[];
    final subscription = bloc.stream.listen(states.add);

    bloc.add(const AlarmOverviewStarted());
    await bloc.stream.firstWhere((state) => state is AlarmOverviewLoaded);
    await subscription.cancel();

    expect(states.whereType<AlarmOverviewLoading>(), hasLength(1));
    final loaded = states.whereType<AlarmOverviewLoaded>().single;
    expect(loaded.alarms, [alarm]);
    expect(loaded.error, isNull);
  });

  test('toggles an alarm and persists the change', () async {
    bloc.add(const AlarmOverviewStarted());
    await bloc.stream.firstWhere((state) => state is AlarmOverviewLoaded);

    bloc.add(const AlarmOverviewAlarmToggled(alarm: alarm, isEnabled: false));
    await bloc.stream.firstWhere(
      (state) =>
          state is AlarmOverviewLoaded &&
          state.alarms.single.isEnabled == false,
    );

    expect(repository.alarms.single.isEnabled, isFalse);
    expect(repository.saveAlarmCalls, 1);
  });

  test('deletes an alarm', () async {
    bloc.add(const AlarmOverviewStarted());
    await bloc.stream.firstWhere((state) => state is AlarmOverviewLoaded);

    bloc.add(AlarmOverviewAlarmDeleted(alarm.uID));
    await bloc.stream.firstWhere(
      (state) => state is AlarmOverviewLoaded && state.alarms.isEmpty,
    );

    expect(repository.alarms, isEmpty);
    expect(repository.deleteAlarmCalls, 1);
  });

  test('emits a failure when loading fails', () async {
    repository.getAlarmsError = Exception('storage unavailable');

    bloc.add(const AlarmOverviewStarted());
    final failure = await bloc.stream.firstWhere(
      (state) => state is AlarmOverviewFailure,
    );

    expect((failure as AlarmOverviewFailure).error, AlarmOverviewError.load);
  });
}
