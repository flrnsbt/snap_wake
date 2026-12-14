import 'package:ai_alarm/core/services/storage_service.dart';

/// Tracks per-alarm challenge struggle so the emergency cancel button only
/// appears once the user has genuinely tried and failed.
///
/// Two independent counters are persisted per alarm ID:
/// - consecutive math failures (each wrong answer), reset by any verified
///   challenge;
/// - cumulative seconds spent on scan verification screens ("total" time the
///   user has had the camera challenge open, across sessions).
///
/// Everything is stored in plain [StorageService] preferences — the counters
/// are not sensitive.
class ChallengeAttemptStore {
  ChallengeAttemptStore(this._storageService);

  static const _failuresKeyPrefix = 'challengeConsecutiveFailures:';
  static const _scanSecondsKeyPrefix = 'challengeScanSeconds:';

  /// Wrong math answers required before the cancel button may appear.
  static const requiredConsecutiveFailures = 2;

  /// Total seconds on scan challenge screens before the cancel button may
  /// appear.
  static const scanCancelDelaySeconds = 30;

  final StorageService _storageService;

  String _failuresKey(String alarmId) => '$_failuresKeyPrefix$alarmId';
  String _scanSecondsKey(String alarmId) => '$_scanSecondsKeyPrefix$alarmId';

  /// Current consecutive failure count for [alarmId] (0 when none).
  int consecutiveFailures(String alarmId) {
    return _storageService.getValue<int>(_failuresKey(alarmId)) ?? 0;
  }

  /// Total seconds already spent on scan screens for [alarmId].
  int scanSeconds(String alarmId) {
    return _storageService.getValue<int>(_scanSecondsKey(alarmId)) ?? 0;
  }

  /// Records one failed math answer and returns the new consecutive count.
  Future<int> recordMathFailure(String alarmId) async {
    final count = consecutiveFailures(alarmId) + 1;
    await _storageService.setValue(_failuresKey(alarmId), count);
    return count;
  }

  /// Clears the consecutive failure counter (a challenge was solved).
  Future<void> resetFailures(String alarmId) {
    return _storageService.removeValue(_failuresKey(alarmId));
  }

  /// Adds one second of scan screen time and returns the new total.
  Future<int> recordScanSecond(String alarmId) async {
    final total = scanSeconds(alarmId) + 1;
    await _storageService.setValue(_scanSecondsKey(alarmId), total);
    return total;
  }

  /// Clears all attempt tracking for [alarmId] (alarm completed normally).
  Future<void> resetAlarm(String alarmId) async {
    await Future.wait([
      _storageService.removeValue(_failuresKey(alarmId)),
      _storageService.removeValue(_scanSecondsKey(alarmId)),
    ]);
  }
}
