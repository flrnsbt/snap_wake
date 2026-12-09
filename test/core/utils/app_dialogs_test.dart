import 'dart:ui' show ImageFilter;

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show ShadApp, ShadButton, ShadDialog, ShadSheet;

Widget _wrapWithApp(Widget child) {
  return ShadApp(
    theme: AppTheme.light,
    localizationsDelegates: const [AppLocalizations.delegate],
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
}

void main() {
  testWidgets('showAppDialog renders dialog and BackdropFilter blur', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapWithApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ShadButton(
                onPressed: () {
                  showAppDialog<void>(
                    context: context,
                    builder: (_) => const ShadDialog(
                      title: Text('Blurred Dialog'),
                      child: Text('Body'),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Blurred Dialog'), findsOneWidget);
    final backdrop = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(
      backdrop.filter,
      ImageFilter.blur(
        sigmaX: kDefaultDialogBlurSigma,
        sigmaY: kDefaultDialogBlurSigma,
      ),
    );
  });

  testWidgets(
    'showAppConfirmDialog returns true on confirm and false on cancel',
    (tester) async {
      bool? result;

      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ShadButton(
                  onPressed: () async {
                    result = await showAppConfirmDialog(
                      context: context,
                      title: 'Delete item',
                      description: 'Are you sure?',
                      confirmLabel: 'Confirm',
                      destructive: true,
                    );
                  },
                  child: const Text('Prompt'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();

      expect(find.byType(BackdropFilter), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isFalse);

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    },
  );

  testWidgets('showAppAdaptiveDialog adapts between dialog and bottom sheet', (
    tester,
  ) async {
    addTearDown(() => tester.view.resetPhysicalSize());

    // Narrow viewport -> ShadSheet with blur.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      _wrapWithApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ShadButton(
                onPressed: () {
                  showAppAdaptiveDialog<void>(
                    context: context,
                    title: const Text('Adaptive'),
                    contentBuilder: (_) => const Text('Adaptive Content'),
                  );
                },
                child: const Text('Open Adaptive'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Adaptive'));
    await tester.pumpAndSettle();

    expect(find.byType(ShadSheet), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);

    Navigator.of(tester.element(find.text('Adaptive Content'))).pop();
    await tester.pumpAndSettle();

    // Wide viewport -> ShadDialog with blur.
    tester.view.physicalSize = const Size(900, 800);
    await tester.tap(find.text('Open Adaptive'));
    await tester.pumpAndSettle();

    expect(find.byType(ShadDialog), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });
}
