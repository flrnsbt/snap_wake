import 'dart:io';

import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/theme/theme_mode.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory testDirectory;
  late Box<dynamic> preferencesBox;
  late StorageService storageService;

  setUpAll(() async {
    testDirectory = await Directory.systemTemp.createTemp('ai_alarm_theme');
    Hive.init(testDirectory.path);
    preferencesBox = await Hive.openBox<dynamic>('theme_preferences');
    storageService = StorageService(preferencesBox);
  });

  setUp(() async {
    await preferencesBox.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await testDirectory.delete(recursive: true);
  });

  group('ThemeCubit', () {
    late ThemeCubit cubit;

    setUp(() {
      cubit = ThemeCubit(ThemeRepository(storageService));
    });

    tearDown(() async {
      await cubit.close();
    });

    test('uses the system theme by default', () {
      expect(cubit.state, ThemeMode.system);
    });

    test('uses an optional initial theme mode', () async {
      await cubit.close();
      cubit = ThemeCubit(
        ThemeRepository(storageService, initialThemeMode: ThemeMode.light),
      );

      expect(cubit.state, ThemeMode.light);
    });

    test('updates and persists the theme mode', () async {
      await cubit.setThemeMode(ThemeMode.dark);

      expect(cubit.state, ThemeMode.dark);
      expect(ThemeRepository(storageService).themeMode, ThemeMode.dark);
    });

    test('restores a persisted theme mode when recreated', () async {
      await cubit.setThemeMode(ThemeMode.dark);
      await cubit.close();
      cubit = ThemeCubit(ThemeRepository(storageService));

      expect(cubit.state, ThemeMode.dark);
    });

    test(
      'falls back to the system theme for an invalid stored value',
      () async {
        await storageService.setValue('themeMode', 'invalid');

        expect(ThemeRepository(storageService).themeMode, ThemeMode.system);
      },
    );
  });

  group('AppTheme', () {
    test('resolves system mode from platform brightness', () {
      expect(
        AppTheme.forMode(ThemeMode.system, Brightness.light),
        AppTheme.light,
      );
      expect(
        AppTheme.forMode(ThemeMode.system, Brightness.dark),
        AppTheme.dark,
      );
    });

    test('uses the selected light or dark mode', () {
      expect(
        AppTheme.forMode(ThemeMode.light, Brightness.dark),
        AppTheme.light,
      );
      expect(AppTheme.forMode(ThemeMode.dark, Brightness.light), AppTheme.dark);
    });
  });
}
