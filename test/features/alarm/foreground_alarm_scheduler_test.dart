import 'package:ai_alarm/app/router.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_audio_service.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_coordinator.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/foreground_alarm_scheduler.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/math_challenge_screen.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;

import 'fake_alarm_repository.dart';

void main() {
  testWidgets('skips hidden alarms and pauses playback when hidden', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 14, 7, 59, 59);
    var visible = true;
    var playing = false;
    final scheduler = WebForegroundAlarmScheduler(
      play: (_) async => playing = true,
      stop: () => playing = false,
      isVisible: () => visible,
      now: () => now,
    );
    addTearDown(scheduler.dispose);
    const skipped = AlarmConfig(hour: 8, minute: 0);
    const upcoming = AlarmConfig(hour: 8, minute: 1);
    await scheduler.syncAllAlarms([skipped, upcoming]);

    visible = false;
    scheduler.visibilityChanged();
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    visible = true;
    scheduler.visibilityChanged();
    expect(await scheduler.getActiveRingingAlarm(), isNull);

    now = now.add(const Duration(seconds: 59));
    await tester.pump(const Duration(seconds: 59));
    expect((await scheduler.getActiveRingingAlarm())?.alarmId, upcoming.uID);
    expect(await scheduler.startRingingAudio(alarmId: upcoming.uID), isTrue);
    expect(playing, isTrue);

    visible = false;
    scheduler.visibilityChanged();
    expect(playing, isFalse);
    visible = true;
    scheduler.visibilityChanged();
    expect(playing, isTrue);
    scheduler.leaveRingingRoute(upcoming.uID);
    expect(playing, isFalse);
    expect(await scheduler.getActiveRingingAlarm(), isNull);
  });

  testWidgets('a scheduled alarm opens the existing math challenge', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 14, 7, 59, 59);
    const alarm = AlarmConfig(
      hour: 8,
      minute: 0,
      challenges: [AlarmMathChallenge(id: 'demo-math')],
    );
    final played = <String>[];
    final scheduler = WebForegroundAlarmScheduler(
      play: (alarm) async => played.add(alarm.uID),
      stop: () {},
      isVisible: () => true,
      now: () => now,
    );
    final repo = FakeAlarmRepository([alarm]);
    late final GoRouter router;
    final coordinator = AlarmCoordinator(
      scheduler: scheduler,
      alarmRepository: repo,
      onAlarmActivated: (active) =>
          router.go('/ringing/${Uri.encodeComponent(active.alarmId)}'),
    );
    router = generateRouterConfig(
      alarmRepository: repo,
      alarmAudioService: AlarmAudioService(scheduler),
      alarmCoordinator: coordinator,
      foregroundScheduler: scheduler,
    );
    final vibration = VibrationRepository(_MemoryStorage());
    final vibrationCubit = VibrationCubit(vibration);
    final overview = AlarmOverviewBloc(alarmRepository: repo)
      ..add(const AlarmOverviewStarted());
    addTearDown(() async {
      router.dispose();
      await coordinator.dispose();
      await scheduler.dispose();
      await overview.close();
      await vibrationCubit.close();
    });

    await tester.pumpWidget(
      RepositoryProvider.value(
        value: vibration,
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: overview),
            BlocProvider.value(value: vibrationCubit),
          ],
          child: ShadApp.router(
            theme: AppTheme.light,
            localizationsDelegates: const [AppLocalizations.delegate],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await coordinator.initialize();
    await scheduler.scheduleAlarm(alarm);
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(played, [alarm.uID]);
    expect(find.byType(MathChallengeScreen), findsOneWidget);

    final expression = tester
        .widget<Text>(find.textContaining(' = ?'))
        .data!
        .split(' ');
    final a = int.parse(expression[0]);
    final b = int.parse(expression[2]);
    final answer = switch (expression[1]) {
      '+' => a + b,
      '−' => a - b,
      '×' => a * b,
      '÷' => a ~/ b,
      _ => throw StateError('Unknown math operation'),
    };
    await tester.tap(find.text('$answer'));
    await tester.pumpAndSettle();
    expect(await scheduler.getActiveRingingAlarm(), isNull);
    expect(find.byType(MathChallengeScreen), findsNothing);
    expect((await repo.getAlarm(alarm.uID))?.isEnabled, isFalse);
  });
}

class _MemoryStorage implements StorageService {
  @override
  T? getValue<T>(String key) => null;

  @override
  Future<void> setValue(String key, Object? value) async {}

  @override
  Future<void> removeValue(String key) async {}
}
