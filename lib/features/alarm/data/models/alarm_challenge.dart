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
      AlarmMathChallenge.typeValue => AlarmMathChallenge.fromJson(json),
      _ => throw const FormatException('Unknown alarm challenge type'),
    };
  }

  static String newId(String prefix) {
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}';
  }
}

/// Requires the user to show a specific real-world object to the camera.
///
/// Stores one or more downscaled JPEG shots ([referenceImagesBase64]) taken
/// from multiple angles when setting up the alarm, along with their optional
/// pre-computed 576-dim embeddings ([referenceEmbeddings]). At runtime live
/// camera frames are matched against these references to verify the object.
/// [detectedLabel] is the ImageNet label suggested by the classifier.
class AlarmScanChallenge extends AlarmChallenge {
  const AlarmScanChallenge({
    required this.id,
    this.name = '',
    this.referenceImageBase64 = '',
    this.referenceImagesBase64 = const [],
    this.referenceEmbeddings = const [],
    this.detectedLabel,
    this.cameraLens,
  });

  static const typeValue = 'scan';

  final String id;
  final String name;
  final String referenceImageBase64;
  final List<String> referenceImagesBase64;
  final List<List<double>> referenceEmbeddings;
  final String? detectedLabel;

  /// Lens direction (`front`/`back`) used when the reference shots were
  /// captured, so verification can open the same camera.
  final String? cameraLens;

  /// All registered reference shots (supports both multi-shot and legacy
  /// single-shot payloads).
  List<String> get effectiveReferenceImagesBase64 {
    if (referenceImagesBase64.isNotEmpty) {
      return referenceImagesBase64;
    }
    if (referenceImageBase64.isNotEmpty) {
      return [referenceImageBase64];
    }
    return const [];
  }

  /// Primary thumbnail shot for display.
  String get primaryReferenceImageBase64 {
    if (referenceImageBase64.isNotEmpty) return referenceImageBase64;
    if (referenceImagesBase64.isNotEmpty) return referenceImagesBase64.first;
    return '';
  }

  int get shotCount => effectiveReferenceImagesBase64.length;

  @override
  String get type => typeValue;

  AlarmScanChallenge copyWith({
    String? name,
    String? detectedLabel,
    List<String>? referenceImagesBase64,
    List<List<double>>? referenceEmbeddings,
    String? cameraLens,
  }) {
    final nextImages = referenceImagesBase64 ?? this.referenceImagesBase64;
    return AlarmScanChallenge(
      id: id,
      name: name ?? this.name,
      referenceImageBase64: nextImages.isNotEmpty
          ? nextImages.first
          : referenceImageBase64,
      referenceImagesBase64: nextImages,
      referenceEmbeddings: referenceEmbeddings ?? this.referenceEmbeddings,
      detectedLabel: detectedLabel ?? this.detectedLabel,
      cameraLens: cameraLens ?? this.cameraLens,
    );
  }

  @override
  Map<String, Object?> toJson() {
    final images = effectiveReferenceImagesBase64;
    return {
      'type': typeValue,
      'id': id,
      'name': name,
      'referenceImageBase64': primaryReferenceImageBase64,
      if (images.isNotEmpty) 'referenceImagesBase64': images,
      if (referenceEmbeddings.isNotEmpty)
        'referenceEmbeddings': referenceEmbeddings,
      'detectedLabel': detectedLabel,
      if (cameraLens != null) 'cameraLens': cameraLens,
    };
  }

  factory AlarmScanChallenge.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('Invalid scan challenge');
    }

    final single = json['referenceImageBase64'];
    final multiRaw = json['referenceImagesBase64'];
    final multi = <String>[
      if (multiRaw is List)
        for (final item in multiRaw)
          if (item is String && item.isNotEmpty) item,
    ];

    final primary = single is String && single.isNotEmpty
        ? single
        : (multi.isNotEmpty ? multi.first : '');
    if (primary.isEmpty && multi.isEmpty) {
      throw const FormatException('Invalid scan challenge');
    }

    final effectiveMulti = multi.isNotEmpty ? multi : [primary];

    final embeddingsRaw = json['referenceEmbeddings'];
    final embeddings = <List<double>>[
      if (embeddingsRaw is List)
        for (final row in embeddingsRaw)
          if (row is List)
            [
              for (final value in row)
                if (value is num) value.toDouble(),
            ],
    ];

    return AlarmScanChallenge(
      id: id,
      name: json['name'] is String ? json['name']! as String : '',
      referenceImageBase64: primary,
      referenceImagesBase64: effectiveMulti,
      referenceEmbeddings: embeddings,
      detectedLabel: json['detectedLabel'] is String
          ? json['detectedLabel']! as String
          : null,
      cameraLens: json['cameraLens'] is String
          ? json['cameraLens']! as String
          : null,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    primaryReferenceImageBase64,
    effectiveReferenceImagesBase64,
    referenceEmbeddings,
    detectedLabel,
    cameraLens,
  ];
}

/// Requires the user to solve a randomly generated arithmetic problem.
///
/// The problem is generated at ring time, so the challenge stores no answer
/// data — only its identity.
class AlarmMathChallenge extends AlarmChallenge {
  const AlarmMathChallenge({required this.id});

  static const typeValue = 'math';

  final String id;

  @override
  String get type => typeValue;

  @override
  Map<String, Object?> toJson() => {'type': typeValue, 'id': id};

  factory AlarmMathChallenge.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('Invalid math challenge');
    }
    return AlarmMathChallenge(id: id);
  }

  @override
  List<Object?> get props => [id];
}
