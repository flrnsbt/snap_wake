import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';

/// Persists reusable scanned reference objects so users can pick an already
/// registered item for new alarm challenges without re-scanning it.
class RegisteredObjectRepository {
  RegisteredObjectRepository(this._storageService);

  static const _storageKey = 'registeredScanObjects';

  /// Soft cap on saved objects — beyond this the picker gets unwieldy and
  /// verification references grow large, so registration warns the user.
  static const maxSavedObjects = 30;

  final StorageService _storageService;

  /// Returns all explicitly saved registered objects.
  List<AlarmScanChallenge> getSavedObjects() {
    final raw = _storageService.getValue<List<dynamic>>(_storageKey);
    if (raw == null) return const [];
    final objects = <AlarmScanChallenge>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      try {
        objects.add(
          AlarmScanChallenge.fromJson(Map<String, Object?>.from(entry)),
        );
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return objects;
  }

  /// Collects unique registered [AlarmScanChallenge] objects across saved
  /// templates, existing alarms, and optional in-flight draft challenges.
  Future<List<AlarmScanChallenge>> getAvailableObjects({
    required AlarmRepository alarmRepository,
    List<AlarmChallenge> draftChallenges = const [],
  }) async {
    final collected = <AlarmScanChallenge>[...getSavedObjects()];

    final alarms = await alarmRepository.getAlarms();
    for (final alarm in alarms) {
      for (final challenge in alarm.challenges) {
        if (challenge is AlarmScanChallenge) {
          collected.add(challenge);
        }
      }
    }

    for (final challenge in draftChallenges) {
      if (challenge is AlarmScanChallenge) {
        collected.add(challenge);
      }
    }

    return deduplicateObjects(collected);
  }

  /// Deduplicates scan challenges by primary image + name, keeping the richer
  /// entry (more shots or precomputed embeddings).
  static List<AlarmScanChallenge> deduplicateObjects(
    List<AlarmScanChallenge> items,
  ) {
    final byKey = <String, AlarmScanChallenge>{};
    for (final item in items) {
      final primary = item.primaryReferenceImageBase64;
      if (primary.isEmpty) continue;
      final key = '${item.name.trim().toLowerCase()}::$primary';
      final existing = byKey[key];
      if (existing == null ||
          item.shotCount > existing.shotCount ||
          (item.referenceEmbeddings.isNotEmpty &&
              existing.referenceEmbeddings.isEmpty)) {
        byKey[key] = item;
      }
    }
    return byKey.values.toList();
  }

  Future<void> saveObject(AlarmScanChallenge object) async {
    final current = deduplicateObjects([...getSavedObjects(), object]);
    await _storageService.setValue(_storageKey, [
      for (final item in current) item.toJson(),
    ]);
  }

  Future<void> deleteObject(AlarmScanChallenge object) async {
    final primary = object.primaryReferenceImageBase64;
    final current = getSavedObjects()
      ..removeWhere(
        (item) =>
            item.id == object.id ||
            (item.name.trim().toLowerCase() ==
                    object.name.trim().toLowerCase() &&
                item.primaryReferenceImageBase64 == primary),
      );
    await _storageService.setValue(_storageKey, [
      for (final item in current) item.toJson(),
    ]);
  }
}
