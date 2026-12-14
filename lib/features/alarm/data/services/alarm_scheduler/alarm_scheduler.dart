import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_preferences_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/io_alarm_scheduler.dart'
    if (dart.library.js_interop) 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/web_foreground_alarm_scheduler.dart'
    as src;

AlarmScheduler createAlarmScheduler({
  RingtoneRepository? ringtones,
  AlarmPreferencesRepository? preferences,
  PermissionService? permissionService,
  VibrationRepository? vibrationRepository,
  Future<String?> Function(String? soundId)? customSoundPathResolver,
}) => src.createAlarmScheduler(
  ringtones: ringtones,
  preferences: preferences,
  permissionService: permissionService,
  vibrationRepository: vibrationRepository,
  customSoundPathResolver: customSoundPathResolver,
);
