import 'dart:math' as math;
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:image/image.dart' as img;

/// Parameters controlling virtual lighting, framing, and environment
/// perturbation applied to captured object shots.
///
/// Used both interactively (to preview and test how an item looks under
/// different morning lighting / changed backgrounds) and automatically when
/// building the object's multi-condition recognition embedding bank.
class VirtualEnvironmentConfig extends Equatable {
  const VirtualEnvironmentConfig({
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.colorTemperature = 0.0,
    this.directionalLight = 0.0,
    this.backgroundSuppression = 0.0,
    this.scaleJitter = 1.0,
    this.rotationDegrees = 0.0,
    this.presetId,
  });

  /// Brightness shift in `[-0.45, +0.45]`.
  final double brightness;

  /// Contrast multiplier in `[0.60, 1.45]`.
  final double contrast;

  /// Color temperature shift in `[-1.0, +1.0]` (`-1` = cool daylight, `+1` = warm lamp).
  final double colorTemperature;

  /// Directional side-lighting gradient in `[-1.0, +1.0]` (`-1` = left-lit, `+1` = right-lit).
  final double directionalLight;

  /// Background suppression strength in `[0.0, 1.0]` (dims & desaturates outer
  /// surroundings outside the center object zone).
  final double backgroundSuppression;

  /// Virtual zoom factor in `[0.82, 1.22]` (`>1` zooms in slightly).
  final double scaleJitter;

  /// Virtual roll/tilt angle in degrees `[-18.0, +18.0]`.
  final double rotationDegrees;

  /// Optional identifier for a named preset.
  final String? presetId;

  static const identity = VirtualEnvironmentConfig(presetId: 'original');

  static const dimMorning = VirtualEnvironmentConfig(
    brightness: -0.26,
    contrast: 0.86,
    colorTemperature: -0.25,
    presetId: 'dim_morning',
  );

  static const lowLight = VirtualEnvironmentConfig(
    brightness: -0.38,
    contrast: 0.78,
    presetId: 'low_light',
  );

  static const brightDaylight = VirtualEnvironmentConfig(
    brightness: 0.24,
    contrast: 1.16,
    colorTemperature: -0.15,
    presetId: 'bright_daylight',
  );

  static const warmLamp = VirtualEnvironmentConfig(
    brightness: -0.06,
    contrast: 1.04,
    colorTemperature: 0.78,
    presetId: 'warm_lamp',
  );

  static const coolWindow = VirtualEnvironmentConfig(
    brightness: 0.05,
    contrast: 1.02,
    colorTemperature: -0.78,
    presetId: 'cool_window',
  );

  static const sideShadowLeft = VirtualEnvironmentConfig(
    contrast: 1.08,
    directionalLight: -0.72,
    presetId: 'side_shadow_left',
  );

  static const sideShadowRight = VirtualEnvironmentConfig(
    contrast: 1.08,
    directionalLight: 0.72,
    presetId: 'side_shadow_right',
  );

  static const isolatedEnvironment = VirtualEnvironmentConfig(
    contrast: 1.06,
    backgroundSuppression: 0.82,
    presetId: 'isolated_env',
  );

  static const closerTilt = VirtualEnvironmentConfig(
    scaleJitter: 1.15,
    rotationDegrees: 8.0,
    presetId: 'closer_tilt',
  );

  static const fartherTilt = VirtualEnvironmentConfig(
    scaleJitter: 0.88,
    rotationDegrees: -8.0,
    presetId: 'farther_tilt',
  );

  /// Built-in suite of virtual conditions synthesized into the recognition bank.
  static const List<VirtualEnvironmentConfig> simulationSuite = [
    dimMorning,
    lowLight,
    brightDaylight,
    warmLamp,
    coolWindow,
    sideShadowLeft,
    sideShadowRight,
    isolatedEnvironment,
    closerTilt,
    fartherTilt,
  ];

  bool get isIdentity =>
      brightness.abs() < 0.01 &&
      (contrast - 1.0).abs() < 0.01 &&
      colorTemperature.abs() < 0.01 &&
      directionalLight.abs() < 0.01 &&
      backgroundSuppression.abs() < 0.01 &&
      (scaleJitter - 1.0).abs() < 0.01 &&
      rotationDegrees.abs() < 0.1;

