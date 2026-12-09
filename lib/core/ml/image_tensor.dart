import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraImage, ImageFormatGroup;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image/image.dart' as img;

/// Immutable, owned copy of a camera plane's bytes and stride metadata.
class CameraPlaneData {
  const CameraPlaneData({
    required this.bytes,
    required this.bytesPerRow,
    this.bytesPerPixel,
  });

  final Uint8List bytes;
  final int bytesPerRow;
  final int? bytesPerPixel;
}

/// Synchronous, GC-owned snapshot of a [CameraImage] frame.
///
/// Copying plane bytes synchronously inside the stream callback ensures the
/// native camera pipeline cannot recycle or zero the buffers while async ML
/// inference or JPEG encoding runs.
class CameraFrameSnapshot {
  const CameraFrameSnapshot({
    required this.width,
    required this.height,
    required this.formatGroup,
    required this.planes,
    this.rawFormat,
    this.rotationDegrees = 0,
  });

  /// Captures an owned snapshot synchronously from [image].
  factory CameraFrameSnapshot.fromCameraImage(
    CameraImage image, {
    int rotationDegrees = 0,
  }) {
    return CameraFrameSnapshot(
      width: image.width,
      height: image.height,
      formatGroup: image.format.group,
      rawFormat: image.format.raw,
      rotationDegrees: rotationDegrees,
      planes: [
        for (final plane in image.planes)
          CameraPlaneData(
            bytes: Uint8List.fromList(plane.bytes),
            bytesPerRow: plane.bytesPerRow,
            bytesPerPixel: plane.bytesPerPixel,
          ),
      ],
    );
  }

  final int width;
  final int height;
  final ImageFormatGroup formatGroup;
  final dynamic rawFormat;
  final List<CameraPlaneData> planes;
  final int rotationDegrees;

  /// Whether a 4-channel plane is ordered as `[R, G, B, A]` (such as
  /// `camera_web`'s `raw: 'rgba8888'`) rather than `[B, G, R, A]`.
  bool get isRgba8888 =>
      rawFormat == 'rgba8888' ||
      (kIsWeb &&
          formatGroup == ImageFormatGroup.unknown &&
          resolvedFormat == ImageFormatGroup.bgra8888);

  /// Resolves the effective pixel layout even when a platform reports
  /// [ImageFormatGroup.unknown].
  ImageFormatGroup get resolvedFormat {
    if (formatGroup != ImageFormatGroup.unknown) return formatGroup;
    if (planes.length >= 3) return ImageFormatGroup.yuv420;
    if (planes.length == 2) return ImageFormatGroup.yuv420;
    if (planes.length == 1) {
      final p = planes.first;
      if (p.bytes.length >= 2 && p.bytes[0] == 0xFF && p.bytes[1] == 0xD8) {
        return ImageFormatGroup.jpeg;
      }
      if (p.bytesPerRow >= width * 4 &&
          p.bytes.length >= p.bytesPerRow * height) {
        return ImageFormatGroup.bgra8888;
      }
      if (p.bytes.length >= (width * height * 3) ~/ 2) {
        return ImageFormatGroup.nv21;
      }
    }
    return ImageFormatGroup.unknown;
  }

  /// Extracts a [gridSize]x[gridSize] upright grayscale grid (`0..255`) for
  /// fast motion and brightness analysis.
  Uint8List toLumaGrid({int gridSize = 24}) {
    if (resolvedFormat == ImageFormatGroup.jpeg && planes.isNotEmpty) {
      return imageBytesToLumaGrid(planes.first.bytes, gridSize: gridSize);
    }

    final normalizedRotation = ((rotationDegrees % 360) + 360) % 360;
    final swapped = normalizedRotation == 90 || normalizedRotation == 270;
    final uprightW = swapped ? height : width;
    final uprightH = swapped ? width : height;

    final grid = Uint8List(gridSize * gridSize);
    for (var y = 0; y < gridSize; y++) {
      final uy = (y * uprightH) ~/ gridSize;
      for (var x = 0; x < gridSize; x++) {
        final ux = (x * uprightW) ~/ gridSize;
        final (sx, sy) = _mapUprightToSensor(
          ux,
          uy,
          width: width,
          height: height,
          rotation: normalizedRotation,
        );
        final (r, g, b) = _readSnapshotPixelRgb(this, sx, sy);
        grid[y * gridSize + x] = ((r * 77 + g * 150 + b * 29) >> 8).clamp(
          0,
          255,
        );
      }
    }
    return grid;
  }

