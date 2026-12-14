import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(PermissionService.channelName);
  const appSettingsChannel = MethodChannel(
    'com.spencerccf.app_settings/methods',
  );

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(appSettingsChannel, null);
  });

  test('Android getCapabilities combines runtime & native OS checks', () async {
    final calls = <String>[];
    final appSettingsCalls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          calls.add(call.method);
          return switch (call.method) {
            'checkCapabilities' => <String, Object>{
              'notifications': true,
              'exactAlarm': true,
              'fullScreenIntent': false,
              'ignoreBatteryOptimizations': false,
              'camera': true,
              'timeSensitiveNotifications': true,
            },
            'openExactAlarmSettings' ||
            'openFullScreenIntentSettings' ||
            'requestIgnoreBatteryOptimizations' => true,
            _ => null,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appSettingsChannel, (MethodCall call) async {
          appSettingsCalls.add(call.method);
          return true;
        });

    final service = PermissionService(
      platformOverride: TargetPlatform.android,
      isWebOverride: false,
      checkPermission: (permission) async => switch (permission) {
        ph.Permission.notification => ph.PermissionStatus.granted,
        ph.Permission.camera => ph.PermissionStatus.granted,
        ph.Permission.scheduleExactAlarm => ph.PermissionStatus.granted,
        ph.Permission.ignoreBatteryOptimizations => ph.PermissionStatus.denied,
        _ => ph.PermissionStatus.denied,
      },
      requestPermission: (permission) async => ph.PermissionStatus.granted,
    );

    final caps = await service.getCapabilities();
    expect(caps.notificationsGranted, isTrue);
    expect(caps.exactAlarmGranted, isTrue);
    expect(caps.fullScreenIntentGranted, isFalse);
    expect(caps.ignoreBatteryOptimizationsGranted, isFalse);
    expect(caps.cameraGranted, isTrue);
    expect(caps.canScheduleReliableAlarms, isTrue);
    expect(caps.hasScanChallengePermission, isTrue);

    expect(await service.openExactAlarmSettings(), isTrue);
    expect(await service.openFullScreenIntentSettings(), isTrue);
    expect(appSettingsCalls, contains('openSettings'));
    expect(calls, contains('openFullScreenIntentSettings'));
  });

  test(
    'iOS checks notifications, timeSensitive, and camera natively',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            return switch (call.method) {
              'checkCapabilities' => <String, Object>{
                'notifications': true,
                'exactAlarm': true,
                'fullScreenIntent': true,
                'ignoreBatteryOptimizations': true,
                'camera': false,
                'timeSensitiveNotifications': true,
              },
              'requestNotifications' => true,
              'requestCamera' => true,
              _ => null,
            };
          });

      final service = PermissionService(
        platformOverride: TargetPlatform.iOS,
        isWebOverride: false,
        requestPermission: (permission) async => ph.PermissionStatus.denied,
      );

      final caps = await service.getCapabilities();
      expect(caps.notificationsGranted, isTrue);
      expect(caps.timeSensitiveNotificationsGranted, isTrue);
      expect(caps.cameraGranted, isFalse);
      expect(await service.requestNotificationPermission(), isTrue);
      expect(await service.requestCameraPermission(), isTrue);
    },
  );

  test(
    'Web returns unsupported capabilities without invoking channels',
    () async {
      final service = PermissionService(isWebOverride: true);
      final caps = await service.getCapabilities();
      expect(caps, const SystemCapabilities.unsupported());
      expect(await service.requestNotificationPermission(), isFalse);
      expect(await service.canScheduleExactAlarms(), isFalse);
    },
  );
}
