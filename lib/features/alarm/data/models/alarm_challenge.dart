import 'dart:math';

import 'package:equatable/equatable.dart';

/// A task the user must complete to snooze the alarm.
///
/// Challenges are serialized into [AlarmConfig.toJson] with a `type`
/// discriminator so new challenge kinds can be added without breaking
/// stored alarms.
abstract class AlarmChallenge extends Equatable {
  const AlarmChallenge();

  /// Serialization discriminator, e.g. `scan`.
  String get type;

  Map<String, Object?> toJson();

  factory AlarmChallenge.fromJson(Map<String, Object?> json) {
    return switch (json['type']) {
      AlarmScanChallenge.typeValue => AlarmScanChallenge.fromJson(json),
      _ => throw const FormatException('Unknown alarm challenge type'),
    };
  }

  static String newId(String prefix) {
    final random = Random().nextInt(1 << 32).toRadixString(36);
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$random';
  }
}

/// Requires the user to show a specific real-world object to the camera.
///
/// [referenceImageBase64] holds a downscaled JPEG of the object the user
/// captured when setting up the alarm. At runtime the camera frames are
/// matched against this reference to decide whether the challenge is
/// completed. [detectedLabel] is the ImageNet label the classifier suggested
/// for the reference photo, kept for display purposes.
class AlarmScanChallenge extends AlarmChallenge {
  const AlarmScanChallenge({
    required this.id,
    this.name = '',
    required this.referenceImageBase64,
    this.detectedLabel,
  });

  static const typeValue = 'scan';

  final String id;
  final String name;
  final String referenceImageBase64;
  final String? detectedLabel;

  @override
  String get type => typeValue;

  AlarmScanChallenge copyWith({String? name, String? detectedLabel}) {
    return AlarmScanChallenge(
      id: id,
      name: name ?? this.name,
      referenceImageBase64: referenceImageBase64,
      detectedLabel: detectedLabel ?? this.detectedLabel,
    );
  }

  @override
  Map<String, Object?> toJson() {
    return {
      'type': typeValue,
      'id': id,
      'name': name,
      'referenceImageBase64': referenceImageBase64,
      'detectedLabel': detectedLabel,
    };
  }

  factory AlarmScanChallenge.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final referenceImageBase64 = json['referenceImageBase64'];
    if (id is! String || id.isEmpty || referenceImageBase64 is! String) {
      throw const FormatException('Invalid scan challenge');
    }
    return AlarmScanChallenge(
      id: id,
      name: json['name'] is String ? json['name']! as String : '',
      referenceImageBase64: referenceImageBase64,
      detectedLabel: json['detectedLabel'] is String
          ? json['detectedLabel']! as String
          : null,
    );
  }

  @override
  List<Object?> get props => [id, name, referenceImageBase64, detectedLabel];
}
