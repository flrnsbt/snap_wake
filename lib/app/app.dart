import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_preferences_repository.dart';
import 'package:ai_alarm/features/alarm/data/repositories/challenge_attempt_store.dart';
import 'package:ai_alarm/features/alarm/data/repositories/registered_object_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_audio_service.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_coordinator.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';
import 'package:ai_alarm/features/alarm/data/services/challenge_pin_service.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;

import '../core/localization/localization_cubit.dart';
import '../core/web/parent_message_bridge.dart';

class SnapWake extends StatelessWidget {
  const SnapWake({
    super.key,
    required this.routerConfig,
    required this.localizationRepository,
    required this.themeRepository,
    required this.alarmRepository,
    required this.registeredObjectRepository,
    required this.challengePinService,
    required this.challengeAttemptStore,
    required this.alarmPreferencesRepository,
    required this.ringtoneRepository,
    required this.vibrationRepository,
    required this.permissionService,
    required this.alarmScheduler,
    required this.alarmAudioService,
    required this.alarmCoordinator,
  });

  final GoRouter routerConfig;
  final LocalizationRepository localizationRepository;
  final ThemeRepository themeRepository;
  final AlarmRepository alarmRepository;
  final RegisteredObjectRepository registeredObjectRepository;
  final ChallengePinService challengePinService;
  final ChallengeAttemptStore challengeAttemptStore;
  final AlarmPreferencesRepository alarmPreferencesRepository;
  final RingtoneRepository ringtoneRepository;
  final VibrationRepository vibrationRepository;
  final PermissionService permissionService;
  final AlarmScheduler alarmScheduler;
  final AlarmAudioService alarmAudioService;
  final AlarmCoordinator alarmCoordinator;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AlarmRepository>.value(value: alarmRepository),
        RepositoryProvider<RegisteredObjectRepository>.value(
          value: registeredObjectRepository,
        ),
        RepositoryProvider<ChallengePinService>.value(
          value: challengePinService,
        ),
        RepositoryProvider<ChallengeAttemptStore>.value(
          value: challengeAttemptStore,
        ),
        RepositoryProvider<AlarmPreferencesRepository>.value(
          value: alarmPreferencesRepository,
        ),
        RepositoryProvider<RingtoneRepository>.value(value: ringtoneRepository),
        RepositoryProvider<VibrationRepository>.value(
          value: vibrationRepository,
        ),
        RepositoryProvider<PermissionService>.value(value: permissionService),
        RepositoryProvider<AlarmScheduler>.value(value: alarmScheduler),
        RepositoryProvider<AlarmAudioService>.value(value: alarmAudioService),
        RepositoryProvider<AlarmCoordinator>.value(value: alarmCoordinator),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) => LocalizationCubit(localizationRepository),
          ),
          BlocProvider(create: (_) => ThemeCubit(themeRepository)),
          BlocProvider(
            create: (_) =>
                AlarmOverviewBloc(alarmRepository: alarmRepository)
                  ..add(const AlarmOverviewStarted()),
          ),
          BlocProvider(
            create: (_) =>
                RingtoneBloc(ringtoneRepository: ringtoneRepository)
                  ..add(const RingtoneStarted()),
          ),
          BlocProvider(create: (_) => VibrationCubit(vibrationRepository)),
        ],
        child: _ParentBridgeInitializer(
          child: BlocBuilder<LocalizationCubit, Locale?>(
            builder: (context, locale) => BlocBuilder<ThemeCubit, ThemeMode>(
              builder: (context, themeMode) {
                return ColoredBox(
                  color: AppTheme.fromThemeMode(themeMode).colorScheme.background,
                  child: ShadApp.router(
                    title: 'SnapWake',
                    theme: AppTheme.light,
                    darkTheme: AppTheme.dark,
                    themeMode: themeMode,
                    locale: locale,
                    localizationsDelegates: const [AppLocalizations.delegate],
                    supportedLocales: AppLocalizations.supportedLocales,
                    routerConfig: routerConfig,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Announces app readiness to the whitelisted parent page and applies locale
/// changes it sends back. No-ops on non-web builds.
class _ParentBridgeInitializer extends StatefulWidget {
  const _ParentBridgeInitializer({required this.child});

  final Widget child;

  @override
  State<_ParentBridgeInitializer> createState() =>
      _ParentBridgeInitializerState();
}

class _ParentBridgeInitializerState extends State<_ParentBridgeInitializer> {
  void Function()? _disposeBridge;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final localizationCubit = context.read<LocalizationCubit>();
      _disposeBridge = createParentMessageBridge(
        languageCode: localizationCubit.state?.languageCode,
        onLanguageCode: (code) =>
            localizationCubit.setLocale(Locale(code)),
      );
    });
  }

  @override
  void dispose() {
    _disposeBridge?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
