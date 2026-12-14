import 'dart:typed_data';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_cubit.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_preferences_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/challenge_pin_service.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:ai_alarm/features/settings/presentation/pages/settings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ListView;
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp, ShadSwitch;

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

class _FakeAlarmRepository implements AlarmRepository {
  @override
  Future<void> deleteAlarm(String uID) async {}

  @override
  Future<void> deleteAllAlarms() async {}

  @override
  Future<AlarmConfig?> getAlarm(String uID) async => null;

  @override
  Future<List<AlarmConfig>> getAlarms() async => const [];

  @override
  Future<AlarmConfig> saveAlarm(
    AlarmConfig alarm, {
    String? previousUID,
  }) async => alarm;
}

class _FakeRingtoneRepository implements RingtoneRepository {
  @override
  Future<Ringtone> addCustomRingtone({
    required String name,
    required Uint8List bytes,
    int? trimStartMs,
    int? trimEndMs,
  }) async => Ringtone(id: 'custom_$name', name: name, isCustom: true);

  @override
  Future<Uint8List> audioBytes(Ringtone ringtone) async => Uint8List(0);

  @override
  Future<void> deleteRingtone(String id) async {}

  @override
  Future<String?> getDefaultRingtoneID() async => 'builtin_chime';

  @override
  Future<List<Ringtone>> getRingtones() async => const [
    Ringtone(id: 'builtin_classic', name: 'Classic'),
    Ringtone(id: 'builtin_chime', name: 'Chime'),
  ];

  @override
  Future<void> setDefaultRingtone(String? id) async {}
}

class _FakeVibrationRepository implements VibrationRepository {
  bool _enabled = true;
  String? _defaultPatternId;
  final List<VibrationPattern> _custom = [];

  @override
  bool get enabled => _enabled;

  @override
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
  }

  @override
  String? get defaultPatternId => _defaultPatternId;

  @override
  Future<void> setDefaultPattern(String id) async {
    _defaultPatternId = id;
  }

  @override
  List<VibrationPattern> getPatterns() => [
    ...VibrationRepository.builtinPatterns,
    ..._custom,
  ];

  @override
  VibrationPattern resolvePattern(String? id) {
    if (id != null) {
      for (final pattern in getPatterns()) {
        if (pattern.id == id) return pattern;
      }
    }
    return VibrationRepository.builtinPatterns.first;
  }

  @override
  Future<void> saveCustomPattern(VibrationPattern pattern) async {
    _custom.removeWhere((p) => p.id == pattern.id);
    _custom.add(pattern);
  }

  @override
  Future<void> deleteCustomPattern(String id) async {
    _custom.removeWhere((p) => p.id == id);
  }
}

class _FakeChallengePinService extends ChallengePinService {
  @override
  Future<bool> hasPin() async => false;
}

void main() {
  testWidgets(
    'SettingsScreen shows Sound & Vibration section and toggles vibration',
    (tester) async {
      final storage = _InMemoryStorageService();
      final alarmRepo = _FakeAlarmRepository();
      final ringtoneRepo = _FakeRingtoneRepository();
      final vibrationRepo = _FakeVibrationRepository();

      final ringtoneBloc = RingtoneBloc(ringtoneRepository: ringtoneRepo)
        ..add(const RingtoneStarted());
      final vibrationCubit = VibrationCubit(vibrationRepo);
      final themeCubit = ThemeCubit(ThemeRepository(storage));
      final localizationCubit = LocalizationCubit(
        LocalizationRepository(storage),
      );
      final overviewBloc = AlarmOverviewBloc(alarmRepository: alarmRepo);

      addTearDown(() async {
        await ringtoneBloc.close();
        await vibrationCubit.close();
        await themeCubit.close();
        await localizationCubit.close();
        await overviewBloc.close();
      });

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<AlarmRepository>.value(value: alarmRepo),
            RepositoryProvider<RingtoneRepository>.value(value: ringtoneRepo),
            RepositoryProvider<VibrationRepository>.value(value: vibrationRepo),
            RepositoryProvider<AlarmPreferencesRepository>.value(
              value: AlarmPreferencesRepository(storage),
            ),
            RepositoryProvider<ChallengePinService>.value(
              value: _FakeChallengePinService(),
            ),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: themeCubit),
              BlocProvider.value(value: localizationCubit),
              BlocProvider.value(value: overviewBloc),
              BlocProvider.value(value: ringtoneBloc),
              BlocProvider.value(value: vibrationCubit),
            ],
            child: ShadApp(
              theme: AppTheme.light,
              localizationsDelegates: const [AppLocalizations.delegate],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SettingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sound & vibration'), findsOneWidget);
      expect(find.text('Ringtones'), findsOneWidget);
      expect(find.text('Chime'), findsOneWidget);
      expect(find.text('Alarm vibration'), findsOneWidget);
      expect(find.text('Vibrations'), findsOneWidget);
      expect(find.text('4 patterns available'), findsOneWidget);

      expect(vibrationCubit.state, isTrue);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ShadSwitch).first);
      await tester.pumpAndSettle();

      expect(vibrationCubit.state, isFalse);
      expect(vibrationRepo.enabled, isFalse);
    },
  );
}
