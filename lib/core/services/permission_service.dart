import 'package:app_settings/app_settings.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;
import 'package:permission_handler/permission_handler.dart' as ph;

/// Snapshot of system capabilities required for reliable alarms and scan tasks.
class SystemCapabilities extends Equatable {
  const SystemCapabilities({
    required this.notificationsGranted,
    required this.exactAlarmGranted,
    required this.fullScreenIntentGranted,
    required this.ignoreBatteryOptimizationsGranted,
    required this.cameraGranted,
    required this.timeSensitiveNotificationsGranted,
  });

  const SystemCapabilities.unsupported()
    : notificationsGranted = false,
      exactAlarmGranted = false,
      fullScreenIntentGranted = false,
      ignoreBatteryOptimizationsGranted = false,
      cameraGranted = false,
      timeSensitiveNotificationsGranted = false;

  final bool notificationsGranted;
  final bool exactAlarmGranted;
  final bool fullScreenIntentGranted;
  final bool ignoreBatteryOptimizationsGranted;
  final bool cameraGranted;
  final bool timeSensitiveNotificationsGranted;

  bool get canScheduleReliableAlarms =>
      notificationsGranted && exactAlarmGranted;

  bool get hasScanChallengePermission => cameraGranted;

  @override
  List<Object?> get props => [
    notificationsGranted,
    exactAlarmGranted,
    fullScreenIntentGranted,
    ignoreBatteryOptimizationsGranted,
    cameraGranted,
    timeSensitiveNotificationsGranted,
  ];
}

