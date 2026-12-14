import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_preferences_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// MethodChannel / EventChannel implementation connecting Dart with Android
/// (`AlarmManager` + `ForegroundService`) and iOS (`UNUserNotificationCenter` +
/// `AVAudioSession`).
class IOAlarmScheduler implements AlarmScheduler {
  IOAlarmScheduler({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    DateTime Function()? now,
    this.permissionService,
    this.vibrationRepository,
    this.alarmPreferences,
    this.customSoundPathResolver,
    this.platformOverride,
    this.isWebOverride,
  }) : _methodChannel =
           methodChannel ??
           const MethodChannel(AlarmBridgeChannels.alarmMethodChannel),
       _eventChannel =
           eventChannel ??
           const EventChannel(AlarmBridgeChannels.alarmEventChannel),
       _now = now ?? DateTime.now;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final DateTime Function() _now;
  final PermissionService? permissionService;
  final VibrationRepository? vibrationRepository;
  final AlarmPreferencesRepository? alarmPreferences;

  /// Resolves a custom ringtone id to a stable on-disk audio file so native
  /// alarm playback can use it while the app isn't running.
  final Future<String?> Function(String? soundId)? customSoundPathResolver;
  final TargetPlatform? platformOverride;
  final bool? isWebOverride;

  Stream<AlarmBridgeEvent>? _eventsStream;

  bool get _supportsNative {
    if (isWebOverride ?? kIsWeb) return false;
    final platform = platformOverride ?? defaultTargetPlatform;
    return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
  }

  @override
  Stream<AlarmBridgeEvent> get events {
    if (!_supportsNative) {
      return const Stream<AlarmBridgeEvent>.empty();
    }
    return _eventsStream ??= _eventChannel
        .receiveBroadcastStream()
        .map(AlarmBridgeEvent.fromMap)
        .where((event) => event != null)
        .cast<AlarmBridgeEvent>();
  }

  /// Builds the serialized payload shared with Android & iOS native layers.
  Map<String, Object?> buildSchedulePayload(AlarmConfig alarm) {
    final primaryScan = alarm.challenges
        .whereType<AlarmScanChallenge>()
        .firstOrNull;
    final challengeType = primaryScan != null
        ? AlarmScanChallenge.typeValue
        : (alarm.challenges.isNotEmpty ? alarm.challenges.first.type : null);
    final triggerAt = computeNextTrigger(alarm, now: _now());

    return {
      'alarmId': alarm.uID,
      'label': alarm.label,
      'hour': alarm.hour,
      'minute': alarm.minute,
      'repeatDays': alarm.repeatDays,
      'challengeType': challengeType,
      'targetObjectId': primaryScan?.id,
      'targetObjectName': primaryScan?.name.isNotEmpty == true
          ? primaryScan!.name
          : primaryScan?.detectedLabel,
      'soundId': alarm.ringtoneId,
      'vibrate': alarm.vibrate && (vibrationRepository?.enabled ?? true),
      'vibrationPattern': vibrationRepository
          ?.resolvePattern(alarm.vibrationPatternId)
          .toVibrationPattern(),
      'fadeIn': alarm.fadeIn || (alarmPreferences?.fadeInEnabled ?? false),
      'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
    };
  }

  @override
  Future<bool> scheduleAlarm(AlarmConfig alarm) async {
    if (!alarm.isEnabled) {
      return cancelAlarm(alarm.uID);
    }
    if (!_supportsNative) return false;
    await _ensureSchedulePermissions(alarm);
    final payload = buildSchedulePayload(alarm);
    final soundPath = await customSoundPathResolver?.call(alarm.ringtoneId);
    if (soundPath != null) {
      payload['soundPath'] = soundPath;
    }
    return await _invokeBool('scheduleAlarm', payload) ?? false;
  }

  /// Ensures OS permissions required for the alarm to actually fire are
  /// granted before handing the schedule request to the native layer.
  /// Without notification authorization `UNUserNotificationCenter.add` /
  /// `AlarmManager` scheduling silently fails and the alarm never rings.
  Future<void> _ensureSchedulePermissions(AlarmConfig alarm) async {
    final permissions = permissionService;
    if (permissions == null) return;
    try {
      await permissions.requestNotificationPermission();
      final hasScanChallenge = alarm.challenges
          .whereType<AlarmScanChallenge>()
          .isNotEmpty;
      if (hasScanChallenge) {
        await permissions.requestCameraPermission();
      }
    } catch (e) {
      debugPrint('Failed to ensure alarm permissions: $e');
    }
  }

  @override
  Future<bool> cancelAlarm(String alarmId) async {
    if (!_supportsNative || alarmId.isEmpty) return false;
    return await _invokeBool('cancelAlarm', {'alarmId': alarmId}) ?? false;
  }

  @override
  Future<void> syncAllAlarms(List<AlarmConfig> alarms) async {
    if (!_supportsNative) return;
    for (final alarm in alarms) {
      await scheduleAlarm(alarm);
    }
  }

  @override
  Future<bool> startRingingAudio({
    required String alarmId,
    String? soundId,
  }) async {
    if (!_supportsNative || alarmId.isEmpty) return false;
    return await _invokeBool('startRingingAudio', {
          'alarmId': alarmId,
          'soundId': soundId,
        }) ??
        false;
  }

  @override
  Future<bool> stopRingingAudio({required String alarmId}) async {
    if (!_supportsNative || alarmId.isEmpty) return false;
    return await _invokeBool('stopRingingAudio', {'alarmId': alarmId}) ?? false;
  }

  @override
  Future<bool> completeAlarmChallenge({required String alarmId}) async {
    if (!_supportsNative || alarmId.isEmpty) return false;
    return await _invokeBool('completeAlarmChallenge', {'alarmId': alarmId}) ??
        false;
  }

  @override
  Future<ActiveRingingAlarm?> getActiveRingingAlarm() async {
    if (!_supportsNative) return null;
    try {
      final raw = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getActiveRingingAlarm',
      );
      return ActiveRingingAlarm.fromMap(raw);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool?> _invokeBool(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      return await _methodChannel.invokeMethod<bool>(method, arguments);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}

IOAlarmScheduler createAlarmScheduler({
  RingtoneRepository? ringtones,
  AlarmPreferencesRepository? preferences,
  PermissionService? permissionService,
  VibrationRepository? vibrationRepository,
  Future<String?> Function(String? soundId)? customSoundPathResolver,
}) {
  return IOAlarmScheduler(
    permissionService: permissionService,
    vibrationRepository: vibrationRepository,
    alarmPreferences: preferences,
    customSoundPathResolver: customSoundPathResolver,
  );
}
