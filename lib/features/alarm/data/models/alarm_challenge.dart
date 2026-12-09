import 'package:ai_alarm/core/ml/virtual_environment_augmenter.dart';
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
/// Stores downscaled JPEG shots ([referenceImagesBase64]) taken from multiple
/// angles when setting up the alarm, along with their DINOv2 CLS embeddings
/// ([referenceEmbeddings]), center-patch foreground embeddings
/// ([centerEmbeddings]), 3x3 spatial layout embeddings ([spatialEmbeddings]),
/// and virtual lighting/tilt augmented embeddings ([augmentedEmbeddings]).
class AlarmScanChallenge extends AlarmChallenge {
  const AlarmScanChallenge({
    required this.id,
    this.name = '',
    this.referenceImageBase64 = '',
    this.referenceImagesBase64 = const [],
    this.referenceEmbeddings = const [],
    this.centerEmbeddings = const [],
    this.spatialEmbeddings = const [],
    this.augmentedEmbeddings = const [],
    this.virtualEnvConfig,
    this.detectedLabel,
    this.cameraLens,
  });

  static const typeValue = 'scan';

  final String id;
  final String name;
  final String referenceImageBase64;
  final List<String> referenceImagesBase64;
  final List<List<double>> referenceEmbeddings;
  final List<List<double>> centerEmbeddings;
  final List<List<double>> spatialEmbeddings;
  final List<List<double>> augmentedEmbeddings;
  final VirtualEnvironmentConfig? virtualEnvConfig;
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

  /// Total embedding vectors stored across original angles, center cores,
  /// spatial grids, and virtual lighting/tilt variants.
  int get totalEmbeddingCount =>
      referenceEmbeddings.length +
      centerEmbeddings.length +
      spatialEmbeddings.length +
      augmentedEmbeddings.length;

  @override
  String get type => typeValue;

  AlarmScanChallenge copyWith({
    String? name,
    String? detectedLabel,
    List<String>? referenceImagesBase64,
    List<List<double>>? referenceEmbeddings,
    List<List<double>>? centerEmbeddings,
    List<List<double>>? spatialEmbeddings,
    List<List<double>>? augmentedEmbeddings,
    VirtualEnvironmentConfig? virtualEnvConfig,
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
      centerEmbeddings: centerEmbeddings ?? this.centerEmbeddings,
      spatialEmbeddings: spatialEmbeddings ?? this.spatialEmbeddings,
      augmentedEmbeddings: augmentedEmbeddings ?? this.augmentedEmbeddings,
      virtualEnvConfig: virtualEnvConfig ?? this.virtualEnvConfig,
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
      if (centerEmbeddings.isNotEmpty) 'centerEmbeddings': centerEmbeddings,
      if (spatialEmbeddings.isNotEmpty) 'spatialEmbeddings': spatialEmbeddings,
      if (augmentedEmbeddings.isNotEmpty)
        'augmentedEmbeddings': augmentedEmbeddings,
      if (virtualEnvConfig != null)
        'virtualEnvConfig': virtualEnvConfig!.toJson(),
      'detectedLabel': detectedLabel,
      if (cameraLens != null) 'cameraLens': cameraLens,
    };
  }

  static List<List<double>> _parseEmbeddingList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is List)
          [
            for (final value in row)
              if (value is num) value.toDouble(),
          ],
    ];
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
    final envRaw = json['virtualEnvConfig'];

    return AlarmScanChallenge(
      id: id,
      name: json['name'] is String ? json['name']! as String : '',
      referenceImageBase64: primary,
      referenceImagesBase64: effectiveMulti,
      referenceEmbeddings: _parseEmbeddingList(json['referenceEmbeddings']),
      centerEmbeddings: _parseEmbeddingList(json['centerEmbeddings']),
      spatialEmbeddings: _parseEmbeddingList(json['spatialEmbeddings']),
      augmentedEmbeddings: _parseEmbeddingList(json['augmentedEmbeddings']),
      virtualEnvConfig: envRaw is Map
          ? VirtualEnvironmentConfig.fromJson(Map<String, Object?>.from(envRaw))
          : null,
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
    centerEmbeddings,
    spatialEmbeddings,
    augmentedEmbeddings,
    virtualEnvConfig,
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