  VirtualEnvironmentConfig copyWith({
    double? brightness,
    double? contrast,
    double? colorTemperature,
    double? directionalLight,
    double? backgroundSuppression,
    double? scaleJitter,
    double? rotationDegrees,
    String? presetId,
    bool clearPresetId = false,
  }) {
    return VirtualEnvironmentConfig(
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      colorTemperature: colorTemperature ?? this.colorTemperature,
      directionalLight: directionalLight ?? this.directionalLight,
      backgroundSuppression:
          backgroundSuppression ?? this.backgroundSuppression,
      scaleJitter: scaleJitter ?? this.scaleJitter,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      presetId: clearPresetId ? null : (presetId ?? this.presetId),
    );
  }

  Map<String, Object?> toJson() => {
    'brightness': brightness,
    'contrast': contrast,
    'colorTemperature': colorTemperature,
    'directionalLight': directionalLight,
    'backgroundSuppression': backgroundSuppression,
    'scaleJitter': scaleJitter,
    'rotationDegrees': rotationDegrees,
    if (presetId != null) 'presetId': presetId,
  };

  factory VirtualEnvironmentConfig.fromJson(Map<String, Object?> json) {
    double readDouble(String key, double fallback) {
      final v = json[key];
      return v is num ? v.toDouble() : fallback;
    }

    return VirtualEnvironmentConfig(
      brightness: readDouble('brightness', 0.0),
      contrast: readDouble('contrast', 1.0),
      colorTemperature: readDouble('colorTemperature', 0.0),
      directionalLight: readDouble('directionalLight', 0.0),
      backgroundSuppression: readDouble('backgroundSuppression', 0.0),
      scaleJitter: readDouble('scaleJitter', 1.0),
      rotationDegrees: readDouble('rotationDegrees', 0.0),
      presetId: json['presetId'] is String ? json['presetId']! as String : null,
    );
  }

  @override
  List<Object?> get props => [
    brightness,
    contrast,
    colorTemperature,
    directionalLight,
    backgroundSuppression,
    scaleJitter,
    rotationDegrees,
    presetId,
  ];
}

/// Pair associating a captured shot index with a virtual transform to render.
class VirtualSimulationTask {
  const VirtualSimulationTask({
    required this.shotIndex,
    required this.config,
  });

  final int shotIndex;
  final VirtualEnvironmentConfig config;
}

/// Generates virtual lighting, color-temperature, directional-shadow,
/// scale/tilt, and background-suppression variations from captured object shots.
class VirtualEnvironmentAugmenter {
  const VirtualEnvironmentAugmenter._();

  /// Renders [source] with [config] into a square [outputSize]x[outputSize]
  /// image using clamped-edge sampling so rotations/zoom-outs never create black
  /// border artifacts.
  static img.Image apply(
    img.Image source,
    VirtualEnvironmentConfig config, {
    int outputSize = 224,
  }) {
    final srcW = source.width;
    final srcH = source.height;
    final out = img.Image(width: outputSize, height: outputSize);
    if (srcW == 0 || srcH == 0) return out;

    final scale = config.scaleJitter.clamp(0.75, 1.35);
    final rad = config.rotationDegrees * math.pi / 180.0;
    final cosA = math.cos(rad);
    final sinA = math.sin(rad);

    final minSrcSide = math.min(srcW, srcH).toDouble();
    final halfSrc = minSrcSide / 2.0;
    final srcCx = srcW / 2.0;
    final srcCy = srcH / 2.0;
    final halfOut = outputSize / 2.0;

    final brightShift = config.brightness.clamp(-0.55, 0.55) * 255.0;
    final contrast = config.contrast.clamp(0.5, 1.6);
    final temp = config.colorTemperature.clamp(-1.0, 1.0);
    final rTempGain = 1.0 + temp * 0.18;
    final gTempGain = 1.0 + temp * 0.02;
    final bTempGain = 1.0 - temp * 0.22;
    final dirLight = config.directionalLight.clamp(-1.0, 1.0);
    final bgSuppress = config.backgroundSuppression.clamp(0.0, 1.0);

    for (var y = 0; y < outputSize; y++) {
      final ny = (y + 0.5 - halfOut) / halfOut; // [-1, 1]
      for (var x = 0; x < outputSize; x++) {
        final nx = (x + 0.5 - halfOut) / halfOut; // [-1, 1]

        // Inverse-map output pixel -> source coordinates with zoom + rotation.
        final sxNorm = (nx * cosA + ny * sinA) / scale;
        final syNorm = (-nx * sinA + ny * cosA) / scale;
        final sx = (srcCx + sxNorm * halfSrc).round().clamp(0, srcW - 1);
        final sy = (srcCy + syNorm * halfSrc).round().clamp(0, srcH - 1);

        final p = source.getPixel(sx, sy);
        var r = p.r.toDouble();
        var g = p.g.toDouble();
        var b = p.b.toDouble();

        // Directional illumination gradient across the object.
        if (dirLight != 0.0) {
          final grad = 1.0 + dirLight * nx * 0.36;
          r *= grad;
          g *= grad;
          b *= grad;
        }

        // Brightness + contrast around mid-gray (128).
        r = (r - 128.0) * contrast + 128.0 + brightShift;
        g = (g - 128.0) * contrast + 128.0 + brightShift;
        b = (b - 128.0) * contrast + 128.0 + brightShift;

        // Warm / cool color temperature shift.
        r *= rTempGain;
        g *= gTempGain;
        b *= bTempGain;

        // Background suppression: gently darken & desaturate outer border
        // while leaving the central object window untouched.
        if (bgSuppress > 0.01) {
          final radial = math.max(nx.abs(), ny.abs());
          if (radial > 0.54) {
            final t = ((radial - 0.54) / 0.46).clamp(0.0, 1.0);
            final mask = t * t * bgSuppress;
            final luma = 0.299 * r + 0.587 * g + 0.114 * b;
            final neutralBg = 32.0 + luma * 0.22;
            r = r * (1.0 - mask) + neutralBg * mask;
            g = g * (1.0 - mask) + neutralBg * mask;
            b = b * (1.0 - mask) + neutralBg * mask;
          }
        }

        out.setPixelRgb(
          x,
          y,
          r.round().clamp(0, 255),
          g.round().clamp(0, 255),
          b.round().clamp(0, 255),
        );
      }
    }

    return out;
  }

