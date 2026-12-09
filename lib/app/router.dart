import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_config_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_overview_screen.dart';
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
}) {
  return GoRouter(
    initialLocation: '/alarms',
    routes: [
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/ringtones',
        builder: (context, state) => const RingtoneSettingsScreen(),
      ),
      GoRoute(
        path: '/vibrations',
        builder: (context, state) => const VibrationSettingsScreen(),
      ),
      GoRoute(
        path: '/camera',
        builder: (context, state) =>  CameraScreen(
          imageClassifierService: imageClassifierService,
          cameraService: cameraService,
        ),
      ),
      GoRoute(
        path: '/alarms',
        builder: (context, state) => const AlarmOverviewScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => BlocProvider(
              create: (_) =>
                  AlarmEditBloc(alarmRepository: alarmRepository)
                    ..add(const AlarmEditStarted()),
              child: const AlarmConfigScreen(),
            ),
          ),
          GoRoute(
            path: ':alarmUID',
            builder: (context, state) {
              final alarmUID = state.pathParameters['alarmUID']!;
              final initialConfig = state.extra as AlarmConfig?;

              return BlocProvider(
                create: (_) => AlarmEditBloc(
                  alarmRepository: alarmRepository,
                  alarmUID: alarmUID,
                  initialConfig: initialConfig,
                )..add(const AlarmEditStarted()),
                child: const AlarmConfigScreen(),
              );
            },
          ),
        ],
      ),
    ],
  );
}
