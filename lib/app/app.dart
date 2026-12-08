import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/theme/theme_mode.dart';
import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../core/localization/localization_cubit.dart';

class AIAlarm extends StatelessWidget {
  const AIAlarm({
    super.key,
    required this.routerConfig,
    required this.localizationRepository,
    required this.themeRepository,
  });

  final GoRouter routerConfig;
  final LocalizationRepository localizationRepository;
  final ThemeRepository themeRepository;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => LocalizationCubit(localizationRepository),
        ),
        BlocProvider(create: (_) => ThemeCubit(themeRepository)),
      ],
      child: BlocBuilder<LocalizationCubit, Locale?>(
        builder: (context, locale) => BlocBuilder<ThemeCubit, ThemeMode>(
          builder: (context, themeMode) {
            final appTheme = AppTheme.forMode(themeMode);

            return WidgetsApp.router(
              color: appTheme.color,
              textStyle: appTheme.textStyle,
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
