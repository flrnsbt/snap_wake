import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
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

  /// Starts looping [pattern] (Android-style `[wait, buzz, ...]` ms timings)
  /// until [stopRinging] is called. No-op when [enabled] is false, haptics
  /// are unsupported, the pattern is empty, or vibration is already active.
  Future<void> startRinging({
    required bool enabled,
    required List<int> pattern,
  }) async {
    if (!enabled || !_supportsHaptics || _active || pattern.isEmpty) return;
    try {
      await Vibration.vibrate(pattern: pattern, repeat: 0);
      _active = true;
    } catch (_) {}
  }

  /// Stops the looping vibration started by [startRinging].
  Future<void> stopRinging() async {
    if (!_active) return;
    _active = false;
    try {
      await Vibration.cancel();
    } catch (_) {}
  }
}
