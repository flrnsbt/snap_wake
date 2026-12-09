import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/repositories/registered_object_repository.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_config_screen.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;

import 'fake_alarm_repository.dart';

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

class _FakeRingtoneRepository implements RingtoneRepository {
  @override
  Future<Ringtone> addCustomRingtone({
    required String name,
    required Uint8List bytes,
    int? trimStartMs,
    int? trimEndMs,
  }) async =>
      Ringtone(id: 'custom_$name', name: name, isCustom: true);

  @override
  Future<Uint8List> audioBytes(Ringtone ringtone) async => Uint8List(0);

  @override
  Future<void> deleteRingtone(String id) async {}

  @override
  Future<String?> getDefaultRingtoneID() async => 'builtin_classic';

  @override
  Future<List<Ringtone>> getRingtones() async => const [
        Ringtone(id: 'builtin_classic', name: 'Classic'),
      ];

  @override
  Future<void> setDefaultRingtone(String? id) async {}
}

void main() {
  String sampleBase64() =>
      base64Encode(img.encodeJpg(img.Image(width: 4, height: 4)));

  test(
    'RegisteredObjectRepository collects and deduplicates objects across saved items and alarms',
    () async {
      final imgA = sampleBase64();
      final storage = _InMemoryStorageService();
      final registeredRepo = RegisteredObjectRepository(storage);

      final savedSingle = AlarmScanChallenge(
        id: 'saved_1',
        name: 'Coffee mug',
        referenceImageBase64: imgA,
      );
      await registeredRepo.saveObject(savedSingle);

      final alarmMulti = AlarmScanChallenge(
        id: 'alarm_1',
        name: 'Coffee mug',
        referenceImageBase64: imgA,
        referenceImagesBase64: [imgA, imgA, imgA],
        detectedLabel: 'mug',
      );
      final alarmRepo = FakeAlarmRepository([
        AlarmConfig(hour: 7, minute: 30, challenges: [alarmMulti]),
      ]);

      final available = await registeredRepo.getAvailableObjects(
        alarmRepository: alarmRepo,
      );

      expect(available, hasLength(1));
      expect(available.single.shotCount, 3);
      expect(available.single.detectedLabel, 'mug');

      await registeredRepo.deleteObject(savedSingle);
      expect(registeredRepo.getSavedObjects(), isEmpty);
    },
  );

  testWidgets(
    'AlarmConfigScreen allows picking a registered object for a challenge',
    (tester) async {
      final imgA = sampleBase64();
      final storage = _InMemoryStorageService();
      final registeredRepo = RegisteredObjectRepository(storage);
      final savedMug = AlarmScanChallenge(
        id: 'saved_mug',
        name: 'Desk Lamp',
        referenceImageBase64: imgA,
        referenceImagesBase64: [imgA, imgA, imgA, imgA],
        detectedLabel: 'table lamp',
      );
      await registeredRepo.saveObject(savedMug);

      final alarmRepo = FakeAlarmRepository();
      final ringtoneRepo = _FakeRingtoneRepository();
      final vibrationRepo = VibrationRepository(storage);
      final ringtoneBloc = RingtoneBloc(ringtoneRepository: ringtoneRepo)
        ..add(const RingtoneStarted());
      final editBloc = AlarmEditBloc(alarmRepository: alarmRepo)
        ..add(const AlarmEditStarted());

      addTearDown(() async {
        await ringtoneBloc.close();
        await editBloc.close();
      });

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<AlarmRepository>.value(value: alarmRepo),
            RepositoryProvider<RegisteredObjectRepository>.value(
              value: registeredRepo,
            ),
            RepositoryProvider<RingtoneRepository>.value(value: ringtoneRepo),
            RepositoryProvider<VibrationRepository>.value(value: vibrationRepo),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: ringtoneBloc),
              BlocProvider.value(value: editBloc),
            ],
            child: ShadApp(
              theme: AppTheme.light,
              localizationsDelegates: const [AppLocalizations.delegate],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const AlarmConfigScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to Add challenge and open challenge picker.
      await tester.ensureVisible(find.text('Add challenge'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add challenge'));
      await tester.pumpAndSettle();

      // Choose Scan an object -> opens Registered Object picker since Desk Lamp exists.
      await tester.tap(find.text('Scan an object'));
      await tester.pumpAndSettle();

      expect(find.text('Choose an object'), findsOneWidget);
      expect(find.text('Scan new object'), findsOneWidget);
      expect(find.text('Desk Lamp'), findsOneWidget);
      expect(find.text('table lamp • 4 angles'), findsOneWidget);

      await tester.tap(find.text('Desk Lamp'));
      await tester.pumpAndSettle();

      final state = editBloc.state as AlarmEditReady;
      expect(state.alarm.challenges, hasLength(1));
      final added = state.alarm.challenges.single as AlarmScanChallenge;
      expect(added.name, 'Desk Lamp');
      expect(added.shotCount, 4);
      expect(added.id, isNot('saved_mug'));
    },
  );
}
