import 'package:ai_alarm/core/localization/localization_cubit.dart';
import 'package:ai_alarm/core/utils/app_page_route.dart';
import 'package:ai_alarm/core/widgets/deferred_widget.dart';
import 'package:ai_alarm/features/alarm/alarm_feature.dart'
    deferred as alarm_feature;
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_audio_service.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_coordinator.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/foreground_alarm_scheduler.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_edit_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_overview_screen.dart';
import 'package:ai_alarm/features/donate/presentation/pages/donate_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/ringtone_settings_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/vibration_settings_screen.dart';
import 'package:ai_alarm/features/settings/presentation/pages/settings_screen.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show GlobalKey, NavigatorState;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

GoRouter generateRouterConfig({
  required AlarmRepository alarmRepository,
  required AlarmAudioService alarmAudioService,
  required AlarmCoordinator alarmCoordinator,
  WebForegroundAlarmScheduler? foregroundScheduler,
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  return GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: '/alarms',
    redirect: (context, state) {
      final queryParams = state.uri.queryParameters;
      final langCode = queryParams['lang'];
      if(langCode!= null && langCode.isNotEmpty){
        context.read<LocalizationCubit>().setLocale(Locale(langCode.toLowerCase()));
      }
      return null;
    },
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
        path: '/ringing/:alarmUID',
        redirect: foregroundScheduler == null
            ? null
            : (_, state) =>
                  foregroundScheduler.isRinging(
                    state.pathParameters['alarmUID']!,
                  )
                  ? null
                  : '/alarms',
        onExit: foregroundScheduler == null
            ? null
            : (_, state) {
                foregroundScheduler.leaveRingingRoute(
                  state.pathParameters['alarmUID']!,
                );
                return true;
              },
        pageBuilder: (context, state) {
          final alarmId = Uri.decodeComponent(
            state.pathParameters['alarmUID']!,
          );
          final challengeType = state.uri.queryParameters['challengeType'];
          return appPage(
            DeferredWidget(
              loader: alarm_feature.loadLibrary,
              builder: (_) => alarm_feature.AlarmRingingScreen(
                alarmId: alarmId,
                alarmRepository: alarmRepository,
                audioService: alarmAudioService,
                coordinator: alarmCoordinator,
                initialChallengeType: challengeType,
              ),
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
                child: DeferredWidget(
                  loader: alarm_feature.loadLibrary,
                  builder: (_) => alarm_feature.AlarmConfigScreen(),
                ),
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
                  child: DeferredWidget(
                    loader: alarm_feature.loadLibrary,
                    builder: (_) => alarm_feature.AlarmConfigScreen(),
                  ),
                ),
                key: state.pageKey,
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: '/donate',
        pageBuilder: (context, state) =>
            appPage(const DonateScreen(), key: state.pageKey),
      ),
    ],
  );
}