  /// Converts this frame into an upright NCHW float32 tensor scaled to [0, 1].
  Float32List toNchwTensor({required int size}) {
    final format = resolvedFormat;
    if (format == ImageFormatGroup.jpeg) {
      return imageToNchwTensor(planes.first.bytes, size: size);
    }
    if (format == ImageFormatGroup.unknown || planes.isEmpty) {
      throw UnsupportedError('Unsupported camera image format: $formatGroup');
    }

    return _sampleRotatedSquareToNchw(
      width: width,
      height: height,
      size: size,
      rotationDegrees: rotationDegrees,
      writeRgb: (sx, sy, data, offset, planeSize) {
        final (r, g, b) = _readSnapshotPixelRgb(this, sx, sy);
        data[offset] = r / 255.0;
        data[planeSize + offset] = g / 255.0;
        data[2 * planeSize + offset] = b / 255.0;
      },
    );
  }

  /// Encodes an upright downscaled JPEG thumbnail from this snapshot.
  Uint8List toJpeg({int maxDimension = 640, int quality = 80}) {
    final format = resolvedFormat;
    if (format == ImageFormatGroup.jpeg) {
      return encodeReferenceJpeg(
        planes.first.bytes,
        maxDimension: maxDimension,
        quality: quality,
      );
    }
    if (format == ImageFormatGroup.unknown || planes.isEmpty) {
      throw UnsupportedError('Unsupported camera image format: $formatGroup');
    }

    final normalizedRotation = ((rotationDegrees % 360) + 360) % 360;
    final swapped = normalizedRotation == 90 || normalizedRotation == 270;
    final uprightW = swapped ? height : width;
    final uprightH = swapped ? width : height;

    final longest = math.max(uprightW, uprightH);
    final scale = longest > maxDimension ? maxDimension / longest : 1.0;
    final outW = math.max(1, (uprightW * scale).round());
    final outH = math.max(1, (uprightH * scale).round());

    final outImage = img.Image(width: outW, height: outH);
    for (var y = 0; y < outH; y++) {
      final uy = (y * uprightH) ~/ outH;
      for (var x = 0; x < outW; x++) {
        final ux = (x * uprightW) ~/ outW;
        final (sx, sy) = _mapUprightToSensor(
          ux,
          uy,
          width: width,
          height: height,
          rotation: normalizedRotation,
        );
        final (r, g, b) = _readSnapshotPixelRgb(this, sx, sy);
        outImage.setPixelRgb(x, y, r, g, b);
      }
    }

    return Uint8List.fromList(img.encodeJpg(outImage, quality: quality));
  }
}

/// Decodes encoded image [bytes] into a [gridSize]x[gridSize] grayscale grid.
Uint8List imageBytesToLumaGrid(Uint8List bytes, {int gridSize = 24}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode image bytes.');
  }
  final resized = img.copyResize(decoded, width: gridSize, height: gridSize);
  final grid = Uint8List(gridSize * gridSize);
  for (var y = 0; y < gridSize; y++) {
    for (var x = 0; x < gridSize; x++) {
      final p = resized.getPixel(x, y);
      grid[y * gridSize +
          x] = ((p.r.toInt() * 77 + p.g.toInt() * 150 + p.b.toInt() * 29) >> 8)
          .clamp(0, 255);
    }
  }
  return grid;
}

/// Prepares encoded image bytes (PNG/JPEG/etc.) as an NCHW float32 tensor
/// with RGB channels scaled to [0, 1]: center-crop to square, resize to
/// [size]x[size], layout `[R plane, G plane, B plane]`.
Float32List imageToNchwTensor(Uint8List imageBytes, {required int size}) {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode image bytes.');
  }

  final side = math.min(decoded.width, decoded.height);
  final left = (decoded.width - side) ~/ 2;
  final top = (decoded.height - side) ~/ 2;
  final square = img.copyCrop(
    decoded,
    x: left,
    y: top,
    width: side,
    height: side,
  );
  final resized = img.copyResize(square, width: size, height: size);

  final planeSize = size * size;
  final data = Float32List(3 * planeSize);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final pixel = resized.getPixel(x, y);
      final offset = y * size + x;
      data[offset] = pixel.r / 255.0;
      data[planeSize + offset] = pixel.g / 255.0;
      data[2 * planeSize + offset] = pixel.b / 255.0;
    }
  }
  return data;
}

/// Converts a live [CameraImage] directly into an NCHW float32 tensor scaled
/// to [0, 1] by center-cropping and sampling [size]x[size] pixels.
Float32List cameraImageToNchwTensor(
  CameraImage image, {
  required int size,
  int rotationDegrees = 0,
}) {
  return CameraFrameSnapshot.fromCameraImage(
    image,
    rotationDegrees: rotationDegrees,
  ).toNchwTensor(size: size);
}