/// Checks, requests, and deep-links OS permissions & capabilities needed for
/// exact alarm scheduling, full-screen ringing, battery exemption, and camera
/// scan challenges on Android and iOS.
class PermissionService {
  PermissionService({
    MethodChannel? channel,
    this.platformOverride,
    this.isWebOverride,
    Future<ph.PermissionStatus> Function(ph.Permission permission)?
    checkPermission,
    Future<ph.PermissionStatus> Function(ph.Permission permission)?
    requestPermission,
    Future<bool> Function()? openSystemAppSettings,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _checkPermission =
           checkPermission ?? ((permission) => permission.status),
       _requestPermission =
           requestPermission ?? ((permission) => permission.request()),
       _openSystemAppSettings = openSystemAppSettings ?? ph.openAppSettings;

  static const String channelName = 'top.floriansabate.snapwake/permissions';

  final MethodChannel _channel;
  final TargetPlatform? platformOverride;
  final bool? isWebOverride;
  final Future<ph.PermissionStatus> Function(ph.Permission permission)
  _checkPermission;
  final Future<ph.PermissionStatus> Function(ph.Permission permission)
  _requestPermission;
  final Future<bool> Function() _openSystemAppSettings;

  bool get _isWeb => isWebOverride ?? kIsWeb;
  TargetPlatform get _platform => platformOverride ?? defaultTargetPlatform;
  bool get _isAndroid => !_isWeb && _platform == TargetPlatform.android;
  bool get _isIOS => !_isWeb && _platform == TargetPlatform.iOS;

  /// Whether this platform supports the managed alarm permissions (Android/iOS).
  bool get isSupported => _isAndroid || _isIOS;

  /// Returns all relevant OS capabilities for the current platform.
  Future<SystemCapabilities> getCapabilities() async {
    if (_isWeb) {
      return const SystemCapabilities.unsupported();
    }

    if (_isAndroid) {
      final nativeCaps = await _invokeMap('checkCapabilities');
      final notifications = await hasNotificationPermission();
      final exactAlarm =
          nativeCaps['exactAlarm'] as bool? ?? await canScheduleExactAlarms();
      final fullScreenIntent = nativeCaps['fullScreenIntent'] as bool? ?? true;
      final battery =
          nativeCaps['ignoreBatteryOptimizations'] as bool? ??
          await isIgnoringBatteryOptimizations();
      final camera = await hasCameraPermission();

      return SystemCapabilities(
        notificationsGranted: notifications,
        exactAlarmGranted: exactAlarm,
        fullScreenIntentGranted: fullScreenIntent,
        ignoreBatteryOptimizationsGranted: battery,
        cameraGranted: camera,
        timeSensitiveNotificationsGranted: notifications,
      );
    }

    if (_isIOS) {
      final nativeCaps = await _invokeMap('checkCapabilities');
      return SystemCapabilities(
        notificationsGranted: nativeCaps['notifications'] as bool? ?? false,
        exactAlarmGranted: nativeCaps['exactAlarm'] as bool? ?? true,
        fullScreenIntentGranted:
            nativeCaps['fullScreenIntent'] as bool? ?? true,
        ignoreBatteryOptimizationsGranted:
            nativeCaps['ignoreBatteryOptimizations'] as bool? ?? true,
        cameraGranted: nativeCaps['camera'] as bool? ?? false,
        timeSensitiveNotificationsGranted:
            nativeCaps['timeSensitiveNotifications'] as bool? ?? false,
      );
    }

    return const SystemCapabilities.unsupported();
  }

  /// Checks whether notification posting permission is granted.
  Future<bool> hasNotificationPermission() async {
    if (_isWeb) return false;
    if (_isIOS) {
      final caps = await _invokeMap('checkCapabilities');
      return caps['notifications'] as bool? ?? false;
    }
    if (!_isAndroid) return false;

    try {
      final status = await _checkPermission(ph.Permission.notification);
      if (status.isGranted || status.isProvisional) return true;
      final nativeCaps = await _invokeMap('checkCapabilities');
      return nativeCaps['notifications'] as bool? ?? false;
    } catch (_) {
      final nativeCaps = await _invokeMap('checkCapabilities');
      return nativeCaps['notifications'] as bool? ?? false;
    }
  }

  /// Requests notification permission (Android 13+ `POST_NOTIFICATIONS` /
  /// iOS `UNUserNotificationCenter` alert, sound, badge, `.timeSensitive`).
  Future<bool> requestNotificationPermission() async {
    if (_isWeb) return false;
    if (_isIOS) {
      try {
        final status = await _requestPermission(ph.Permission.notification);
        if (status.isGranted || status.isProvisional) return true;
      } catch (e) {
        debugPrint('iOS notification permission request failed: $e');
      }
      return await _invokeBool('requestNotifications') ?? false;
    }
    if (!_isAndroid) return false;

    try {
      final status = await _requestPermission(ph.Permission.notification);
      if (status.isGranted || status.isProvisional) return true;
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
    }

    final nativeGranted = await _invokeBool('requestNotifications');
    return nativeGranted ?? false;
  }

  /// Checks exact alarm scheduling capability (`SCHEDULE_EXACT_ALARM` /
  /// `USE_EXACT_ALARM` on Android 12+; always `true` for local notifications
  /// on iOS).
  Future<bool> canScheduleExactAlarms() async {
    if (_isWeb) return false;
    if (_isIOS) return true;
    if (!_isAndroid) return false;

    final nativeValue = (await _invokeMap('checkCapabilities'))['exactAlarm'];
    if (nativeValue is bool) return nativeValue;

    try {
      final status = await _checkPermission(ph.Permission.scheduleExactAlarm);
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Requests or opens OS exact alarm permission settings (Android 12+).
  Future<bool> requestExactAlarmPermission() async {
    if (_isWeb) return false;
    if (_isIOS) return true;
    if (!_isAndroid) return false;

    if (await canScheduleExactAlarms()) return true;

    try {
      final status = await _requestPermission(ph.Permission.scheduleExactAlarm);
      if (status.isGranted) return true;
    } catch (e) {
      debugPrint('Exact alarm permission request failed: $e');
    }

    return openExactAlarmSettings();
  }

  /// Deep-links directly to Android's "Alarms & reminders" permission screen.
  Future<bool> openExactAlarmSettings() async {
    if (!_isAndroid) return false;
    try {
      await AppSettings.openAppSettings(type: AppSettingsType.alarm);
      return true;
    } catch (e) {
      debugPrint('Failed to open alarm settings: $e');
    }
    return await _invokeBool('openExactAlarmSettings') ?? false;
  }

  /// Checks whether full-screen intents are permitted (Android 14+
  /// `USE_FULL_SCREEN_INTENT`; true on older Android versions and iOS).
  Future<bool> canUseFullScreenIntent() async {
    if (_isWeb) return false;
    if (_isIOS) return true;
    if (!_isAndroid) return false;

    final caps = await _invokeMap('checkCapabilities');
    return caps['fullScreenIntent'] as bool? ?? true;
  }

  /// Deep-links to Android 14+ "Manage full-screen intents" settings for this
  /// app, falling back to app details settings on older OS releases.
  Future<bool> openFullScreenIntentSettings() async {
    if (!_isAndroid) return false;
    return await _invokeBool('openFullScreenIntentSettings') ?? false;
  }

  /// Checks whether the app is exempted from Doze battery optimizations.
  Future<bool> isIgnoringBatteryOptimizations() async {
    if (_isWeb) return false;
    if (_isIOS) return true;
    if (!_isAndroid) return false;

    final nativeValue = (await _invokeMap(
      'checkCapabilities',
    ))['ignoreBatteryOptimizations'];
    if (nativeValue is bool) return nativeValue;

    try {
      final status = await _checkPermission(
        ph.Permission.ignoreBatteryOptimizations,
      );
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Requests exemption from Android battery optimizations.
  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (_isWeb) return false;
    if (_isIOS) return true;
    if (!_isAndroid) return false;

    if (await isIgnoringBatteryOptimizations()) return true;

    try {
      final status = await _requestPermission(
        ph.Permission.ignoreBatteryOptimizations,
      );
      if (status.isGranted) return true;
    } catch (e) {
      debugPrint('Battery optimization request failed: $e');
    }

    return await _invokeBool('requestIgnoreBatteryOptimizations') ?? false;
  }

  /// Checks camera permission required by `scan` challenges.
  Future<bool> hasCameraPermission() async {
    if (_isWeb) return false;
    if (_isIOS) {
      final caps = await _invokeMap('checkCapabilities');
      return caps['camera'] as bool? ?? false;
    }
    if (!_isAndroid) return false;

    try {
      final status = await _checkPermission(ph.Permission.camera);
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Requests camera permission required by `scan` challenges.
  Future<bool> requestCameraPermission() async {
    if (_isWeb) return false;
    if (_isIOS) {
      try {
        final status = await _requestPermission(ph.Permission.camera);
        if (status.isGranted) return true;
      } catch (e) {
        debugPrint('iOS camera permission request failed: $e');
      }
      return await _invokeBool('requestCamera') ?? false;
    }
    if (!_isAndroid) return false;

    try {
      final status = await _requestPermission(ph.Permission.camera);
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Opens the platform's app settings page.
  Future<bool> openAppSettings() async {
    if (_isWeb) return false;
    try {
      await AppSettings.openAppSettings();
      return true;
    } catch (e) {
      debugPrint('Failed to open app settings: $e');
    }
    try {
      if (await _openSystemAppSettings()) return true;
    } catch (e) {
      debugPrint('Failed to open system app settings: $e');
    }
    if (_isIOS || _isAndroid) {
      return await _invokeBool('openAppSettings') ?? false;
    }
    return false;
  }

  /// Prompts runtime permissions needed before enabling an alarm (notifications,
  /// exact alarms on Android, and camera if [requiresScanChallenge] is true).
  Future<SystemCapabilities> ensureAlarmPermissions({
    bool requiresScanChallenge = false,
  }) async {
    await requestNotificationPermission();
    if (_isAndroid) {
      await requestExactAlarmPermission();
    }
    if (requiresScanChallenge) {
      await requestCameraPermission();
    }
    return getCapabilities();
  }

  Future<Map<String, dynamic>> _invokeMap(String method) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(method);
      return raw ?? const <String, dynamic>{};
    } on MissingPluginException {
      return const <String, dynamic>{};
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  Future<bool?> _invokeBool(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
