import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_config_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_overview_screen.dart';
import 'package:ai_alarm/features/camera/presentation/pages/camera_screen.dart';
import 'package:ai_alarm/features/settings/presentation/pages/settings_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

GoRouter generateRouterConfig({
  required AlarmRepository  alarmRepository,
}) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: 'camera',
        builder: (context, state) => const CameraScreen(),
      ),
      GoRoute(
        path: 'alarms',
        builder: (context, state) => const AlarmOverviewScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => const AlarmConfigScreenBuilder.create(),
          ),
          GoRoute(
            path: 'edit',
            builder: (context, state) {
              final alarmId = state.pathParameters['alarmId']!;
              final initialConfig = state.extra as AlarmConfig?;

              return BlocProvider(
                create: (_) => AlarmEditBloc(
                  alarmRepository: alarmRepository,
                  alarmId: alarmId,
                  initialConfig: initialConfig,
                ),
                child: const AlarmConfigScreen(),
              );
            },
          ),
        ],
      ),
    ],
  );
}
