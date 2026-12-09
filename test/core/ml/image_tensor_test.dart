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
}