  /// Renders a JPEG preview of [sourceBytes] under [config] for interactive UI
  /// inspection in the Virtual Light & Environment Lab.
  static Uint8List encodePreviewJpeg(
    Uint8List sourceBytes,
    VirtualEnvironmentConfig config, {
    int previewSize = 256,
    int quality = 85,
  }) {
    if (config.isIdentity) return sourceBytes;
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) return sourceBytes;
    final upright = img.bakeOrientation(decoded);
    final augmented = apply(upright, config, outputSize: previewSize);
    return Uint8List.fromList(img.encodeJpg(augmented, quality: quality));
  }

  /// Plans a balanced set of virtual lighting & environment variations across
  /// [shotCount] captured angles so every real-world condition is covered while
  /// keeping inference fast (~20–36 virtual variants total).
  static List<VirtualSimulationTask> buildSimulationPlan({
    required int shotCount,
    VirtualEnvironmentConfig? customConfig,
    int maxVariants = 30,
  }) {
    if (shotCount <= 0) return const [];
    final tasks = <VirtualSimulationTask>[];

    // Always include environment-isolated & low-light/bright variants on
    // evenly spaced anchor angles so changed-background + dim-room cases work
    // from multiple views.
    final anchorIndices = <int>{
      0,
      if (shotCount > 2) shotCount ~/ 2,
      if (shotCount > 1) shotCount - 1,
    }.toList();

    for (final idx in anchorIndices) {
      for (final preset in const [
        VirtualEnvironmentConfig.dimMorning,
        VirtualEnvironmentConfig.brightDaylight,
        VirtualEnvironmentConfig.isolatedEnvironment,
      ]) {
        if (tasks.length >= maxVariants) break;
        tasks.add(VirtualSimulationTask(shotIndex: idx, config: preset));
      }
    }

    // Distribute the remaining lighting, color-temp, shadow, and framing
    // jitter presets across every captured angle.
    const secondaryPresets = [
      VirtualEnvironmentConfig.lowLight,
      VirtualEnvironmentConfig.warmLamp,
      VirtualEnvironmentConfig.coolWindow,
      VirtualEnvironmentConfig.sideShadowLeft,
      VirtualEnvironmentConfig.sideShadowRight,
      VirtualEnvironmentConfig.closerTilt,
      VirtualEnvironmentConfig.fartherTilt,
    ];

    for (var i = 0; i < shotCount && tasks.length < maxVariants; i++) {
      final presetA = secondaryPresets[i % secondaryPresets.length];
      final presetB = secondaryPresets[(i + 3) % secondaryPresets.length];
      tasks.add(VirtualSimulationTask(shotIndex: i, config: presetA));
      if (tasks.length < maxVariants) {
        tasks.add(VirtualSimulationTask(shotIndex: i, config: presetB));
      }
    }

    // Include user's custom interactive Virtual Lab setting on key angles if
    // tweaked away from neutral.
    if (customConfig != null && !customConfig.isIdentity) {
      for (final idx in anchorIndices) {
        tasks.add(VirtualSimulationTask(shotIndex: idx, config: customConfig));
      }
    }

    return tasks;
  }
}
