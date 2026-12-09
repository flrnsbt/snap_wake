import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/utils/app_page_route.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_audio_service.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_coordinator.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_config_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_overview_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_ringing_screen.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/pages/camera_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/ringtone_settings_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/vibration_settings_screen.dart';
import 'package:ai_alarm/features/settings/presentation/pages/settings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

GoRouter generateRouterConfig({
  required AlarmRepository alarmRepository,
  required ImageClassifierService imageClassifierService,
  required CameraService cameraService,
  AlarmAudioService? alarmAudioService,
  AlarmCoordinator? Function()? coordinatorResolver,
}) {
  return GoRouter(
    initialLocation: '/alarms',
    routes: [
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) =>
            appPage(const SettingsScreen(), key: state.pageKey),
      ),
      GoRoute(
        path: '/ringtones',
        pageBuilder: (context, state) =>
            appPage(const RingtoneSettingsScreen(), key: state.pageKey),
      ),
      GoRoute(
        path: '/vibrations',
        pageBuilder: (context, state) =>
            appPage(const VibrationSettingsScreen(), key: state.pageKey),
      ),
      GoRoute(
        path: '/camera',
        pageBuilder: (context, state) => appPage(
          CameraScreen(
            imageClassifierService: imageClassifierService,
            cameraService: cameraService,
          ),
          key: state.pageKey,
        ),
      ),
      GoRoute(
        path: '/ringing/:alarmUID',
        pageBuilder: (context, state) {
          final alarmId = Uri.decodeComponent(
            state.pathParameters['alarmUID']!,
          );
          final challengeType = state.uri.queryParameters['challengeType'];
          final coordinator =
              coordinatorResolver?.call() ?? context.read<AlarmCoordinator>();
          final audioService =
              alarmAudioService ?? context.read<AlarmAudioService>();
          return appPage(
            AlarmRingingScreen(
              alarmId: alarmId,
              alarmRepository: alarmRepository,
              audioService: audioService,
              coordinator: coordinator,
              cameraService: cameraService,
              initialChallengeType: challengeType,
              classifierService: imageClassifierService,
            ),
            key: state.pageKey,
          );
        },
      ),
      GoRoute(
        path: '/alarms',
        pageBuilder: (context, state) =>
            appPage(const AlarmOverviewScreen(), key: state.pageKey),
        routes: [
          GoRoute(
            path: 'new',
            pageBuilder: (context, state) => appPage(
              BlocProvider(
                create: (_) =>
                    AlarmEditBloc(alarmRepository: alarmRepository)
                      ..add(const AlarmEditStarted()),
                child: const AlarmConfigScreen(),
              ),
              key: state.pageKey,
            ),
          ),
          GoRoute(
            path: ':alarmUID',
            pageBuilder: (context, state) {
              final alarmUID = state.pathParameters['alarmUID']!;
              final initialConfig = state.extra as AlarmConfig?;

              return appPage(
                BlocProvider(
                  create: (_) => AlarmEditBloc(
                    alarmRepository: alarmRepository,
                    alarmUID: alarmUID,
                    initialConfig: initialConfig,
                  )..add(const AlarmEditStarted()),
                  child: const AlarmConfigScreen(),
                ),
                key: state.pageKey,
              );
            },
          ),
        ],
      ),
    ],
  );
}
