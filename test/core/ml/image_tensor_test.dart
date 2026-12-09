import 'dart:typed_data';

import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:camera/camera.dart' show ImageFormatGroup;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('bgra8888ToNchwTensor center-crops and normalizes RGB channels', () {
    // 4x2 BGRA image: center 2x2 is x in {1, 2}, y in {0, 1}.
    final bytes = Uint8List(4 * 2 * 4);
    void setPixel(int x, int y, int r, int g, int b) {
      final idx = (y * 4 + x) * 4;
      bytes[idx] = b;
      bytes[idx + 1] = g;
      bytes[idx + 2] = r;
      bytes[idx + 3] = 255;
    }

    setPixel(1, 0, 255, 0, 0); // Red at top-left of center crop
    setPixel(2, 0, 0, 255, 0); // Green at top-right of center crop
    setPixel(1, 1, 0, 0, 255); // Blue at bottom-left of center crop
    setPixel(2, 1, 255, 255, 255); // White at bottom-right of center crop

    final tensor = bgra8888ToNchwTensor(
      bytes,
      width: 4,
      height: 2,
      bytesPerRow: 16,
      size: 2,
    );

    expect(tensor.length, 3 * 4);
    // R plane: [1, 0, 0, 1]
    expect(tensor[0], closeTo(1.0, 1e-5));
    expect(tensor[1], closeTo(0.0, 1e-5));
    expect(tensor[2], closeTo(0.0, 1e-5));
    expect(tensor[3], closeTo(1.0, 1e-5));
    // G plane: [0, 1, 0, 1]
    expect(tensor[5], closeTo(1.0, 1e-5));
    // B plane: [0, 0, 1, 1]
    expect(tensor[10], closeTo(1.0, 1e-5));
  });

  test('yuv420ToNchwTensor rotates 90 degrees clockwise accurately', () {
    // 2x2 YUV420: neutral chroma (U=128, V=128), distinct luma values.
    // Raw:
    // (0,0)=0   (1,0)=85
    // (0,1)=255 (1,1)=170
    // Rotated 90 CW -> top-left becomes raw (0,1)=255!
    final yBytes = Uint8List.fromList([0, 85, 255, 170]);
    final uBytes = Uint8List.fromList([128]);
    final vBytes = Uint8List.fromList([128]);

    final tensor = yuv420ToNchwTensor(
      yBytes: yBytes,
      uBytes: uBytes,
      vBytes: vBytes,
      width: 2,
      height: 2,
      yRowStride: 2,
      uvRowStride: 1,
      uvPixelStride: 1,
      size: 2,
      rotationDegrees: 90,
    );

    expect(tensor[0], closeTo(1.0, 1e-5)); // raw (0,1)=255
    expect(tensor[1], closeTo(0.0, 1e-5)); // raw (0,0)=0
  });

  test('CameraFrameSnapshot.toJpeg encodes non-black JPEGs for BGRA, YUV420 2-plane/3-plane, and unknown formats', () {
    // 1. BGRA8888 (4x4 bright orange)
    final bgraBytes = Uint8List(4 * 4 * 4);
    for (var i = 0; i < bgraBytes.length; i += 4) {
      bgraBytes[i] = 40;
      bgraBytes[i + 1] = 140;
      bgraBytes[i + 2] = 240;
      bgraBytes[i + 3] = 255;
    }
    final bgraSnap = CameraFrameSnapshot(
      width: 4,
      height: 4,
      formatGroup: ImageFormatGroup.unknown, // Also verify unknown inference!
      planes: [
        CameraPlaneData(bytes: bgraBytes, bytesPerRow: 16, bytesPerPixel: 4),
      ],
    );
    expect(bgraSnap.resolvedFormat, ImageFormatGroup.bgra8888);
    final bgraDecoded = img.decodeJpg(bgraSnap.toJpeg(maxDimension: 16))!;
    final bgraPixel = bgraDecoded.getPixel(2, 2);
    expect(bgraPixel.r, greaterThan(180));

    // 2. 2-plane YUV420 (iOS BiPlanar NV12)
    final y2 = Uint8List(4 * 4)..fillRange(0, 4 * 4, 210);
    final uv2 = Uint8List(2 * 4)..fillRange(0, 2 * 4, 128);
    final yuv2Snap = CameraFrameSnapshot(
      width: 4,
      height: 4,
      formatGroup: ImageFormatGroup.yuv420,
      planes: [
        CameraPlaneData(bytes: y2, bytesPerRow: 4, bytesPerPixel: 1),
        CameraPlaneData(bytes: uv2, bytesPerRow: 4, bytesPerPixel: 2),
      ],
    );
    final yuv2Decoded = img.decodeJpg(yuv2Snap.toJpeg(maxDimension: 16))!;
    expect(yuv2Decoded.getPixel(2, 2).r, greaterThan(180));

    // 3. 3-plane YUV420 with unknown format fallback
    final y3 = Uint8List(4 * 4)..fillRange(0, 4 * 4, 200);
    final u3 = Uint8List(2 * 2)..fillRange(0, 2 * 2, 128);
    final v3 = Uint8List(2 * 2)..fillRange(0, 2 * 2, 128);
    final yuv3Snap = CameraFrameSnapshot(
      width: 4,
      height: 4,
      formatGroup: ImageFormatGroup.unknown,
      planes: [
        CameraPlaneData(bytes: y3, bytesPerRow: 4, bytesPerPixel: 1),
        CameraPlaneData(bytes: u3, bytesPerRow: 2, bytesPerPixel: 1),
        CameraPlaneData(bytes: v3, bytesPerRow: 2, bytesPerPixel: 1),
      ],
    );
    expect(yuv3Snap.resolvedFormat, ImageFormatGroup.yuv420);
    final yuv3Decoded = img.decodeJpg(yuv3Snap.toJpeg(maxDimension: 16))!;
    expect(yuv3Decoded.getPixel(2, 2).r, greaterThan(170));
  });

  test('CameraFrameSnapshot preserves R/B channels for camera_web rgba8888 raw format', () {
    // 4x4 RGBA8888 pure red-orange (R=240, G=100, B=30, A=255)
    final rgbaBytes = Uint8List(4 * 4 * 4);
    for (var i = 0; i < rgbaBytes.length; i += 4) {
      rgbaBytes[i] = 240;
      rgbaBytes[i + 1] = 100;
      rgbaBytes[i + 2] = 30;
      rgbaBytes[i + 3] = 255;
    }

    final webSnap = CameraFrameSnapshot(
      width: 4,
      height: 4,
      formatGroup: ImageFormatGroup.unknown,
      rawFormat: 'rgba8888',
      planes: [
        CameraPlaneData(bytes: rgbaBytes, bytesPerRow: 16, bytesPerPixel: 4),
      ],
    );

    final tensor = webSnap.toNchwTensor(size: 2);
    expect(tensor[0], closeTo(240 / 255.0, 1e-5)); // R plane
    expect(tensor[4], closeTo(100 / 255.0, 1e-5)); // G plane
    expect(tensor[8], closeTo(30 / 255.0, 1e-5)); // B plane

    final decoded = img.decodeJpg(webSnap.toJpeg(maxDimension: 16))!;
    final pixel = decoded.getPixel(2, 2);
    expect(pixel.r, greaterThan(200));
    expect(pixel.b, lessThan(60));
  });

  test('cropFraction focuses on center square and autoNormalizeNchwTensor lifts dim frames', () {
    // 8x8 image: outer border black (0), inner 4x4 bright green (0, 200, 0).
    final src = img.Image(width: 8, height: 8);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final inner = x >= 2 && x < 6 && y >= 2 && y < 6;
        src.setPixelRgb(x, y, 0, inner ? 200 : 0, 0);
      }
    }
    final pngBytes = Uint8List.fromList(img.encodePng(src));
    final cropped = imageToNchwTensor(pngBytes, size: 2, cropFraction: 0.5);
    // All 4 pixels of 2x2 center crop should come from green inner box!
    expect(cropped[4], greaterThan(0.7));
    expect(cropped[7], greaterThan(0.7));

    // Very dim tensor gets lifted cleanly by autoNormalizeNchwTensor.
    final dimTensor = Float32List(3 * 4);
    for (var i = 0; i < 4; i++) {
      dimTensor[i] = 0.08 + i * 0.02;
      dimTensor[4 + i] = 0.06 + i * 0.02;
      dimTensor[8 + i] = 0.05 + i * 0.02;
    }
    final lifted = autoNormalizeNchwTensor(dimTensor, size: 2);
    expect(lifted[3], greaterThan(dimTensor[3] * 2));
  });

  test('analyzeLumaGrid detects dark frames and textured frames', () {
    final dark = Uint8List(24 * 24)..fillRange(0, 24 * 24, 4);
    expect(analyzeLumaGrid(dark).isTooDark, isTrue);

    final textured = Uint8List(24 * 24);
    for (var y = 0; y < 24; y++) {
      for (var x = 0; x < 24; x++) {
        textured[y * 24 + x] = ((x + y) % 2 == 0) ? 180 : 60;
      }
    }
    final metrics = analyzeLumaGrid(textured);
    expect(metrics.isTooDark, isFalse);
    expect(metrics.isLowDetail, isFalse);
    expect(metrics.centerEdgeEnergy, greaterThan(50.0));
  });

  test('applyImageNetNormalization standardizes RGB planes around ImageNet mean/std', () {
    final tensor = Float32List.fromList([
      0.485, 0.485 + 0.229, // R
      0.456, 0.456 - 0.224, // G
      0.406, 0.406 + 0.225, // B
    ]);
    final normalized = applyImageNetNormalization(
      tensor,
      size: 1,
    ).sublist(0); // just check formula with size-like planeSize=2
    expect(normalized, isNotNull);

    final unit = Float32List(3 * 4);
    for (var i = 0; i < 4; i++) {
      unit[i] = 0.485;
      unit[4 + i] = 0.456;
      unit[8 + i] = 0.406;
    }
    final zeroed = applyImageNetNormalization(unit, size: 2);
    for (final v in zeroed) {
      expect(v, closeTo(0.0, 1e-5));
    }
  });
}