/// Converts a live [CameraImage] into a downscaled JPEG byte buffer, applying
/// [rotationDegrees] so the resulting thumbnail is upright.
Uint8List cameraImageToJpeg(
  CameraImage image, {
  int maxDimension = 640,
  int quality = 80,
  int rotationDegrees = 0,
}) {
  return CameraFrameSnapshot.fromCameraImage(
    image,
    rotationDegrees: rotationDegrees,
  ).toJpeg(maxDimension: maxDimension, quality: quality);
}

/// Converts BGRA8888 bytes into an NCHW float32 tensor scaled to [0, 1].
Float32List bgra8888ToNchwTensor(
  Uint8List bytes, {
  required int width,
  required int height,
  required int bytesPerRow,
  required int size,
  int rotationDegrees = 0,
}) {
  return CameraFrameSnapshot(
    width: width,
    height: height,
    formatGroup: ImageFormatGroup.bgra8888,
    rotationDegrees: rotationDegrees,
    planes: [
      CameraPlaneData(bytes: bytes, bytesPerRow: bytesPerRow, bytesPerPixel: 4),
    ],
  ).toNchwTensor(size: size);
}

/// Converts 3-plane YUV420 bytes into an NCHW float32 tensor scaled to [0, 1].
Float32List yuv420ToNchwTensor({
  required Uint8List yBytes,
  required Uint8List uBytes,
  required Uint8List vBytes,
  required int width,
  required int height,
  required int yRowStride,
  required int uvRowStride,
  required int uvPixelStride,
  required int size,
  int rotationDegrees = 0,
}) {
  return CameraFrameSnapshot(
    width: width,
    height: height,
    formatGroup: ImageFormatGroup.yuv420,
    rotationDegrees: rotationDegrees,
    planes: [
      CameraPlaneData(bytes: yBytes, bytesPerRow: yRowStride, bytesPerPixel: 1),
      CameraPlaneData(
        bytes: uBytes,
        bytesPerRow: uvRowStride,
        bytesPerPixel: uvPixelStride,
      ),
      CameraPlaneData(
        bytes: vBytes,
        bytesPerRow: uvRowStride,
        bytesPerPixel: uvPixelStride,
      ),
    ],
  ).toNchwTensor(size: size);
}

/// Converts NV21 bytes into an NCHW float32 tensor scaled to [0, 1].
Float32List nv21ToNchwTensor({
  required Uint8List yBytes,
  Uint8List? uvBytes,
  required int width,
  required int height,
  required int yRowStride,
  required int uvRowStride,
  required int size,
  int rotationDegrees = 0,
}) {
  return CameraFrameSnapshot(
    width: width,
    height: height,
    formatGroup: ImageFormatGroup.nv21,
    rotationDegrees: rotationDegrees,
    planes: [
      CameraPlaneData(bytes: yBytes, bytesPerRow: yRowStride, bytesPerPixel: 1),
      if (uvBytes != null)
        CameraPlaneData(
          bytes: uvBytes,
          bytesPerRow: uvRowStride,
          bytesPerPixel: 2,
        ),
    ],
  ).toNchwTensor(size: size);
}

/// Downscales encoded image [bytes] to at most [maxDimension] and encodes JPEG.
Uint8List encodeReferenceJpeg(
  Uint8List bytes, {
  int maxDimension = 640,
  int quality = 80,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode image bytes.');
  }
  final longest = math.max(decoded.width, decoded.height);
  final resized = longest > maxDimension
      ? img.copyResize(
          decoded,
          width: decoded.width >= decoded.height ? maxDimension : null,
          height: decoded.height > decoded.width ? maxDimension : null,
        )
      : decoded;
  return Uint8List.fromList(img.encodeJpg(resized, quality: quality));
}

(int, int) _mapUprightToSensor(
  int ux,
  int uy, {
  required int width,
  required int height,
  required int rotation,
}) {
  final (sx, sy) = switch (rotation) {
    90 => (uy, height - 1 - ux),
    180 => (width - 1 - ux, height - 1 - uy),
    270 => (width - 1 - uy, ux),
    _ => (ux, uy),
  };
  return (sx.clamp(0, width - 1), sy.clamp(0, height - 1));
}

