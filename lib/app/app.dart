import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/features/alarm/data/repositories/registered_object_repository.dart';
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

class SnapWake extends StatelessWidget {
  const SnapWake({
    super.key,
    required this.routerConfig,
    required this.localizationRepository,
    required this.themeRepository,
    required this.alarmRepository,
    this.registeredObjectRepository,
    required this.ringtoneRepository,
    required this.vibrationRepository,
  });

  final GoRouter routerConfig;
  final LocalizationRepository localizationRepository;
  final ThemeRepository themeRepository;
  final AlarmRepository alarmRepository;
  final RegisteredObjectRepository? registeredObjectRepository;
  final RingtoneRepository ringtoneRepository;
  final VibrationRepository vibrationRepository;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AlarmRepository>.value(value: alarmRepository),
        if (registeredObjectRepository != null)
          RepositoryProvider<RegisteredObjectRepository>.value(
            value: registeredObjectRepository!,
          ),
        RepositoryProvider<RingtoneRepository>.value(value: ringtoneRepository),
        RepositoryProvider<VibrationRepository>.value(
          value: vibrationRepository,
        ),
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
        child: BlocBuilder<LocalizationCubit, Locale?>(
          builder: (context, locale) => BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (context, themeMode) {
              return ShadApp.router(
                title: 'SnapWake',
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: themeMode,
                locale: locale,
                localizationsDelegates: const [AppLocalizations.delegate],
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: routerConfig,
              );
            },
          ),
        ),
      ),
    );
  }
}
