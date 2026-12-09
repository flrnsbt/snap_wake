import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/permissions_monitor.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import 'fake_alarm_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(PermissionService.channelName);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  SystemCapabilities capabilities({
    bool notifications = true,
    bool exactAlarms = true,
    bool fullScreenIntent = true,
    bool batteryOptimization = true,
    bool camera = true,
  }) {
    return SystemCapabilities(
      notificationsGranted: notifications,
      exactAlarmGranted: exactAlarms,
      fullScreenIntentGranted: fullScreenIntent,
      ignoreBatteryOptimizationsGranted: batteryOptimization,
      cameraGranted: camera,
      timeSensitiveNotificationsGranted: notifications,
    );
  }

  AlarmConfig alarm({
    bool enabled = true,
    List<AlarmChallenge> challenges = const [],
  }) {
    return AlarmConfig(
      hour: 7,
      minute: 30,
      isEnabled: enabled,
      challenges: challenges,
    );
  }

  group('missingRequirements', () {
    test('returns empty when there are no enabled alarms', () {
      final missing = PermissionsMonitor.missingRequirements(
        capabilities(notifications: false, exactAlarms: false),
        [alarm(enabled: false)],
      );
      expect(missing, isEmpty);
    });

    test('flags revoked alarm permissions for an enabled alarm', () {
      final missing = PermissionsMonitor.missingRequirements(
        capabilities(
          notifications: false,
          exactAlarms: false,
          fullScreenIntent: false,
          batteryOptimization: false,
        ),
        [alarm()],
      );
      expect(missing, {
        PermissionRequirement.notifications,
        PermissionRequirement.exactAlarms,
        PermissionRequirement.fullScreenIntent,
        PermissionRequirement.batteryOptimization,
      });
    });

    test('only requires camera when a scan challenge is enabled', () {
      final scanAlarm = alarm(
        challenges: [AlarmScanChallenge(id: 's1', name: 'keys')],
      );
      final mathAlarm = alarm(challenges: [const AlarmMathChallenge(id: 'm1')]);

      expect(
        PermissionsMonitor.missingRequirements(capabilities(camera: false), [
          mathAlarm,
        ]),
        isEmpty,
      );
      expect(
        PermissionsMonitor.missingRequirements(capabilities(camera: false), [
          scanAlarm,
        ]),
        {PermissionRequirement.camera},
      );
      expect(
        PermissionsMonitor.missingRequirements(capabilities(camera: false), [
          alarm(enabled: false, challenges: [AlarmScanChallenge(id: 's2')]),
        ]),
        isEmpty,
      );
    });
  });

  group('refresh prompting', () {
    void mockAndroidCapabilities({
      required bool notifications,
      required bool exactAlarms,
      required bool fullScreenIntent,
      required bool batteryOptimization,
    }) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            if (call.method == 'checkCapabilities') {
              return <String, Object>{
                'exactAlarm': exactAlarms,
                'fullScreenIntent': fullScreenIntent,
                'ignoreBatteryOptimizations': batteryOptimization,
                'timeSensitiveNotifications': notifications,
              };
            }
            return null;
          });
    }

    PermissionService androidService({
      required bool notifications,
      required bool camera,
    }) {
      return PermissionService(
        platformOverride: TargetPlatform.android,
        isWebOverride: false,
        checkPermission: (permission) async => switch (permission) {
          ph.Permission.notification =>
            notifications
                ? ph.PermissionStatus.granted
                : ph.PermissionStatus.denied,
          ph.Permission.camera =>
            camera ? ph.PermissionStatus.granted : ph.PermissionStatus.denied,
          _ => ph.PermissionStatus.denied,
        },
      );
    }

    testWidgets('prompts once per missing set and again after backgrounding', (
      tester,
    ) async {
      mockAndroidCapabilities(
        notifications: false,
        exactAlarms: false,
        fullScreenIntent: true,
        batteryOptimization: true,
      );

      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigatorKey, home: const SizedBox()),
      );

      final prompts = <Set<PermissionRequirement>>[];
      final monitor = PermissionsMonitor(
        permissionService: androidService(notifications: false, camera: true),
        alarmRepository: FakeAlarmRepository([alarm()]),
        navigatorKey: navigatorKey,
        promptDelegate: (context, missing) async {
          prompts.add(missing);
        },
      );
      await monitor.initialize();
      await tester.pump();

      final expected = {
        PermissionRequirement.notifications,
        PermissionRequirement.exactAlarms,
      };
      expect(prompts, [expected]);

      // Same missing set while foregrounded does not re-prompt.
      await monitor.refresh();
      expect(prompts, [expected]);

      // Returning from the background re-evaluates and prompts again.
      monitor.didChangeAppLifecycleState(AppLifecycleState.paused);
      monitor.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(prompts, [expected, expected]);

      await monitor.dispose();
    });

    testWidgets('does not prompt when permissions are all granted', (
      tester,
    ) async {
      mockAndroidCapabilities(
        notifications: true,
        exactAlarms: true,
        fullScreenIntent: true,
        batteryOptimization: true,
      );

      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigatorKey, home: const SizedBox()),
      );

      var promptCount = 0;
      final monitor = PermissionsMonitor(
        permissionService: androidService(notifications: true, camera: true),
        alarmRepository: FakeAlarmRepository([alarm()]),
        navigatorKey: navigatorKey,
        promptDelegate: (context, missing) async {
          promptCount++;
        },
      );
      await monitor.initialize();
      await tester.pump();

      expect(promptCount, 0);
      await monitor.dispose();
    });
  });
}