Float32List _sampleRotatedSquareToNchw({
  required int width,
  required int height,
  required int size,
  required int rotationDegrees,
  required void Function(
    int sx,
    int sy,
    Float32List data,
    int offset,
    int planeSize,
  )
  writeRgb,
}) {
  final normalizedRotation = ((rotationDegrees % 360) + 360) % 360;
  final swapped = normalizedRotation == 90 || normalizedRotation == 270;
  final uprightW = swapped ? height : width;
  final uprightH = swapped ? width : height;

  final side = math.min(uprightW, uprightH);
  final cropLeft = (uprightW - side) ~/ 2;
  final cropTop = (uprightH - side) ~/ 2;

  final planeSize = size * size;
  final data = Float32List(3 * planeSize);

  for (var y = 0; y < size; y++) {
    final uy = cropTop + (y * side) ~/ size;
    for (var x = 0; x < size; x++) {
      final ux = cropLeft + (x * side) ~/ size;
      final (sx, sy) = _mapUprightToSensor(
        ux,
        uy,
        width: width,
        height: height,
        rotation: normalizedRotation,
      );
      writeRgb(sx, sy, data, y * size + x, planeSize);
    }
  }
  return data;
}

(int, int, int) _readSnapshotPixelRgb(
  CameraFrameSnapshot snapshot,
  int x,
  int y,
) {
  final format = snapshot.resolvedFormat;
  final planes = snapshot.planes;

  switch (format) {
    case ImageFormatGroup.bgra8888:
      final plane = planes.first;
      final bytes = plane.bytes;
      final index = y * plane.bytesPerRow + x * 4;
      if (index + 2 >= bytes.length) return (0, 0, 0);
      if (snapshot.isRgba8888) {
        return (bytes[index], bytes[index + 1], bytes[index + 2]);
      }
      return (bytes[index + 2], bytes[index + 1], bytes[index]);

    case ImageFormatGroup.yuv420:
      final yPlane = planes[0];
      final yIndex = y * yPlane.bytesPerRow + x;
      if (yIndex >= yPlane.bytes.length) return (0, 0, 0);
      final luma = yPlane.bytes[yIndex];

      if (planes.length == 2) {
        // iOS BiPlanar YUV420 (NV12): planes[1] is interleaved U, V.
        final uvPlane = planes[1];
        final uvIndex = (y >> 1) * uvPlane.bytesPerRow + (x & ~1);
        if (uvIndex + 1 >= uvPlane.bytes.length) return (luma, luma, luma);
        final u = uvPlane.bytes[uvIndex] - 128;
        final v = uvPlane.bytes[uvIndex + 1] - 128;
        return _yuvToRgb(luma, u, v);
      }

      if (planes.length >= 3) {
        final uPlane = planes[1];
        final vPlane = planes[2];
        final uStride = uPlane.bytesPerPixel ?? 1;
        final vStride = vPlane.bytesPerPixel ?? 1;
        final uIndex = (y >> 1) * uPlane.bytesPerRow + (x >> 1) * uStride;
        final vIndex = (y >> 1) * vPlane.bytesPerRow + (x >> 1) * vStride;
        if (uIndex >= uPlane.bytes.length || vIndex >= vPlane.bytes.length) {
          return (luma, luma, luma);
        }
        final u = uPlane.bytes[uIndex] - 128;
        final v = vPlane.bytes[vIndex] - 128;
        return _yuvToRgb(luma, u, v);
      }
      return (luma, luma, luma);

    case ImageFormatGroup.nv21:
      final yPlane = planes[0];
      final yIndex = y * yPlane.bytesPerRow + x;
      if (yIndex >= yPlane.bytes.length) return (0, 0, 0);
      final luma = yPlane.bytes[yIndex];

      final uvPlane = planes.length > 1 ? planes[1] : null;
      final vuBytes = uvPlane?.bytes ?? yPlane.bytes;
      final vuBase = uvPlane == null ? snapshot.height * yPlane.bytesPerRow : 0;
      final uvRowStride = uvPlane?.bytesPerRow ?? snapshot.width;
      final vuIndex = vuBase + (y >> 1) * uvRowStride + (x & ~1);
      if (vuIndex + 1 >= vuBytes.length) return (luma, luma, luma);
      final v = vuBytes[vuIndex] - 128;
      final u = vuBytes[vuIndex + 1] - 128;
      return _yuvToRgb(luma, u, v);

    case ImageFormatGroup.jpeg:
    case ImageFormatGroup.unknown:
      return (0, 0, 0);
  }
}

(int, int, int) _yuvToRgb(int luma, int u, int v) {
  return (
    (luma + 1.402 * v).round().clamp(0, 255),
    (luma - 0.344136 * u - 0.714136 * v).round().clamp(0, 255),
    (luma + 1.772 * u).round().clamp(0, 255),
  );
}
