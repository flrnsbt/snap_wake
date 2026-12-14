import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:vibration/vibration.dart';

/// Drives looping alarm vibration while the ringing UI is in the foreground.
///
/// On iOS this uses the `vibration` plugin's CoreHaptics engine, which only
/// runs while the app is active — backgrounded or terminated alarms rely on
/// the notification's built-in vibration instead. Android vibrates natively
/// inside `AlarmRingingService`, so this service is a no-op there.
class AlarmVibrationService {
  AlarmVibrationService({this.platformOverride, this.isWebOverride});

  final TargetPlatform? platformOverride;
  final bool? isWebOverride;

  bool _active = false;

  bool get _supportsHaptics {
    if (isWebOverride ?? kIsWeb) return false;
    return (platformOverride ?? defaultTargetPlatform) == TargetPlatform.iOS;
  }

  /// Starts looping [pattern] until [stopRinging] is called. No-op when
  /// [enabled] is false, haptics are unsupported, the pattern is empty, or
  /// vibration is already active.
  Future<void> startRinging({
    required bool enabled,
    required VibrationPattern pattern,
  }) async {
    final timings = pattern.toVibrationPattern();
    if (!enabled || !_supportsHaptics || _active || timings.isEmpty) return;
    try {
      await Vibration.vibrate(
        pattern: timings,
        intensities: pattern.toVibrationIntensities(),
        repeat: 0,
      );
      _active = true;
    } catch (e) {
      debugPrint('Failed to start alarm vibration: $e');
    }
  }

  /// Stops the looping vibration started by [startRinging].
  Future<void> stopRinging() async {
    if (!_active) return;
    _active = false;
    try {
      await Vibration.cancel();
    } catch (e) {
      debugPrint('Failed to stop alarm vibration: $e');
    }
  }
}
