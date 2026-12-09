import 'package:ai_alarm/core/services/storage_service.dart';

/// App-wide alarm playback preferences shared by the settings UI and the
/// native scheduling bridge.
class AlarmPreferencesRepository {
  AlarmPreferencesRepository(this._storageService);

  static const _fadeInKey = 'alarmFadeInEnabled';

  final StorageService _storageService;

  /// Whether alarms ramp their volume up from silence when they start.
  /// Per-alarm [AlarmConfig.fadeIn] can additionally enable it.
  bool get fadeInEnabled => _storageService.getValue<bool>(_fadeInKey) ?? false;

  Future<void> setFadeInEnabled(bool enabled) {
    return _storageService.setValue(_fadeInKey, enabled);
  }
}
