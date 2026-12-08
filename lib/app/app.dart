import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;

import '../core/localization/localization_cubit.dart';

class AIAlarm extends StatelessWidget {
  const AIAlarm({
    super.key,
    required this.routerConfig,
    required this.localizationRepository,
    required this.themeRepository,
    required this.alarmRepository,
  });

  final GoRouter routerConfig;
  final LocalizationRepository localizationRepository;
  final ThemeRepository themeRepository;
  final AlarmRepository alarmRepository;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => LocalizationCubit(localizationRepository)),
        BlocProvider(create: (_) => ThemeCubit(themeRepository)),
        BlocProvider(
          create: (_) =>
              AlarmOverviewBloc(alarmRepository: alarmRepository)
                ..add(const AlarmOverviewStarted()),
        ),
      ],
      child: BlocBuilder<LocalizationCubit, Locale?>(
        builder: (context, locale) => BlocBuilder<ThemeCubit, ThemeMode>(
          builder: (context, themeMode) {
            return ShadApp.router(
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
    );
  }
}
