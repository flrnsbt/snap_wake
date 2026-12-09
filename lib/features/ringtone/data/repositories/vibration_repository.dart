import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';

/// Global vibration preference plus user-defined vibration patterns.
class VibrationRepository {
  VibrationRepository(this._storageService);

  static const _enabledKey = 'vibrationEnabled';
  static const _patternsKey = 'vibrationPatterns';
  static const _defaultPatternKey = 'vibrationDefaultPatternId';

  final StorageService _storageService;

  bool get enabled => _storageService.getValue<bool>(_enabledKey) ?? true;

  Future<void> setEnabled(bool enabled) {
    return _storageService.setValue(_enabledKey, enabled);
  }

  /// ID of the pattern alarms use when they don't pick a specific one.
  /// Null or unknown IDs resolve to the first built-in pattern.
  String? get defaultPatternId =>
      _storageService.getValue<String>(_defaultPatternKey);

  Future<void> setDefaultPattern(String id) {
    return _storageService.setValue(_defaultPatternKey, id);
  }

  /// Built-in patterns shipped with the app. The first one is the fallback
  /// when an alarm doesn't pick a specific pattern.
  static const List<VibrationPattern> builtinPatterns = [
    VibrationPattern(
      id: 'builtin_short',
      name: 'Short buzz',
      segments: [VibrationSegment(durationMs: 400, vibrate: true)],
    ),
    VibrationPattern(
      id: 'builtin_long',
      name: 'Long buzz',
      segments: [VibrationSegment(durationMs: 1200, vibrate: true)],
    ),
    VibrationPattern(
      id: 'builtin_pulse',
      name: 'Pulse',
      segments: [
        VibrationSegment(durationMs: 300, vibrate: true),
        VibrationSegment(durationMs: 200, vibrate: false),
        VibrationSegment(durationMs: 300, vibrate: true),
      ],
    ),
    VibrationPattern(
      id: 'builtin_sos',
      name: 'SOS',
      segments: [
        VibrationSegment(durationMs: 200, vibrate: true),
        VibrationSegment(durationMs: 200, vibrate: false),
        VibrationSegment(durationMs: 200, vibrate: true),
        VibrationSegment(durationMs: 200, vibrate: false),
        VibrationSegment(durationMs: 200, vibrate: true),
        VibrationSegment(durationMs: 600, vibrate: false),
        VibrationSegment(durationMs: 600, vibrate: true),
        VibrationSegment(durationMs: 200, vibrate: false),
        VibrationSegment(durationMs: 600, vibrate: true),
        VibrationSegment(durationMs: 200, vibrate: false),
        VibrationSegment(durationMs: 600, vibrate: true),
        VibrationSegment(durationMs: 600, vibrate: false),
      ],
    ),
  ];

  /// Resolves [id] to a known pattern, falling back to the configured
  /// default (then the first built-in) when null or unknown.
  VibrationPattern resolvePattern(String? id) {
    if (id != null) {
      for (final pattern in getPatterns()) {
        if (pattern.id == id) return pattern;
      }
    }
    final defaultId = defaultPatternId;
    if (defaultId != null) {
      for (final pattern in getPatterns()) {
        if (pattern.id == defaultId) return pattern;
      }
    }
    return builtinPatterns.first;
  }

  /// All available patterns: built-ins first, then user-created ones.
  List<VibrationPattern> getPatterns() {
    final stored = _storageService.getValue<List<dynamic>>(_patternsKey);
    final custom = <VibrationPattern>[];
    if (stored != null) {
      for (final entry in stored) {
        if (entry is Map) {
          custom.add(
            VibrationPattern.fromJson(Map<String, Object?>.from(entry)),
          );
        }
      }
    }
    return [...builtinPatterns, ...custom];
  }

  Future<void> saveCustomPattern(VibrationPattern pattern) async {
    final patterns = getPatterns().where((p) => p.isCustom).toList()
      ..removeWhere((p) => p.id == pattern.id);
    patterns.add(pattern);
    await _storageService.setValue(_patternsKey, [
      for (final p in patterns) p.toJson(),
    ]);
  }

  Future<void> deleteCustomPattern(String id) async {
    final patterns = getPatterns()
        .where((p) => p.isCustom && p.id != id)
        .toList();
    await _storageService.setValue(_patternsKey, [
      for (final p in patterns) p.toJson(),
    ]);
    if (defaultPatternId == id) {
      await _storageService.removeValue(_defaultPatternKey);
    }
  }
}
