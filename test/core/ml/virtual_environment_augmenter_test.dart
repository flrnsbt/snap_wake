import 'dart:typed_data';

import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/core/ml/virtual_environment_augmenter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

List<double> _basisVec(Map<int, double> weights) {
  final vec = List<double>.filled(ObjectEmbeddingService.embeddingSize, 0.0);
  weights.forEach((k, v) => vec[k] = v);
  return vec;
}

void main() {
  test('VirtualEnvironmentConfig round-trips through JSON', () {
    const config = VirtualEnvironmentConfig(
      brightness: -0.22,
      contrast: 1.12,
      colorTemperature: 0.65,
      directionalLight: -0.45,
      backgroundSuppression: 0.75,
      scaleJitter: 1.1,
      rotationDegrees: 6.5,
      presetId: 'custom_night',
    );

    final restored = VirtualEnvironmentConfig.fromJson(config.toJson());
    expect(restored, config);
    expect(restored.isIdentity, isFalse);
    expect(VirtualEnvironmentConfig.identity.isIdentity, isTrue);
  });

  test(
    'VirtualEnvironmentAugmenter applies lighting, temperature, and BG isolation without black borders',
    () {
      final src = img.Image(width: 64, height: 64);
      for (var y = 0; y < 64; y++) {
        for (var x = 0; x < 64; x++) {
          final isCenter = (x - 32).abs() <= 12 && (y - 32).abs() <= 12;
          src.setPixelRgb(
            x,
            y,
            isCenter ? 180 : 120,
            isCenter ? 140 : 190,
            isCenter ? 100 : 210,
          );
        }
      }

      final dim = VirtualEnvironmentAugmenter.apply(
        src,
        VirtualEnvironmentConfig.dimMorning,
        outputSize: 48,
      );
      expect(dim.getPixel(24, 24).r, lessThan(160));

      final warm = VirtualEnvironmentAugmenter.apply(
        src,
        VirtualEnvironmentConfig.warmLamp,
        outputSize: 48,
      );
      expect(warm.getPixel(24, 24).r, greaterThan(warm.getPixel(24, 24).b));

      final rotated = VirtualEnvironmentAugmenter.apply(
        src,
        VirtualEnvironmentConfig.fartherTilt,
        outputSize: 48,
      );
      // Clamped edge sampling guarantees corners are never zeroed out.
      final corner = rotated.getPixel(0, 0);
      expect(corner.r + corner.g + corner.b, greaterThan(150));

      final isolated = VirtualEnvironmentAugmenter.apply(
        src,
        VirtualEnvironmentConfig.isolatedEnvironment,
        outputSize: 48,
      );
      final outerCorner = isolated.getPixel(1, 1);
      final centerPixel = isolated.getPixel(24, 24);
      expect(outerCorner.b, lessThan(130));
      expect(centerPixel.r, greaterThan(150));

      final previewBytes = VirtualEnvironmentAugmenter.encodePreviewJpeg(
        Uint8List.fromList(img.encodeJpg(src)),
        VirtualEnvironmentConfig.coolWindow,
        previewSize: 48,
      );
      expect(img.decodeJpg(previewBytes), isNotNull);
    },
  );

  test(
    'VirtualEnvironmentAugmenter.buildSimulationPlan covers angles and custom config',
    () {
      const custom = VirtualEnvironmentConfig(brightness: -0.15);
      final plan = VirtualEnvironmentAugmenter.buildSimulationPlan(
        shotCount: 6,
        customConfig: custom,
      );
      expect(plan.length, greaterThanOrEqualTo(15));
      expect(plan.any((t) => t.config == custom), isTrue);
      expect(
        plan.any((t) => t.config == VirtualEnvironmentConfig.isolatedEnvironment),
        isTrue,
      );
    },
  );

  test(
    'ObjectEmbeddingService.scoreMatch rejects background-only match and rewards moved-environment center match',
    () {
      final refWindow = _basisVec({0: 1.0});
      final refCenter = _basisVec({1: 1.0});
      final refAugmented = _basisVec({0: 0.9, 2: 0.4359});

      // Different object in front of the same desk: window matches somewhat,
      // center foreground disagrees strongly.
      final wrongObject = MultiCropEmbeddings(
        window: _basisVec({0: 0.78, 3: 0.6258}),
        center: _basisVec({4: 1.0}),
      );
      final rejected = ObjectEmbeddingService.scoreMatch(
        live: wrongObject,
        windowBank: [refWindow],
        centerBank: [refCenter],
        augmentedBank: [refAugmented],
      );
      expect(rejected.score, lessThan(0.55));

      // Same object moved to a new table: outer window shifts slightly,
      // foreground center matches strongly.
      final movedEnv = MultiCropEmbeddings(
        window: _basisVec({0: 0.65, 3: 0.7599}),
        center: _basisVec({1: 0.88, 5: 0.4750}),
      );
      final accepted = ObjectEmbeddingService.scoreMatch(
        live: movedEnv,
        windowBank: [refWindow],
        centerBank: [refCenter],
        augmentedBank: [refAugmented],
      );
      expect(accepted.score, greaterThanOrEqualTo(0.75));
    },
  );
}
