import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/alarm_overview_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp, ShadSwitch;

import 'fake_alarm_repository.dart';

void main() {
  testWidgets('features the earliest enabled alarm and keeps tiles fixed', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final now = DateTime.now();
    final soon = now.add(const Duration(minutes: 40));
    final later = now.add(const Duration(hours: 2));
    final disabled = now.add(const Duration(minutes: 20));
    final firstAlarm = AlarmConfig(
      hour: soon.hour,
      minute: soon.minute,
      label: 'Morning alarm with a long label that cannot fit on a single line',
    );
    final laterAlarm = AlarmConfig(
      hour: later.hour,
      minute: later.minute,
      repeatDays: [later.weekday],
      label: 'Later alarm',
    );
    final disabledAlarm = AlarmConfig(
      hour: disabled.hour,
      minute: disabled.minute,
      isEnabled: false,
    );
    final bloc = AlarmOverviewBloc(
      alarmRepository: FakeAlarmRepository([
        laterAlarm,
        firstAlarm,
        disabledAlarm,
      ]),
    )..add(const AlarmOverviewStarted());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: ShadApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const AlarmOverviewScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final firstTile = find.byKey(ValueKey('alarm_${firstAlarm.uID}'));
    final laterTile = find.byKey(ValueKey('alarm_${laterAlarm.uID}'));
    final disabledTile = find.byKey(ValueKey('alarm_${disabledAlarm.uID}'));

    expect(find.text('Next alarm'), findsOneWidget);
    expect(find.text('All alarms'), findsOneWidget);
    expect(find.textContaining(firstAlarm.label), findsNWidgets(2));
    expect(find.textContaining(laterAlarm.label), findsOneWidget);
    expect(
      tester.getTopLeft(laterTile).dy,
      lessThan(tester.getTopLeft(firstTile).dy),
    );
    for (final tile in [firstTile, laterTile, disabledTile]) {
      expect(tester.getSize(tile).height, 100);
    }

    await tester.tap(
      find.descendant(of: firstTile, matching: find.byType(ShadSwitch)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining(firstAlarm.label), findsOneWidget);
    expect(find.textContaining(laterAlarm.label), findsNWidgets(2));
    expect(tester.getSize(firstTile).height, 100);

    await tester.tap(
      find.descendant(of: laterTile, matching: find.byType(ShadSwitch)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Next alarm'), findsNothing);
    expect(find.byType(ShadSwitch), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
