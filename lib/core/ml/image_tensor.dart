import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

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
