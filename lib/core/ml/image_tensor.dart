import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraImage, ImageFormatGroup;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image/image.dart' as img;

/// Lightweight visual quality stats computed from a grayscale luma grid.
class FrameQualityMetrics {
  const FrameQualityMetrics({
    required this.meanLuma,
    required this.maxLuma,
    required this.minLuma,
    required this.contrastSpread,
    required this.centerEdgeEnergy,
  });

  final double meanLuma;
  final int maxLuma;
  final int minLuma;
  final int contrastSpread;
  final double centerEdgeEnergy;

  bool get isTooDark => maxLuma < 24 || meanLuma < 12.0;
  bool get isDim => meanLuma < 65.0;
  bool get isLowDetail => centerEdgeEnergy < 2.0 && contrastSpread < 22;
}

/// Computes brightness, contrast, and center edge sharpness on a
/// [gridSize]x[gridSize] grayscale luma grid (`0..255`).
FrameQualityMetrics analyzeLumaGrid(Uint8List grid, {int gridSize = 24}) {
  if (grid.isEmpty) {
    return const FrameQualityMetrics(
      meanLuma: 0,
      maxLuma: 0,
      minLuma: 0,
      contrastSpread: 0,
      centerEdgeEnergy: 0,
    );
  }

  var sum = 0;
  var maxVal = 0;
  var minVal = 255;
  for (final v in grid) {
    sum += v;
    if (v > maxVal) maxVal = v;
    if (v < minVal) minVal = v;
  }

  final margin = math.max(1, gridSize ~/ 6);
  var edgeSum = 0;
  var edgeCount = 0;
  for (var y = margin; y < gridSize - margin - 1; y++) {
    for (var x = margin; x < gridSize - margin - 1; x++) {
      final c = grid[y * gridSize + x];
      final rx = grid[y * gridSize + x + 1];
      final by = grid[(y + 1) * gridSize + x];
      edgeSum += (c - rx).abs() + (c - by).abs();
      edgeCount += 2;
    }
  }

  return FrameQualityMetrics(
    meanLuma: sum / grid.length,
    maxLuma: maxVal,
    minLuma: minVal,
    contrastSpread: math.max(0, maxVal - minVal),
    centerEdgeEnergy: edgeCount == 0 ? 0.0 : edgeSum / edgeCount,
  );
}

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
  /// fast motion and brightness analysis inside [cropFraction] of the frame.
  Uint8List toLumaGrid({int gridSize = 24, double cropFraction = 1.0}) {
    if (resolvedFormat == ImageFormatGroup.jpeg && planes.isNotEmpty) {
      return imageBytesToLumaGrid(
        planes.first.bytes,
        gridSize: gridSize,
        cropFraction: cropFraction,
      );
    }

    final normalizedRotation = ((rotationDegrees % 360) + 360) % 360;
    final swapped = normalizedRotation == 90 || normalizedRotation == 270;
    final uprightW = swapped ? height : width;
    final uprightH = swapped ? width : height;

    final clampedFraction = cropFraction.clamp(0.1, 1.0);
    final side = math.max(
      1,
      (math.min(uprightW, uprightH) * clampedFraction).round(),
    );
    final cropLeft = (uprightW - side) ~/ 2;
    final cropTop = (uprightH - side) ~/ 2;

    final grid = Uint8List(gridSize * gridSize);
    for (var y = 0; y < gridSize; y++) {
      final uy = clampedFraction >= 0.999
          ? (y * uprightH) ~/ gridSize
          : cropTop + (y * side) ~/ gridSize;
      for (var x = 0; x < gridSize; x++) {
        final ux = clampedFraction >= 0.999
            ? (x * uprightW) ~/ gridSize
            : cropLeft + (x * side) ~/ gridSize;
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

  /// Converts this frame into an upright NCHW float32 tensor scaled to [0, 1],
  /// optionally standardized with ImageNet channel mean/std ([normalizeImageNet]).
  ///
  /// [cropFraction] controls the square region centered on `(offsetX, offsetY)`
  /// relative to the upright shortest side (`1.0` = full center square).
  Float32List toNchwTensor({
    required int size,
    double cropFraction = 1.0,
    double offsetX = 0.0,
    double offsetY = 0.0,
    bool normalizeImageNet = false,
  }) {
    final format = resolvedFormat;
    if (format == ImageFormatGroup.jpeg) {
      return imageToNchwTensor(
        planes.first.bytes,
        size: size,
        cropFraction: cropFraction,
        offsetX: offsetX,
        offsetY: offsetY,
        normalizeImageNet: normalizeImageNet,
      );
    }
    if (format == ImageFormatGroup.unknown || planes.isEmpty) {
      throw UnsupportedError('Unsupported camera image format: $formatGroup');
    }

    final tensor = _sampleRotatedSquareToNchw(
      width: width,
      height: height,
      size: size,
      rotationDegrees: rotationDegrees,
      cropFraction: cropFraction,
      offsetX: offsetX,
      offsetY: offsetY,
      writeRgb: (sx, sy, data, offset, planeSize) {
        final (r, g, b) = _readSnapshotPixelRgb(this, sx, sy);
        data[offset] = r / 255.0;
        data[planeSize + offset] = g / 255.0;
        data[2 * planeSize + offset] = b / 255.0;
      },
    );
    return normalizeImageNet
        ? applyImageNetNormalization(tensor, size: size)
        : tensor;
  }

  /// Encodes an upright downscaled JPEG thumbnail from this snapshot,
  /// optionally square-cropped to [cropFraction] of the shortest side.
  Uint8List toJpeg({
    int maxDimension = 640,
    int quality = 80,
    double cropFraction = 1.0,
  }) {
    final format = resolvedFormat;
    if (format == ImageFormatGroup.jpeg) {
      return encodeReferenceJpeg(
        planes.first.bytes,
        maxDimension: maxDimension,
        quality: quality,
        cropFraction: cropFraction,
      );
    }
    if (format == ImageFormatGroup.unknown || planes.isEmpty) {
      throw UnsupportedError('Unsupported camera image format: $formatGroup');
    }

    final normalizedRotation = ((rotationDegrees % 360) + 360) % 360;
    final swapped = normalizedRotation == 90 || normalizedRotation == 270;
    final uprightW = swapped ? height : width;
    final uprightH = swapped ? width : height;

    final clampedFraction = cropFraction.clamp(0.1, 1.0);
    final int regionLeft;
    final int regionTop;
    final int regionW;
    final int regionH;
    if (clampedFraction < 0.999) {
      final side = math.max(
        1,
        (math.min(uprightW, uprightH) * clampedFraction).round(),
      );
      regionLeft = (uprightW - side) ~/ 2;
      regionTop = (uprightH - side) ~/ 2;
      regionW = side;
      regionH = side;
    } else {
      regionLeft = 0;
      regionTop = 0;
      regionW = uprightW;
      regionH = uprightH;
    }

    final longest = math.max(regionW, regionH);
    final scale = longest > maxDimension ? maxDimension / longest : 1.0;
    final outW = math.max(1, (regionW * scale).round());
    final outH = math.max(1, (regionH * scale).round());

    final outImage = img.Image(width: outW, height: outH);
    for (var y = 0; y < outH; y++) {
      final uy = regionTop + (y * regionH) ~/ outH;
      for (var x = 0; x < outW; x++) {
        final ux = regionLeft + (x * regionW) ~/ outW;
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

/// Decodes encoded image [bytes] (baking EXIF orientation) into a
/// [gridSize]x[gridSize] grayscale grid.
Uint8List imageBytesToLumaGrid(
  Uint8List bytes, {
  int gridSize = 24,
  double cropFraction = 1.0,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode image bytes.');
  }
  final upright = img.bakeOrientation(decoded);
  final clampedFraction = cropFraction.clamp(0.1, 1.0);
  final img.Image source;
  if (clampedFraction < 0.999) {
    final side = math.max(
      1,
      (math.min(upright.width, upright.height) * clampedFraction).round(),
    );
    source = img.copyCrop(
      upright,
      x: (upright.width - side) ~/ 2,
      y: (upright.height - side) ~/ 2,
      width: side,
      height: side,
    );
  } else {
    source = upright;
  }

  final resized = img.copyResize(source, width: gridSize, height: gridSize);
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

/// Prepares encoded image bytes (PNG/JPEG/etc., baking EXIF orientation) as an
/// NCHW float32 tensor with RGB channels scaled to [0, 1] (or standardized
/// with ImageNet mean/std when [normalizeImageNet] is true).
Float32List imageToNchwTensor(
  Uint8List imageBytes, {
  required int size,
  double cropFraction = 1.0,
  double offsetX = 0.0,
  double offsetY = 0.0,
  bool normalizeImageNet = false,
}) {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode image bytes.');
  }
  final upright = img.bakeOrientation(decoded);
  return rgbImageToNchwTensor(
    upright,
    size: size,
    cropFraction: cropFraction,
    offsetX: offsetX,
    offsetY: offsetY,
    normalizeImageNet: normalizeImageNet,
  );
}

/// Converts an already-decoded upright [img.Image] into an NCHW float32 tensor
/// scaled to [0, 1] using a centered square crop of [cropFraction], or
/// standardized with ImageNet mean/std when [normalizeImageNet] is true.
Float32List rgbImageToNchwTensor(
  img.Image image, {
  required int size,
  double cropFraction = 1.0,
  double offsetX = 0.0,
  double offsetY = 0.0,
  bool normalizeImageNet = false,
}) {
  final clampedFraction = cropFraction.clamp(0.1, 1.0);
  final minSide = math.min(image.width, image.height);
  final side = math.max(1, (minSide * clampedFraction).round());
  final maxLeft = math.max(0, image.width - side);
  final maxTop = math.max(0, image.height - side);
  final left = ((image.width - side) / 2 + offsetX * (image.width - side) / 2)
      .round()
      .clamp(0, maxLeft);
  final top = ((image.height - side) / 2 + offsetY * (image.height - side) / 2)
      .round()
      .clamp(0, maxTop);

  final img.Image square =
      (left == 0 && top == 0 && side == image.width && side == image.height)
      ? image
      : img.copyCrop(image, x: left, y: top, width: side, height: side);
  final img.Image resized = square.width == size && square.height == size
      ? square
      : img.copyResize(square, width: size, height: size);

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
  return normalizeImageNet
      ? applyImageNetNormalization(data, size: size)
      : data;
}

/// Applies standard ImageNet channel mean `[0.485, 0.456, 0.406]` and std
/// `[0.229, 0.224, 0.225]` in-place/copy on a `[0, 1]` NCHW float32 tensor.
Float32List applyImageNetNormalization(
  Float32List tensor, {
  required int size,
}) {
  final planeSize = size * size;
  if (tensor.length < 3 * planeSize) return Float32List.fromList(tensor);
  final out = Float32List(3 * planeSize);
  const meanR = 0.485;
  const meanG = 0.456;
  const meanB = 0.406;
  const invStdR = 1.0 / 0.229;
  const invStdG = 1.0 / 0.224;
  const invStdB = 1.0 / 0.225;
  for (var i = 0; i < planeSize; i++) {
    out[i] = (tensor[i] - meanR) * invStdR;
    out[planeSize + i] = (tensor[planeSize + i] - meanG) * invStdG;
    out[2 * planeSize + i] = (tensor[2 * planeSize + i] - meanB) * invStdB;
  }
  return out;
}

/// Produces an exposure- and white-balance-normalized copy of an NCHW `[0, 1]`
/// float32 tensor to help match objects in very dim, harsh, or color-tinted
/// lighting.
Float32List autoNormalizeNchwTensor(Float32List tensor, {required int size}) {
  final planeSize = size * size;
  if (tensor.length < 3 * planeSize || planeSize == 0) {
    return Float32List.fromList(tensor);
  }

  var sumR = 0.0;
  var sumG = 0.0;
  var sumB = 0.0;
  var minLum = 1.0;
  var maxLum = 0.0;

  for (var i = 0; i < planeSize; i++) {
    final r = tensor[i];
    final g = tensor[planeSize + i];
    final b = tensor[2 * planeSize + i];
    sumR += r;
    sumG += g;
    sumB += b;
    final lum = 0.299 * r + 0.587 * g + 0.114 * b;
    if (lum < minLum) minLum = lum;
    if (lum > maxLum) maxLum = lum;
  }

  final meanR = math.max(0.02, sumR / planeSize);
  final meanG = math.max(0.02, sumG / planeSize);
  final meanB = math.max(0.02, sumB / planeSize);
  final meanLum = (0.299 * meanR + 0.587 * meanG + 0.114 * meanB).clamp(
    0.04,
    0.96,
  );

  // Mild gray-world balance (50% strength so true object colors are preserved).
  final wbR = 0.5 + 0.5 * (meanLum / meanR).clamp(0.7, 1.45);
  final wbG = 0.5 + 0.5 * (meanLum / meanG).clamp(0.7, 1.45);
  final wbB = 0.5 + 0.5 * (meanLum / meanB).clamp(0.7, 1.45);

  final span = math.max(0.18, maxLum - minLum);
  final contrastGain = (0.88 / span).clamp(0.85, 2.1);
  // Lift dim frames toward ~0.46 mid-level via gamma.
  final gamma = meanLum < 0.36
      ? (math.log(0.46) / math.log(meanLum)).clamp(0.55, 1.0)
      : (meanLum > 0.72
            ? (math.log(0.55) / math.log(meanLum)).clamp(1.0, 1.45)
            : 1.0);

  final out = Float32List(3 * planeSize);
  for (var i = 0; i < planeSize; i++) {
    final r0 = ((tensor[i] - minLum) * contrastGain).clamp(0.0, 1.0) * wbR;
    final g0 =
        ((tensor[planeSize + i] - minLum) * contrastGain).clamp(0.0, 1.0) * wbG;
    final b0 =
        ((tensor[2 * planeSize + i] - minLum) * contrastGain).clamp(0.0, 1.0) *
        wbB;

    out[i] = gamma == 1.0
        ? r0.clamp(0.0, 1.0)
        : math.pow(r0.clamp(0.0, 1.0), gamma).toDouble();
    out[planeSize + i] = gamma == 1.0
        ? g0.clamp(0.0, 1.0)
        : math.pow(g0.clamp(0.0, 1.0), gamma).toDouble();
    out[2 * planeSize + i] = gamma == 1.0
        ? b0.clamp(0.0, 1.0)
        : math.pow(b0.clamp(0.0, 1.0), gamma).toDouble();
  }
  return out;
}

/// Converts a live [CameraImage] directly into an NCHW float32 tensor scaled
/// to [0, 1] by center-cropping and sampling [size]x[size] pixels.
Float32List cameraImageToNchwTensor(
  CameraImage image, {
  required int size,
  int rotationDegrees = 0,
  double cropFraction = 1.0,
}) {
  return CameraFrameSnapshot.fromCameraImage(
    image,
    rotationDegrees: rotationDegrees,
  ).toNchwTensor(size: size, cropFraction: cropFraction);
}

/// Converts a live [CameraImage] into a downscaled JPEG byte buffer, applying
/// [rotationDegrees] so the resulting thumbnail is upright.
Uint8List cameraImageToJpeg(
  CameraImage image, {
  int maxDimension = 640,
  int quality = 80,
  int rotationDegrees = 0,
  double cropFraction = 1.0,
}) {
  return CameraFrameSnapshot.fromCameraImage(
    image,
    rotationDegrees: rotationDegrees,
  ).toJpeg(
    maxDimension: maxDimension,
    quality: quality,
    cropFraction: cropFraction,
  );
}

/// Converts BGRA8888 bytes into an NCHW float32 tensor scaled to [0, 1].
Float32List bgra8888ToNchwTensor(
  Uint8List bytes, {
  required int width,
  required int height,
  required int bytesPerRow,
  required int size,
  int rotationDegrees = 0,
  double cropFraction = 1.0,
}) {
  return CameraFrameSnapshot(
    width: width,
    height: height,
    formatGroup: ImageFormatGroup.bgra8888,
    rotationDegrees: rotationDegrees,
    planes: [
      CameraPlaneData(bytes: bytes, bytesPerRow: bytesPerRow, bytesPerPixel: 4),
    ],
  ).toNchwTensor(size: size, cropFraction: cropFraction);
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
  double cropFraction = 1.0,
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
  ).toNchwTensor(size: size, cropFraction: cropFraction);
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
  double cropFraction = 1.0,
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
  ).toNchwTensor(size: size, cropFraction: cropFraction);
}

/// Downscales encoded image [bytes] (baking EXIF orientation) to at most
/// [maxDimension] and encodes JPEG.
Uint8List encodeReferenceJpeg(
  Uint8List bytes, {
  int maxDimension = 640,
  int quality = 80,
  double cropFraction = 1.0,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode image bytes.');
  }
  final upright = img.bakeOrientation(decoded);
  final clampedFraction = cropFraction.clamp(0.1, 1.0);
  final img.Image source;
  if (clampedFraction < 0.999) {
    final side = math.max(
      1,
      (math.min(upright.width, upright.height) * clampedFraction).round(),
    );
    source = img.copyCrop(
      upright,
      x: (upright.width - side) ~/ 2,
      y: (upright.height - side) ~/ 2,
      width: side,
      height: side,
    );
  } else {
    source = upright;
  }

  final longest = math.max(source.width, source.height);
  final resized = longest > maxDimension
      ? img.copyResize(
          source,
          width: source.width >= source.height ? maxDimension : null,
          height: source.height > source.width ? maxDimension : null,
        )
      : source;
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
  double cropFraction = 1.0,
  double offsetX = 0.0,
  double offsetY = 0.0,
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

  final clampedFraction = cropFraction.clamp(0.1, 1.0);
  final minDim = math.min(uprightW, uprightH);
  final side = math.max(1, (minDim * clampedFraction).round());
  final maxLeft = math.max(0, uprightW - side);
  final maxTop = math.max(0, uprightH - side);
  final cropLeft = ((uprightW - side) / 2 + offsetX * (uprightW - side) / 2)
      .round()
      .clamp(0, maxLeft);
  final cropTop = ((uprightH - side) / 2 + offsetY * (uprightH - side) / 2)
      .round()
      .clamp(0, maxTop);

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
