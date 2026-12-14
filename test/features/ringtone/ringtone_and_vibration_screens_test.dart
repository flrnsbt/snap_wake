import 'dart:typed_data';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/ringtone_settings_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/vibration_pattern_edit_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/pages/vibration_settings_screen.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/vibration_timeline.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp, ShadDialog, ShadInput;

class _FakeRingtoneRepository implements RingtoneRepository {
  List<Ringtone> ringtones = const [
    Ringtone(id: 'builtin_classic', name: 'Classic'),
    Ringtone(id: 'builtin_chime', name: 'Chime'),
    Ringtone(
      id: 'custom_1',
      name: 'Morning Bird',
      isCustom: true,
      trimStartMs: 2000,
      trimEndMs: 12000,
    ),
  ];
  String? defaultID = 'custom_1';

  @override
  Future<Ringtone> addCustomRingtone({
    required String name,
    required Uint8List bytes,
    int? trimStartMs,
    int? trimEndMs,
  }) async => Ringtone(id: 'custom_$name', name: name, isCustom: true);

  @override
  Future<Uint8List> audioBytes(Ringtone ringtone) async => Uint8List(0);

  @override
  Future<void> deleteRingtone(String id) async {
    ringtones = [
      for (final r in ringtones)
        if (r.id != id) r,
    ];
    if (defaultID == id) defaultID = null;
  }

  @override
  Future<String?> getDefaultRingtoneID() async => defaultID;

  @override
  Future<List<Ringtone>> getRingtones() async => ringtones;

  @override
  Future<void> setDefaultRingtone(String? id) async {
    defaultID = id;
  }
}

class _FakeVibrationRepository implements VibrationRepository {
  _FakeVibrationRepository([List<VibrationPattern>? initialCustom])
    : _custom = List.of(initialCustom ?? const []);

  bool _enabled = true;
  String? _defaultPatternId;
  final List<VibrationPattern> _custom;

  @override
  bool get enabled => _enabled;

  @override
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
  }

  @override
  String? get defaultPatternId => _defaultPatternId;

  @override
  Future<void> setDefaultPattern(String id) async {
    _defaultPatternId = id;
  }

  @override
  List<VibrationPattern> getPatterns() => [
    ...VibrationRepository.builtinPatterns,
    ..._custom,
  ];

  @override
  VibrationPattern resolvePattern(String? id) {
    if (id != null) {
      for (final pattern in getPatterns()) {
        if (pattern.id == id) return pattern;
      }
    }
    return VibrationRepository.builtinPatterns.first;
  }

  @override
  Future<void> saveCustomPattern(VibrationPattern pattern) async {
    _custom.removeWhere((p) => p.id == pattern.id);
    _custom.add(pattern);
  }

  @override
  Future<void> deleteCustomPattern(String id) async {
    _custom.removeWhere((p) => p.id == id);
  }
}

void main() {
  testWidgets(
    'RingtoneSettingsScreen switches default to built-in and confirms custom delete with blur',
    (tester) async {
      final repo = _FakeRingtoneRepository();
      final bloc = RingtoneBloc(ringtoneRepository: repo)
        ..add(const RingtoneStarted());
      addTearDown(bloc.close);

      await tester.pumpWidget(
        RepositoryProvider<RingtoneRepository>.value(
          value: repo,
          child: BlocProvider.value(
            value: bloc,
            child: ShadApp(
              theme: AppTheme.light,
              localizationsDelegates: const [AppLocalizations.delegate],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const RingtoneSettingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Active default card & custom trim range.
      expect(find.text('Default ringtone'), findsOneWidget);
      expect(find.text('Morning Bird'), findsNWidgets(2));
      expect(find.text('0:02 – 0:12'), findsOneWidget);

      // Tap built-in ringtone to set it as default.
      await tester.tap(find.text('Classic'));
      await tester.pumpAndSettle();
      expect(repo.defaultID, 'builtin_classic');

      // Tap delete icon on custom ringtone -> blurred ShadDialog.alert.
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(ShadDialog), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        find.text('This will permanently delete this custom ringtone.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(repo.ringtones.any((r) => r.id == 'custom_1'), isFalse);
      expect(find.text('No ringtones yet.'), findsOneWidget);
    },
  );

  testWidgets(
    'VibrationSettingsScreen displays timelines, empty custom state, and blurred delete dialog',
    (tester) async {
      final vibrationRepo = _FakeVibrationRepository(const [
        VibrationPattern(
          id: 'custom_test',
          name: 'Double Tap',
          isCustom: true,
          segments: [
            VibrationSegment(durationMs: 250, vibrate: true),
            VibrationSegment(durationMs: 150, vibrate: false),
            VibrationSegment(durationMs: 250, vibrate: true),
          ],
        ),
      ]);
      final vibrationCubit = VibrationCubit(vibrationRepo);
      addTearDown(vibrationCubit.close);

      await tester.pumpWidget(
        RepositoryProvider<VibrationRepository>.value(
          value: vibrationRepo,
          child: BlocProvider.value(
            value: vibrationCubit,
            child: ShadApp(
              theme: AppTheme.light,
              localizationsDelegates: const [AppLocalizations.delegate],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const VibrationSettingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alarm vibration'), findsOneWidget);
      expect(find.text('Double Tap'), findsOneWidget);
      expect(find.byType(VibrationTimeline), findsNWidgets(5));
      expect(find.textContaining(RegExp(r'\d+\s*ms')), findsNothing);
      expect(find.textContaining('Buzz'), findsNothing);
      expect(find.textContaining('Pause'), findsNothing);

      // Scroll down past the bottom FAB padding so Delete isn't covered by FAB.
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(ShadDialog), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        find.text('This will permanently delete this vibration pattern.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('Double Tap'), findsNothing);
      expect(find.text('No custom patterns yet.'), findsOneWidget);
    },
  );

  testWidgets('VibrationPatternEditScreen validates and pops created pattern', (
    tester,
  ) async {
    VibrationPattern? saved;

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  saved = await Navigator.of(context).push<VibrationPattern>(
                    MaterialPageRoute(
                      builder: (_) => const VibrationPatternEditScreen(),
                    ),
                  );
                },
                child: const Text('New'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();

    // Empty name validation.
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name.'), findsOneWidget);

    // Enter pattern name and add a pause step.
    await tester.enterText(find.byType(ShadInput).first, 'Gentle Wake');
    await tester.drag(find.byType(ListView), const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add pause'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.name, 'Gentle Wake');
    expect(saved!.segments, hasLength(2));
    expect(saved!.segments[0].vibrate, isTrue);
    expect(saved!.segments[1].vibrate, isFalse);
  });
}
