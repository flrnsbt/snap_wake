import 'package:ai_alarm/app/app.dart';
import 'package:ai_alarm/app/router.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/features/alarm/data/datasources/alarm_local_data_source.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_repository.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storageService = await StorageService.initialize();
  final alarmRepository = AlarmRepositoryImpl(AlarmLocalDataSource());
  final localizationRepository = LocalizationRepository(storageService);
  final themeRepository = ThemeRepository(storageService);
  final routerConfig = generateRouterConfig(alarmRepository: alarmRepository);
  runApp(
    AIAlarm(
      routerConfig: routerConfig,
      localizationRepository: localizationRepository,
      themeRepository: themeRepository,
      alarmRepository: alarmRepository,
    ),
  );
}
