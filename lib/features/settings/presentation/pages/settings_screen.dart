import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/localization/localization_cubit.dart';
import 'package:ai_alarm/core/theme/theme_cubit.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_preferences_repository.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_dialogs.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadBadge,
        ShadButton,
        ShadCard,
        ShadItem,
        ShadItemGroup,
        ShadItemMedia,
        ShadItemSeparator,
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
        appBar: AppBar(title: Text(localizations.settingsTitle)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      _AppearanceSection(),
                      _LanguageSection(),
                      _SoundAndVibrationSection(),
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
        padding: const EdgeInsets.only(top: 12),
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
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  const Icon(LucideIcons.laptop, size: 15),
                  Text(localizations.themeModeSystem),
                ],
              ),
            ),
            ShadToggleGroupItem(
              value: ThemeMode.light,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  const Icon(LucideIcons.sun, size: 15),
                  Text(localizations.themeModeLight),
                ],
              ),
            ),
            ShadToggleGroupItem(
              value: ThemeMode.dark,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  const Icon(LucideIcons.moon, size: 15),
                  Text(localizations.themeModeDark),
                ],
              ),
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
      title: Text(localizations.languageLabel, style: theme.textTheme.large),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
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
              child: Text(localizations.systemDefaultLanguage),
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
      'fr' => 'Français',
      _ => locale.languageCode.toUpperCase(),
    };
  }
}

class _SoundAndVibrationSection extends StatefulWidget {
  const _SoundAndVibrationSection();

  @override
  State<_SoundAndVibrationSection> createState() =>
      _SoundAndVibrationSectionState();
}

class _SoundAndVibrationSectionState extends State<_SoundAndVibrationSection> {
  late int _patternCount;
  late int _customPatternCount;
  late bool _fadeInEnabled;

  @override
  void initState() {
    super.initState();
    _refreshPatternStats();
    _fadeInEnabled = context.read<AlarmPreferencesRepository>().fadeInEnabled;
  }

  void _refreshPatternStats() {
    final patterns = context.read<VibrationRepository>().getPatterns();
    _patternCount = patterns.length;
    _customPatternCount = patterns.where((p) => p.isCustom).length;
  }

  Future<void> _setFadeInEnabled(bool enabled) async {
    setState(() => _fadeInEnabled = enabled);
    await context.read<AlarmPreferencesRepository>().setFadeInEnabled(enabled);
  }

  Future<void> _openVibrations() async {
    await context.push('/vibrations');
    if (!mounted) return;
    setState(_refreshPatternStats);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return ShadCard(
      title: Text(
        localizations.settingsSoundAndVibration,
        style: theme.textTheme.large,
      ),
      description: Text(localizations.settingsSoundAndVibrationDescription),
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.border),
            borderRadius: theme.radius,
          ),
          child: ShadItemGroup(
            children: [
              BlocSelector<RingtoneBloc, RingtoneState, String?>(
                selector: (state) => state is RingtoneLoaded
                    ? state.defaultRingtone?.name
                    : null,
                builder: (context, defaultName) {
                  return ShadItem(
                    link: true,
                    onPressed: () => context.push('/ringtones'),
                    media: const ShadItemMedia.icon(
                      child: Icon(LucideIcons.music),
                    ),
                    title: Text(localizations.settingsRingtones),
                    description: Text(
                      localizations.settingsRingtonesDescription,
                    ),
                    actions: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        if (defaultName != null)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 130),
                            child: ShadBadge.secondary(
                              child: Text(
                                defaultName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: theme.colorScheme.mutedForeground,
                        ),
                      ],
                    ),
                  );
                },
              ),
              const ShadItemSeparator(),
              BlocBuilder<VibrationCubit, bool>(
                builder: (context, enabled) {
                  return ShadItem(
                    onPressed: () =>
                        context.read<VibrationCubit>().setEnabled(!enabled),
                    media: ShadItemMedia.icon(
                      child: Icon(
                        LucideIcons.vibrate,
                        color: enabled
                            ? theme.colorScheme.foreground
                            : theme.colorScheme.mutedForeground,
                      ),
                    ),
                    title: Text(localizations.vibrationEnabledTitle),
                    description: Text(
                      localizations.vibrationEnabledDescription,
                    ),
                    actions: ShadSwitch(
                      value: enabled,
                      onChanged: (value) =>
                          context.read<VibrationCubit>().setEnabled(value),
                    ),
                  );
                },
              ),
              const ShadItemSeparator(),
              ShadItem(
                link: true,
                onPressed: _openVibrations,
                media: const ShadItemMedia.icon(
                  child: Icon(LucideIcons.activity),
                ),
                title: Text(localizations.settingsVibrations),
                description: Text(
                  localizations.settingsVibrationPatternsCount(_patternCount),
                ),
                actions: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    if (_customPatternCount > 0)
                      ShadBadge.outline(child: Text('+$_customPatternCount')),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ],
                ),
              ),
              const ShadItemSeparator(),
              ShadItem(
                onPressed: () => _setFadeInEnabled(!_fadeInEnabled),
                media: ShadItemMedia.icon(
                  child: Icon(
                    LucideIcons.volume1,
                    color: _fadeInEnabled
                        ? theme.colorScheme.foreground
                        : theme.colorScheme.mutedForeground,
                  ),
                ),
                title: Text(localizations.settingsAlarmFadeIn),
                description: Text(localizations.settingsAlarmFadeInDescription),
                actions: ShadSwitch(
                  value: _fadeInEnabled,
                  onChanged: _setFadeInEnabled,
                ),
              ),
            ],
          ),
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
        localizations.settingsDangerZone,
        style: theme.textTheme.large,
      ),
      description: Text(localizations.settingsDeleteAllAlarmsDescription),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ShadButton.destructive(
            leading: const Icon(LucideIcons.trash2, size: 16),
            onPressed: () => _deleteAllAlarms(context),
            child: Text(localizations.settingsDeleteAllAlarms),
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr.alarmDeleteFailed)));
    }
  }
}
