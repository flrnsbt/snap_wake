import 'package:ai_alarm/app/app.dart';
import 'package:ai_alarm/app/router.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/features/alarm/data/datasources/alarm_local_data_source.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/data/repositories/registered_object_repository.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/ringtone/data/datasources/ringtone_local_data_source.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storageService = await StorageService.initialize();
  final alarmRepository = AlarmRepositoryImpl(AlarmLocalDataSource());
  final registeredObjectRepository = RegisteredObjectRepository(storageService);
  final localizationRepository = LocalizationRepository(storageService);
  final themeRepository = ThemeRepository(storageService);
  final ringtoneRepository = RingtoneRepositoryImpl(
    RingtoneLocalDataSource(),
  );
  final vibrationRepository = VibrationRepository(storageService);
  final imageClassifierService = ImageClassifierService();
  final cameraService = CameraService();

  final routerConfig = generateRouterConfig(
    alarmRepository: alarmRepository,
    imageClassifierService: imageClassifierService,
    cameraService: cameraService,
  );
  runApp(
    AIAlarm(
      routerConfig: routerConfig,
      localizationRepository: localizationRepository,
      themeRepository: themeRepository,
      alarmRepository: alarmRepository,
      registeredObjectRepository: registeredObjectRepository,
      ringtoneRepository: ringtoneRepository,
      vibrationRepository: vibrationRepository,
    ),
  );
}
