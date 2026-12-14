import 'dart:async';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_audio_service.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_coordinator.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/io_alarm_scheduler.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_ringing_screen.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:flutter/services.dart'
    show EventChannel, MethodCall, MethodChannel;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;

import 'fake_alarm_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(AlarmBridgeChannels.alarmMethodChannel);
  const eventChannel = EventChannel(AlarmBridgeChannels.alarmEventChannel);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(eventChannel, null);
  });

  test('computeNextTrigger calculates upcoming one-shot and weekly dates', () {
    final morning = DateTime(2026, 12, 9, 6, 30); // Wednesday (weekday 3)
    const oneShotLater = AlarmConfig(hour: 7, minute: 15);
    expect(
      computeNextTrigger(oneShotLater, now: morning),
      DateTime(2026, 12, 9, 7, 15),
    );

    const oneShotEarlier = AlarmConfig(hour: 6, minute: 0);
    expect(
      computeNextTrigger(oneShotEarlier, now: morning),
      DateTime(2026, 12, 10, 6, 0),
    );

    const fridayOnly = AlarmConfig(hour: 8, minute: 0, repeatDays: [5]);
    expect(
      computeNextTrigger(fridayOnly, now: morning),
      DateTime(2026, 12, 11, 8, 0),
    );
  });

  test(
    'AlarmPlatformBridge serializes scan challenges, audio & active alarms',
    () async {
      final recordedCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
            recordedCalls.add(call);
            if (call.method == 'getActiveRingingAlarm') {
              return <String, Object?>{
                'alarmId': '7:30:',
                'challengeType': 'scan',
                'targetObjectId': 'scan_mug',
                'soundId': 'builtin_classic',
                'triggerAtMillis': 123456789,
              };
            }
            return true;
          });

      final controller = StreamController<Map<String, Object?>>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(
            eventChannel,
            MockStreamHandler.inline(
              onListen: (args, sink) {
                controller.stream.listen(sink.success);
              },
              onCancel: (args) {},
            ),
          );

      final bridge = IOAlarmScheduler(
        now: () => DateTime(2026, 12, 9, 6, 30),
        platformOverride: TargetPlatform.android,
        isWebOverride: false,
      );

      const alarm = AlarmConfig(
        label: 'Wake Up',
        hour: 7,
        minute: 30,
        ringtoneId: 'builtin_digital',
        challenges: [
          AlarmScanChallenge(
            id: 'scan_mug',
            name: 'Coffee Mug',
            referenceImageBase64: 'YWJj',
          ),
        ],
      );

      expect(await bridge.scheduleAlarm(alarm), isTrue);
      final schedArgs = recordedCalls.last.arguments as Map;
      expect(schedArgs['alarmId'], '7:30:');
      expect(schedArgs['challengeType'], 'scan');
      expect(schedArgs['targetObjectId'], 'scan_mug');
      expect(schedArgs['soundId'], 'builtin_digital');

      await bridge.scheduleAlarm(alarm.copyWith(isEnabled: false));
      expect(recordedCalls.last.method, 'cancelAlarm');

      await bridge.startRingingAudio(
        alarmId: '7:30:',
        soundId: 'builtin_classic',
      );
      expect(recordedCalls.last.method, 'startRingingAudio');

      final active = await bridge.getActiveRingingAlarm();
      expect(active?.alarmId, '7:30:');
      expect(active?.requiresScanChallenge, isTrue);

      final eventsFuture = bridge.events.take(2).toList();
      controller.add({
        'type': 'fired',
        'alarmId': '7:30:',
        'challengeType': 'scan',
        'targetObjectId': 'scan_mug',
        'isRinging': true,
      });
      controller.add({
        'type': 'stopped',
        'alarmId': '7:30:',
        'isRinging': false,
      });

      final events = await eventsFuture;
      expect(events[0].type, AlarmBridgeEventType.fired);
      expect(events[1].type, AlarmBridgeEventType.stopped);
      await controller.close();
    },
  );

  test(
    'AlarmCoordinator restores active alarm and disables one-shot on complete',
    () async {
      final scheduler = _FakeAlarmScheduler(
        activeAlarm: const ActiveRingingAlarm(
          alarmId: '7:15:',
          challengeType: 'scan',
          targetObjectId: 'scan_mug',
        ),
      );
      const oneShot = AlarmConfig(hour: 7, minute: 15, isEnabled: true);
      final repo = FakeAlarmRepository([oneShot]);

      final activated = <ActiveRingingAlarm>[];
      final coordinator = AlarmCoordinator(
        scheduler: scheduler,
        alarmRepository: repo,
        onAlarmActivated: activated.add,
      );

      await coordinator.initialize();
      expect(activated, hasLength(1));
      expect(activated.single.alarmId, '7:15:');

      await coordinator.completeAlarm('7:15:');
      expect(scheduler.completedIds, contains('7:15:'));
      expect(scheduler.stoppedIds, contains('7:15:'));
      final saved = await repo.getAlarm('7:15:');
      expect(saved?.isEnabled, isFalse);

      await coordinator.dispose();
    },
  );

  testWidgets(
    'AlarmRingingScreen locks back navigation while scan challenge is pending',
    (tester) async {
      const scanAlarm = AlarmConfig(
        label: 'Morning Scan',
        hour: 7,
        minute: 0,
        challenges: [
          AlarmScanChallenge(
            id: 'scan_mug',
            name: 'Mug',
            referenceImageBase64: 'YWJj',
          ),
        ],
      );
      final scheduler = _FakeAlarmScheduler();
      final repo = FakeAlarmRepository([scanAlarm]);
      final coordinator = AlarmCoordinator(
        scheduler: scheduler,
        alarmRepository: repo,
        onAlarmActivated: (_) {},
      );

      final vibrationRepository = VibrationRepository(
        _InMemoryStorageService(),
      );
      final vibrationCubit = VibrationCubit(vibrationRepository);
      addTearDown(vibrationCubit.close);

      await tester.pumpWidget(
        ShadApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<VibrationRepository>.value(
                value: vibrationRepository,
              ),
            ],
            child: BlocProvider<VibrationCubit>.value(
              value: vibrationCubit,
              child: AlarmRingingScreen(
                alarmId: scanAlarm.uID,
                alarmRepository: repo,
                audioService: AlarmAudioService(scheduler),
                coordinator: coordinator,
                initialChallengeType: 'scan',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      // Flush the deferred scan-challenge library load and screen init.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      final popScope = tester
          .widgetList<PopScope<dynamic>>(find.byType(PopScope<dynamic>))
          .first;
      expect(popScope.canPop, isFalse);
      expect(scheduler.startedIds, contains(scanAlarm.uID));

      await coordinator.dispose();
    },
  );
}

class _InMemoryStorageService implements StorageService {
  final Map<String, Object?> _data = {};

  @override
  T? getValue<T>(String key) {
    final value = _data[key];
    return value is T ? value : null;
  }

  @override
  Future<void> setValue(String key, Object? value) async => _data[key] = value;

  @override
  Future<void> removeValue(String key) async => _data.remove(key);
}

class _FakeAlarmScheduler implements AlarmScheduler {
  _FakeAlarmScheduler({this.activeAlarm});

  final ActiveRingingAlarm? activeAlarm;
  final StreamController<AlarmBridgeEvent> _controller =
      StreamController<AlarmBridgeEvent>.broadcast();
  final List<String> startedIds = [];
  final List<String> stoppedIds = [];
  final List<String> completedIds = [];

  @override
  Stream<AlarmBridgeEvent> get events => _controller.stream;

  @override
  Future<bool> cancelAlarm(String alarmId) async => true;

  @override
  Future<bool> completeAlarmChallenge({required String alarmId}) async {
    completedIds.add(alarmId);
    return true;
  }

  @override
  Future<ActiveRingingAlarm?> getActiveRingingAlarm() async => activeAlarm;

  @override
  Future<bool> scheduleAlarm(AlarmConfig alarm) async => true;

  @override
  Future<bool> startRingingAudio({
    required String alarmId,
    String? soundId,
  }) async {
    startedIds.add(alarmId);
    return true;
  }

  @override
  Future<bool> stopRingingAudio({required String alarmId}) async {
    stoppedIds.add(alarmId);
    return true;
  }

  @override
  Future<void> syncAllAlarms(List<AlarmConfig> alarms) async {}
}
