import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_cubit.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        ShadCard,
        ShadTheme,
        ShadToggleGroup,
        ShadToggleGroupItem;

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);

    return MaxWidth(
      child: Scaffold(
        appBar: AppBar(
          title: Text(localizations?.settingsTitle ?? 'Settings'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: const [_AppearanceSection(), _LanguageSection()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);
    final themeMode = context.watch<ThemeCubit>().state;

    return ShadCard(
      title: Text(
        localizations?.settingsAppearance ?? 'Appearance',
        style: theme.textTheme.large,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ShadToggleGroup<ThemeMode>(
          initialValue: themeMode,
          allowDeselection: false,
          onChanged: (mode) {
            if (mode != null) {
              context.read<ThemeCubit>().setThemeMode(mode);
            }
          },
          items: [
            ShadToggleGroupItem(
              value: ThemeMode.system,
              child: Text(
                localizations?.themeModeSystem ?? 'System',
              ),
            ),
            ShadToggleGroupItem(
              value: ThemeMode.light,
              child: Text(localizations?.themeModeLight ?? 'Light'),
            ),
            ShadToggleGroupItem(
              value: ThemeMode.dark,
              child: Text(localizations?.themeModeDark ?? 'Dark'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageSection extends StatelessWidget {
  const _LanguageSection();

  static const _systemValue = 'system';

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final theme = ShadTheme.of(context);
    final locale = context.watch<LocalizationCubit>().state;
    final currentValue = locale?.languageCode ?? _systemValue;

    return ShadCard(
      title: Text(
        localizations?.languageLabel ?? 'Language',
        style: theme.textTheme.large,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ShadToggleGroup<String>(
          initialValue: currentValue,
          allowDeselection: false,
          onChanged: (value) {
            if (value == null) return;
            context.read<LocalizationCubit>().setLocale(
              value == _systemValue ? null : Locale(value),
            );
          },
          items: [
            ShadToggleGroupItem(
              value: _systemValue,
              child: Text(
                localizations?.systemDefaultLanguage ?? 'System default',
              ),
            ),
            for (final supported in AppLocalizations.supportedLocales)
              ShadToggleGroupItem(
                value: supported.languageCode,
                child: Text(_localeLabel(supported)),
              ),
          ],
        ),
      ),
    );
  }

  String _localeLabel(Locale locale) {
    return switch (locale.languageCode) {
      'en' => 'English',
      _ => locale.languageCode.toUpperCase(),
    };
  }
}
