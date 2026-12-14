@TestOn('vm')
import 'dart:io';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/alarm/data/services/challenge_pin_service.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/challenge_pin_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp, ShadButton;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('only an initial PIN can be set without the current PIN', () async {
    final service = ChallengePinService();

    expect(await service.setPin('1234'), isTrue);
    expect(await service.setPin('5678'), isFalse);
    expect(await service.setPin('5678', currentPin: '2222'), isFalse);
    expect(await service.verifyPin('1234'), isTrue);
    expect(await service.setPin('5678', currentPin: '1234'), isTrue);
    expect(await service.verifyPin('1234'), isFalse);
    expect(await service.verifyPin('5678'), isTrue);
  });

  test(
    'fresh app storage clears the leftover PIN and upgrades keep it',
    () async {
      final oldDirectory = await Directory.systemTemp.createTemp(
        'snapwake-old-',
      );
      final newDirectory = await Directory.systemTemp.createTemp(
        'snapwake-new-',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      var documentsDirectory = oldDirectory;
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => documentsDirectory.path,
      );
      addTearDown(() async {
        await Hive.close();
        messenger.setMockMethodCallHandler(channel, null);
        await oldDirectory.delete(recursive: true);
        await newDirectory.delete(recursive: true);
      });

      final service = ChallengePinService();
      await StorageService.initialize();
      await service.setPin('1234');
      await Hive.close();
      await StorageService.initialize(
        onFreshStorage: service.discardPinFromPreviousInstall,
      );
      expect(await service.verifyPin('1234'), isTrue);

      await Hive.close();
      documentsDirectory = newDirectory;
      await StorageService.initialize(
        onFreshStorage: service.discardPinFromPreviousInstall,
      );
      expect(await service.hasPin(), isFalse);
      expect(await service.verifyPin('1234'), isFalse);
      expect(await service.setPin('5678'), isTrue);
    },
  );

  testWidgets('changing a safety PIN requires the current PIN', (tester) async {
    final service = ChallengePinService();
    await service.setPin('1234');
    await tester.pumpWidget(
      RepositoryProvider.value(
        value: service,
        child: ShadApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Center(
              child: ShadButton(
                onPressed: () => showChallengePinSetupDialog(context),
                child: const Text('Safety PIN settings'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Safety PIN settings'));
    await tester.pumpAndSettle();

    expect(find.text('Change safety PIN'), findsOneWidget);
    expect(
      find.textContaining('Uninstall and reinstall SnapWake'),
      findsOneWidget,
    );
    final inputs = find.byType(EditableText);
    expect(inputs, findsNWidgets(3));
    await tester.enterText(inputs.at(1), '5678');
    await tester.enterText(inputs.at(2), '5678');
    await tester.tap(find.text('Save PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your current PIN.'), findsOneWidget);

    await tester.enterText(inputs.first, '2222');
    await tester.tap(find.text('Save PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect PIN.'), findsOneWidget);
    expect(await service.verifyPin('1234'), isTrue);

    await tester.enterText(inputs.first, '1234');
    await tester.tap(find.text('Save PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Change safety PIN'), findsNothing);
    expect(await service.verifyPin('5678'), isTrue);
  });
}
