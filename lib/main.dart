import 'package:ai_alarm/app/app.dart';
import 'package:ai_alarm/app/router.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/features/alarm/data/datasources/alarm_local_data_source.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/ringtone/data/datasources/ringtone_local_data_source.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storageService = await StorageService.initialize();
  final alarmRepository = AlarmRepositoryImpl(AlarmLocalDataSource());
  final localizationRepository = LocalizationRepository(storageService);
  final themeRepository = ThemeRepository(storageService);
  final ringtoneRepository = RingtoneRepositoryImpl(
    RingtoneLocalDataSource(),
  );
  final vibrationRepository = VibrationRepository(storageService);
  final ringtoneBloc = RingtoneBloc(ringtoneRepository: ringtoneRepository)
    ..add(const RingtoneStarted());
  final vibrationCubit = VibrationCubit(vibrationRepository);
  final routerConfig = generateRouterConfig(alarmRepository: alarmRepository);
  runApp(
    AIAlarm(
      routerConfig: routerConfig,
      localizationRepository: localizationRepository,
      themeRepository: themeRepository,
      alarmRepository: alarmRepository,
      ringtoneRepository: ringtoneRepository,
      vibrationRepository: vibrationRepository,
      ringtoneBloc: ringtoneBloc,
      vibrationCubit: vibrationCubit,
    ),
  );
}
