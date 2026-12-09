import 'package:equatable/equatable.dart';

/// One step of a vibration pattern: either the motor buzzing for
/// [durationMs] or a silent pause.
class VibrationSegment extends Equatable {
  const VibrationSegment({required this.durationMs, required this.vibrate});

  final int durationMs;
  final bool vibrate;

  Map<String, Object?> toJson() => {
    'durationMs': durationMs,
    'vibrate': vibrate,
  };

  factory VibrationSegment.fromJson(Map<String, Object?> json) {
    return VibrationSegment(
      durationMs: json['durationMs'] is int ? json['durationMs']! as int : 0,
      vibrate: json['vibrate'] is bool ? json['vibrate']! as bool : true,
    );
  }

  @override
  List<Object?> get props => [durationMs, vibrate];
}

/// A named vibration pattern made of alternating buzz/pause segments.
class VibrationPattern extends Equatable {
  const VibrationPattern({
    required this.id,
    required this.name,
    required this.segments,
    this.isCustom = false,
  });

  final String id;
  final String name;
  final List<VibrationSegment> segments;
  final bool isCustom;

  /// Total duration of the pattern in milliseconds.
  int get totalDurationMs =>
      segments.fold(0, (total, segment) => total + segment.durationMs);

  /// Android-style vibration pattern: [wait, buzz, wait, buzz, ...].
  List<int> toVibrationPattern() {
    final pattern = <int>[];
    var elapsed = 0;
    for (final segment in segments) {
      if (segment.vibrate) {
        pattern.add(elapsed);
        pattern.add(segment.durationMs);
        elapsed = 0;
      } else {
        elapsed += segment.durationMs;
      }
    }
    return pattern;
  }

  /// Per-slot intensities aligned with [toVibrationPattern]: `0` on wait
  /// slots and `255` on buzz slots. Required on iOS, where the vibration
  /// plugin treats every pattern entry as a vibration event — without this
  /// the pauses are ignored and zero-length wait entries can make the
  /// haptic pattern fail to build.
  List<int> toVibrationIntensities() {
    final pattern = toVibrationPattern();
    return [for (var i = 0; i < pattern.length; i++) i.isOdd ? 255 : 0];
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'isCustom': isCustom,
    'segments': [for (final segment in segments) segment.toJson()],
  };

  factory VibrationPattern.fromJson(Map<String, Object?> json) {
    final segmentsValue = json['segments'];
    return VibrationPattern(
      id: json['id'] is String ? json['id']! as String : '',
      name: json['name'] is String ? json['name']! as String : '',
      isCustom: json['isCustom'] is bool ? json['isCustom']! as bool : false,
      segments: segmentsValue is List
          ? [
              for (final entry in segmentsValue)
                if (entry is Map)
                  VibrationSegment.fromJson(Map<String, Object?>.from(entry)),
            ]
          : const [],
    );
  }

  @override
  List<Object?> get props => [id, name, segments, isCustom];
}
