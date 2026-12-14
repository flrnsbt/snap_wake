@TestOn('vm')
import 'dart:io';

import 'package:ai_alarm/core/localization/localization_cubit.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory testDirectory;
  late Box<dynamic> preferencesBox;
  late StorageService storageService;

  setUpAll(() async {
    testDirectory = await Directory.systemTemp.createTemp('ai_alarm_hive');
    Hive.init(testDirectory.path);
    preferencesBox = await Hive.openBox<dynamic>('preferences');
    storageService = StorageService(preferencesBox);
  });

  setUp(() async {
    await preferencesBox.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await testDirectory.delete(recursive: true);
  });

  group('StorageService', () {
    test('saves and reads local preferences', () async {
      await storageService.setValue('test-preference', 'saved-value');

      expect(storageService.getValue<String>('test-preference'), 'saved-value');
    });
  });

  group('LocalizationCubit', () {
    late LocalizationCubit cubit;

    setUp(() {
      cubit = LocalizationCubit(LocalizationRepository(storageService));
    });

    tearDown(() async {
      await cubit.close();
    });

    test('uses the system locale by default', () {
      expect(cubit.state, isNull);
    });

    test('uses an optional initial locale', () {
      cubit = LocalizationCubit(
        LocalizationRepository(
          storageService,
          initialLocale: const Locale('en'),
        ),
      );

      expect(cubit.state, const Locale('en'));
    });

    test('updates to and persists a supported locale', () async {
      const locale = Locale('en');

      await cubit.setLocale(locale);

      expect(cubit.state, locale);
      expect(LocalizationRepository(storageService).locale, locale);
    });

    test('ignores unsupported locales', () async {
      await cubit.setLocale(const Locale('de'));

      expect(cubit.state, isNull);
      expect(LocalizationRepository(storageService).locale, isNull);
    });

    test('returns to the system locale when cleared', () async {
      await cubit.setLocale(const Locale('en'));
      await cubit.setLocale(null);

      expect(cubit.state, isNull);
      expect(LocalizationRepository(storageService).locale, isNull);
    });

    test('restores a persisted locale when recreated', () async {
      await cubit.setLocale(const Locale('en'));
      await cubit.close();
      cubit = LocalizationCubit(LocalizationRepository(storageService));

      expect(cubit.state, const Locale('en'));
    });
  });
}
