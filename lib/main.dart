import 'dart:async';

import 'package:ai_alarm/app/app.dart';
import 'package:ai_alarm/app/router.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/core/services/file_fetch_service/file_fetch_service.dart';
import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/core/services/quick_actions_service.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/core/utils/extensions/as_extension.dart';
import 'package:ai_alarm/features/alarm/data/datasources/alarm_local_data_source.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_preferences_repository.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/data/repositories/challenge_attempt_store.dart';
import 'package:ai_alarm/features/alarm/data/repositories/registered_object_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_audio_service.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_coordinator.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';
import 'package:ai_alarm/features/alarm/data/services/challenge_pin_service.dart';
import 'package:ai_alarm/features/alarm/data/services/permissions_monitor.dart';
import 'package:ai_alarm/features/ringtone/data/datasources/ringtone_local_data_source.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/data/services/custom_sound_file_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'features/alarm/data/services/alarm_scheduler/alarm_scheduler.dart';

Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  final challengePinService = ChallengePinService();
  late final StorageService storageService;
  await Future.wait([
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    StorageService.initialize(
      onFreshStorage: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? challengePinService.discardPinFromPreviousInstall
          : null,
    ).then((s) => storageService = s),
  ]);
  final fileFetchService = FileFetchService();

  final quickActionsService = QuickActionsService();
  final permissionService = PermissionService();
  final vibrationRepository = VibrationRepository(storageService);
  final alarmPreferencesRepository = AlarmPreferencesRepository(storageService);
  final ringtoneLocalDataSource = RingtoneLocalDataSource();
  final ringtoneRepository = RingtoneRepositoryImpl(
    ringtoneLocalDataSource,
    fileFetchService,
  );
  final customSoundStore = CustomSoundFileStore(ringtoneRepository);

  final AlarmScheduler alarmScheduler = createAlarmScheduler(
    ringtones: ringtoneRepository,
    preferences: alarmPreferencesRepository,
    permissionService: permissionService,
    vibrationRepository: vibrationRepository,
    customSoundPathResolver: customSoundStore.pathForSoundId,
  );
  final alarmAudioService = AlarmAudioService(alarmScheduler);
  final alarmLocalDataSource = AlarmLocalDataSource();
  final alarmRepository = AlarmRepositoryImpl(
    alarmLocalDataSource,
    ringtoneRepository,
    scheduler: alarmScheduler,
  );
  final registeredObjectRepository = RegisteredObjectRepository(storageService);
  final challengeAttemptStore = ChallengeAttemptStore(storageService);
  final localizationRepository = LocalizationRepository(storageService);
  final themeRepository = ThemeRepository(storageService);
  late final GoRouter routerConfig;
  final AlarmCoordinator alarmCoordinator = AlarmCoordinator(
    scheduler: alarmScheduler,
    alarmRepository: alarmRepository,
    onAlarmActivated: (active) {
      final encodedId = Uri.encodeComponent(active.alarmId);
      final challengeQuery = active.challengeType != null
          ? '?challengeType=${Uri.encodeComponent(active.challengeType!)}'
          : '';
      routerConfig.go('/ringing/$encodedId$challengeQuery');
    },
  );
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  routerConfig = generateRouterConfig(
    alarmRepository: alarmRepository,
    alarmAudioService: alarmAudioService,
    alarmCoordinator: alarmCoordinator,
    foregroundScheduler: alarmScheduler.as(),
    navigatorKey: rootNavigatorKey,
  );

  final permissionsMonitor = PermissionsMonitor(
    permissionService: permissionService,
    alarmRepository: alarmRepository,
    navigatorKey: rootNavigatorKey,
  );

  final alarms = await alarmRepository.getAlarms();
  await Future.wait(
    [
      fileFetchService.ensureFilePath(ObjectEmbeddingService.modelFile),
      if (!kIsWeb)
        for (final alarm in alarms)
          if (alarm.ringtoneId != null)
            ringtoneRepository.ensureDownloaded(alarm.ringtoneId!),
    ].whereType()
  );

  await alarmScheduler.syncAllAlarms(alarms);
  FlutterNativeSplash.remove();
  runApp(
    SnapWake(
      routerConfig: routerConfig,
      localizationRepository: localizationRepository,
      themeRepository: themeRepository,
      alarmRepository: alarmRepository,
      registeredObjectRepository: registeredObjectRepository,
      challengePinService: challengePinService,
      challengeAttemptStore: challengeAttemptStore,
      alarmPreferencesRepository: alarmPreferencesRepository,
      ringtoneRepository: ringtoneRepository,
      vibrationRepository: vibrationRepository,
      permissionService: permissionService,
      alarmScheduler: alarmScheduler,
      alarmAudioService: alarmAudioService,
      alarmCoordinator: alarmCoordinator,
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(alarmCoordinator.initialize());
    unawaited(permissionsMonitor.initialize());
    if (!kIsWeb) {
      unawaited(quickActionsService.initialize(routerConfig));
    }
  });
}
