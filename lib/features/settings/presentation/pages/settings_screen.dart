import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_cubit.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadButton,
        ShadCard,
        ShadSwitch,
        ShadTheme,
        ShadToggleGroup,
        ShadToggleGroupItem;

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return MaxWidth(
      child: Scaffold(
        appBar: AppBar(
          title: Text(localizations.settingsTitle),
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
                    children: const [
                      _AppearanceSection(),
                      _LanguageSection(),
                      _SoundSection(),
                      _DangerSection(),
                    ],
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
    final localizations = context.tr;
    final theme = ShadTheme.of(context);
    final themeMode = context.select<ThemeCubit, ThemeMode>(
      (cubit) => cubit.state,
    );

    return ShadCard(
      title: Text(
        localizations.settingsAppearance,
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
                localizations.themeModeSystem,
              ),
            ),
            ShadToggleGroupItem(
              value: ThemeMode.light,
              child: Text(localizations.themeModeLight),
            ),
            ShadToggleGroupItem(
              value: ThemeMode.dark,
              child: Text(localizations.themeModeDark),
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
    final localizations = context.tr;
    final theme = ShadTheme.of(context);
    final locale = context.select<LocalizationCubit, Locale?>(
      (cubit) => cubit.state,
    );
    final currentValue = locale?.languageCode ?? _systemValue;

    return ShadCard(
      title: Text(
        localizations.languageLabel,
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
                localizations.systemDefaultLanguage,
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

class _SoundSection extends StatelessWidget {
  const _SoundSection();

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return ShadCard(
      title: Text(
        localizations.settingsRingtones,
        style: theme.textTheme.large,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BlocSelector<RingtoneBloc, RingtoneState, String?>(
              selector: (state) => state is RingtoneLoaded
                  ? state.defaultRingtone?.name
                  : null,
              builder: (context, defaultName) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.music),
                  title: Text(
                    localizations.settingsRingtones,
                  ),
                  subtitle: defaultName == null
                      ? null
                      : Text(defaultName),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => context.push('/ringtones'),
                );
              },
            ),
            BlocBuilder<VibrationCubit, bool>(
              builder: (context, enabled) => ShadSwitch(
                value: enabled,
                onChanged: (value) =>
                    context.read<VibrationCubit>().setEnabled(value),
                label: Text(
                  localizations.settingsVibration,
                ),
              ),
            ),
            Builder(
              builder: (context) {
                final patternCount = context
                    .read<VibrationRepository>()
                    .getPatterns()
                    .length;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.vibrate),
                  title: Text(
                    localizations.settingsVibrations,
                  ),
                  subtitle: Text('$patternCount'),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => context.push('/vibrations'),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DangerSection extends StatelessWidget {
  const _DangerSection();

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return ShadCard(
      title: Text(
        localizations.settingsDeleteAllAlarms,
        style: theme.textTheme.large,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ShadButton.destructive(
          onPressed: () => _deleteAllAlarms(context),
          child: Text(
            localizations.settingsDeleteAllAlarms,
          ),
        ),
      ),
    );
  }

  Future<void> _deleteAllAlarms(BuildContext context) async {
    if (!await confirmDeleteAllAlarms(context) || !context.mounted) return;
    try {
      await context.read<AlarmRepository>().deleteAllAlarms();
      if (!context.mounted) return;
      context.read<AlarmOverviewBloc>().add(
        const AlarmOverviewRefreshRequested(),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr.alarmDeleteFailed,
          ),
        ),
      );
    }
  }
}
