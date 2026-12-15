import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:ai_alarm/core/services/file_fetch_service/file_fetch_service.dart';
import 'package:camera/camera.dart' show CameraImage;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// Multi-token embeddings extracted in a single DINOv2-Small pass.
///
/// One forward pass outputs `[1, 257, 384]`:
/// - Token `0` (`CLS`) -> [window] (`384`-dim global object appearance)
/// - Inner `8x8` patch tokens -> [center] (`384`-dim foreground core)
/// - Inner `12x12` patches pooled `3x3` -> [spatialGrid] (`9 * 384` layout)
class MultiCropEmbeddings {
  const MultiCropEmbeddings({
    required this.window,
    required this.center,
    this.spatialGrid = const [],
    this.normalizedWindow,
    this.normalizedCenter,
    this.normalizedSpatialGrid,
  });

  final List<double> window;
  final List<double> center;
  final List<double> spatialGrid;
  final List<double>? normalizedWindow;
  final List<double>? normalizedCenter;
  final List<double>? normalizedSpatialGrid;
}

/// Detailed match breakdown returned by [ObjectEmbeddingService.scoreMatch].
class RecognitionMatchResult {
  const RecognitionMatchResult({
    required this.score,
    required this.windowSimilarity,
    required this.centerSimilarity,
    required this.spatialSimilarity,
  });

  final double score;
  final double windowSimilarity;
  final double centerSimilarity;
  final double spatialSimilarity;
}

/// Extracts 384-dim DINOv2-Small instance + spatial patch embeddings via
/// ONNX Runtime for accurate object recognition across angles and lighting.
///
/// Input `pixel_values`: `[1, 3, 224, 224]` RGB float32 standardized with
/// ImageNet mean/std (`[0.485, 0.456, 0.406]` / `[0.229, 0.224, 0.225]`).
/// Output `last_hidden_state`: `[1, 257, 384]` float32 (`1` CLS + `16x16`
/// spatial patch tokens).
class ObjectEmbeddingService {
  ObjectEmbeddingService({
    OnnxRuntime? onnxRuntime,
    FileFetchService? fetchService,
    Uri? modelUrl,
    String? modelLocalPath,
    this.outputName = defaultOutputName,
    this.inputSize = defaultInputSize,
  }) : _ort = onnxRuntime ?? OnnxRuntime(),
       _fetchService = fetchService ?? FileFetchService(),
       _modelFile = modelLocalPath != null
           ? RemoteFile(localPath: modelLocalPath)
           : modelFile;

  static const RemoteFile modelFile = RemoteFile(localPath: defaultModelPath);

  /// Model path relative to the app-support cache and to the deployed site.
  static const defaultModelPath = 'models/dinov2_small_quantized.onnx';
  static const defaultOutputName = 'last_hidden_state';
  static const defaultInputSize = 224;

  static const embeddingSize = 384;
  static const patchGridSide = 16;
  static const spatialGridSide = 3;
  static const spatialGridCellCount = spatialGridSide * spatialGridSide;
  static const spatialGridLength = spatialGridCellCount * embeddingSize;

  /// Fraction of the shortest frame side matching the live [ScanOverlayFrame]
  /// object box (`0.66` overlay + small margin).
  static const double liveWindowCropFraction = 0.68;

  /// Tight inner core crop ratio kept as a constant for compatibility.
  static const double liveCenterCropFraction = 0.49;

  /// Reference photos saved by registration are pre-cropped to `0.72` of the
  /// frame shortest side, so `0.94` maps to `~0.68`.
  static const double referenceSavedCropFraction = 0.72;
  static const double referenceWindowInSavedCrop = 0.94;
  static const double referenceCenterInSavedCrop = 0.68;

  static const _inputName = 'pixel_values';

  /// Discount applied to exposure-normalized similarities — that pass only
  /// exists to rescue dim frames, so it must not outscore the primary one.
  static const double _normalizedPassFactor = 0.97;

  /// Discount for the virtual lighting/tilt bank — synthetic variants can
  /// boost a real match but never carry one on their own.
  static const double _augmentedBankFactor = 0.96;

  /// The spatial floor is relaxed slightly when rescoring against the
  /// augmented bank.
  static const double _augmentedSpatialFloorFactor = 0.94;

  // Blend weights when CLS, center, and spatial signals are all available.
  static const double _windowWeight = 0.25;
  static const double _centerWeight = 0.40;
  static const double _spatialWeight = 0.35;

  // Weights when an angle has no spatial grid (CLS + center only).
  static const double _windowOnlyWeight = 0.45;
  static const double _centerOnlyWeight = 0.55;

  final OnnxRuntime _ort;
  final FileFetchService _fetchService;
  final RemoteFile _modelFile;
  final String outputName;
  final int inputSize;

  OrtSession? _session;
  Future<void> _queue = Future.value();

  bool get isInitialized => _session != null;

  Future<void> initialize() async {
    if (_session != null) return;
    if (kIsWeb) {
      // onnxruntime-web streams the model straight from its URL.
      _session = await _ort.createSession(_modelFile.url.toString());
      return;
    }
    final modelPath = await _fetchService.ensureFilePath(_modelFile);
    _session = await _ort.createSession(
      modelPath,
      options: OrtSessionOptions(intraOpNumThreads: 4),
    );
  }

  /// Rounds embedding floats to 4 decimal places to keep persisted JSON compact
  /// with negligible cosine similarity loss (< 1e-4).
  static List<double> compactEmbedding(List<double> values) {
    return [for (final v in values) (v * 10000.0).round() / 10000.0];
  }

  /// CLS embedding for an encoded reference/enrollment photo.
  Future<List<double>> extractEmbedding(
    Uint8List imageBytes, {
    double cropFraction = 1.0,
  }) async {
    final multi = await extractImageMultiCropEmbeddings(
      imageBytes,
      windowCropFraction: cropFraction,
    );
    return multi.window;
  }

  /// CLS embedding for a pre-built ImageNet-normalized NCHW float32 tensor.
  Future<List<double>> extractTensorEmbedding(Float32List tensor) async {
    final multi = await _enqueue(() => _runTensorMultiToken(tensor));
    return multi.window;
  }

  /// Multi-token embeddings for a pre-built ImageNet-normalized NCHW tensor.
  Future<MultiCropEmbeddings> extractTensorMultiTokenEmbeddings(
    Float32List tensor,
  ) {
    return _enqueue(() => _runTensorMultiToken(tensor));
  }

  /// CLS embedding for a live [CameraImage] frame.
  Future<List<double>> extractCameraImageEmbedding(
    CameraImage image, {
    int rotationDegrees = 0,
    double cropFraction = 1.0,
  }) {
    final snapshot = CameraFrameSnapshot.fromCameraImage(
      image,
      rotationDegrees: rotationDegrees,
    );
    return extractSnapshotEmbedding(snapshot, cropFraction: cropFraction);
  }

  /// CLS embedding for an owned [CameraFrameSnapshot].
  Future<List<double>> extractSnapshotEmbedding(
    CameraFrameSnapshot snapshot, {
    double cropFraction = 1.0,
  }) async {
    final multi = await extractSnapshotMultiCropEmbeddings(
      snapshot,
      windowCropFraction: cropFraction,
    );
    return multi.window;
  }

  /// Extracts CLS, center-patch, and 3x3 spatial-grid embeddings in one pass
  /// from an owned [CameraFrameSnapshot], with optional exposure normalization
  /// for dim/low-contrast frames.
  Future<MultiCropEmbeddings> extractSnapshotMultiCropEmbeddings(
    CameraFrameSnapshot snapshot, {
    double windowCropFraction = liveWindowCropFraction,
    double centerCropFraction = liveCenterCropFraction,
    bool includeNormalized = false,
  }) {
    return _enqueue(() async {
      final raw01 = snapshot.toNchwTensor(
        size: inputSize,
        cropFraction: windowCropFraction,
      );
      final primary = await _runTensorMultiToken(
        applyImageNetNormalization(raw01, size: inputSize),
      );
      if (!includeNormalized) return primary;

      final norm01 = autoNormalizeNchwTensor(raw01, size: inputSize);
      final normalized = await _runTensorMultiToken(
        applyImageNetNormalization(norm01, size: inputSize),
      );
      return MultiCropEmbeddings(
        window: primary.window,
        center: primary.center,
        spatialGrid: primary.spatialGrid,
        normalizedWindow: normalized.window,
        normalizedCenter: normalized.center,
        normalizedSpatialGrid: normalized.spatialGrid,
      );
    });
  }

  /// Extracts CLS, center-patch, and 3x3 spatial-grid embeddings in one pass
  /// from encoded image bytes.
  Future<MultiCropEmbeddings> extractImageMultiCropEmbeddings(
    Uint8List imageBytes, {
    double windowCropFraction = liveWindowCropFraction,
    double centerCropFraction = liveCenterCropFraction,
    bool includeNormalized = false,
  }) {
    return _enqueue(() async {
      final raw01 = imageToNchwTensor(
        imageBytes,
        size: inputSize,
        cropFraction: windowCropFraction,
      );
      final primary = await _runTensorMultiToken(
        applyImageNetNormalization(raw01, size: inputSize),
      );
      if (!includeNormalized) return primary;

      final norm01 = autoNormalizeNchwTensor(raw01, size: inputSize);
      final normalized = await _runTensorMultiToken(
        applyImageNetNormalization(norm01, size: inputSize),
      );
      return MultiCropEmbeddings(
        window: primary.window,
        center: primary.center,
        spatialGrid: primary.spatialGrid,
        normalizedWindow: normalized.window,
        normalizedCenter: normalized.center,
        normalizedSpatialGrid: normalized.spatialGrid,
      );
    });
  }

  /// Highest cosine similarity between [liveImageBytes] and any of the
  /// stored [referenceEmbeddings]. Returns 0.0 for an empty reference list.
  Future<double> maxSimilarity(
    Uint8List liveImageBytes,
    List<List<double>> referenceEmbeddings, {
    double cropFraction = 1.0,
  }) {
    if (referenceEmbeddings.isEmpty) return Future.value(0.0);
    return _enqueue(() async {
      final input = imageToNchwTensor(
        liveImageBytes,
        size: inputSize,
        cropFraction: cropFraction,
        normalizeImageNet: true,
      );
      final live = await _runTensorMultiToken(input);
      return maxSimilarityForEmbedding(live.window, referenceEmbeddings);
    });
  }

  /// Highest cosine similarity between a live [CameraImage] and any of the
  /// stored [referenceEmbeddings]. Returns 0.0 for an empty reference list.
  Future<double> maxSimilarityForCameraImage(
    CameraImage image,
    List<List<double>> referenceEmbeddings, {
    int rotationDegrees = 0,
    double cropFraction = 1.0,
  }) {
    if (referenceEmbeddings.isEmpty) return Future.value(0.0);
    final snapshot = CameraFrameSnapshot.fromCameraImage(
      image,
      rotationDegrees: rotationDegrees,
    );
    return _enqueue(() async {
      final input = snapshot.toNchwTensor(
        size: inputSize,
        cropFraction: cropFraction,
        normalizeImageNet: true,
      );
      final live = await _runTensorMultiToken(input);
      return maxSimilarityForEmbedding(live.window, referenceEmbeddings);
    });
  }

  /// Highest cosine similarity between [embedding] and [referenceEmbeddings].
  static double maxSimilarityForEmbedding(
    List<double> embedding,
    List<List<double>> referenceEmbeddings,
  ) {
    var best = 0.0;
    for (final reference in referenceEmbeddings) {
      if (reference.length != embedding.length) continue;
      final similarity = cosineSimilarity(embedding, reference);
      if (similarity > best) best = similarity;
    }
    return best;
  }

  /// Shift-tolerant 3x3 spatial patch similarity: each cell `(r, c)` in [a]
  /// compares against the best matching cell within `+-1` grid offset in [b].
  ///
  /// Tolerates slight hand framing shifts and tilts while rejecting objects
  /// whose local spatial textures/layouts do not match (e.g. fireplace vs coat).
  static double shiftTolerantSpatialScore(List<double> a, List<double> b) {
    if (a.length != spatialGridLength || b.length != spatialGridLength) {
      return 0.0;
    }

    var total = 0.0;
    for (var r = 0; r < spatialGridSide; r++) {
      for (var c = 0; c < spatialGridSide; c++) {
        final aBase = (r * spatialGridSide + c) * embeddingSize;
        var best = -1.0;
        final rMin = math.max(0, r - 1);
        final rMax = math.min(spatialGridSide - 1, r + 1);
        final cMin = math.max(0, c - 1);
        final cMax = math.min(spatialGridSide - 1, c + 1);

        for (var nr = rMin; nr <= rMax; nr++) {
          for (var nc = cMin; nc <= cMax; nc++) {
            final bBase = (nr * spatialGridSide + nc) * embeddingSize;
            var dot = 0.0;
            for (var k = 0; k < embeddingSize; k++) {
              dot += a[aBase + k] * b[bBase + k];
            }
            if (dot > best) best = dot;
          }
        }
        total += best;
      }
    }
    return (total / spatialGridCellCount).clamp(0.0, 1.0);
  }

  /// Evaluates a live frame against the registered multi-angle DINOv2 banks.
  ///
  /// Couples each registered angle's CLS token, inner `8x8` center-patch token,
  /// and shift-tolerant `3x3` spatial layout grid so both global semantics and
  /// local foreground structure must agree.
  static RecognitionMatchResult scoreMatch({
    required MultiCropEmbeddings live,
    required List<List<double>> windowBank,
    List<List<double>> centerBank = const [],
    List<List<double>> spatialBank = const [],
    List<List<double>> augmentedBank = const [],
    double minCenterFloor = 0.48,
    double minSpatialFloor = 0.48,
  }) {
    if (windowBank.isEmpty && augmentedBank.isEmpty) {
      return const RecognitionMatchResult(
        score: 0.0,
        windowSimilarity: 0.0,
        centerSimilarity: 0.0,
        spatialSimilarity: 0.0,
      );
    }

    var bestScore = 0.0;
    var bestCls = 0.0;
    var bestCenter = 0.0;
    var bestSpatial = 0.0;

    final hasCenterBank = centerBank.isNotEmpty;
    final hasLiveSpatial = live.spatialGrid.length == spatialGridLength;
    final hasSpatialBank = spatialBank.isNotEmpty && hasLiveSpatial;

    for (var i = 0; i < windowBank.length; i++) {
      final refCls = windowBank[i];
      if (refCls.length != live.window.length) continue;

      var clsSim = cosineSimilarity(live.window, refCls);
      if (live.normalizedWindow != null &&
          live.normalizedWindow!.length == refCls.length) {
        final normCls = cosineSimilarity(live.normalizedWindow!, refCls);
        if (normCls * _normalizedPassFactor > clsSim) {
          clsSim = normCls * _normalizedPassFactor;
        }
      }

      var ctrSim = clsSim;
      if (hasCenterBank &&
          i < centerBank.length &&
          centerBank[i].length == live.center.length) {
        ctrSim = cosineSimilarity(live.center, centerBank[i]);
        if (live.normalizedCenter != null &&
            live.normalizedCenter!.length == centerBank[i].length) {
          final normCtr = cosineSimilarity(
            live.normalizedCenter!,
            centerBank[i],
          );
          if (normCtr * _normalizedPassFactor > ctrSim) {
            ctrSim = normCtr * _normalizedPassFactor;
          }
        }
      }

      var gridSim = ctrSim;
      final angleHasSpatial =
          hasSpatialBank &&
          i < spatialBank.length &&
          spatialBank[i].length == spatialGridLength;
      if (angleHasSpatial) {
        gridSim = shiftTolerantSpatialScore(live.spatialGrid, spatialBank[i]);
        if (live.normalizedSpatialGrid != null &&
            live.normalizedSpatialGrid!.length == spatialGridLength) {
          final normGrid = shiftTolerantSpatialScore(
            live.normalizedSpatialGrid!,
            spatialBank[i],
          );
          if (normGrid * _normalizedPassFactor > gridSim) {
            gridSim = normGrid * _normalizedPassFactor;
          }
        }
      }

      double angleScore;
      if (hasCenterBank && ctrSim < minCenterFloor) {
        angleScore = math.min(clsSim, ctrSim);
      } else if (angleHasSpatial && gridSim < minSpatialFloor) {
        angleScore = math.min(clsSim, gridSim);
      } else if (angleHasSpatial) {
        angleScore =
            _windowWeight * clsSim +
            _centerWeight * ctrSim +
            _spatialWeight * gridSim;
      } else if (hasCenterBank) {
        angleScore = _windowOnlyWeight * clsSim + _centerOnlyWeight * ctrSim;
      } else {
        angleScore = clsSim;
      }

      if (angleScore > bestScore) {
        bestScore = angleScore;
        bestCls = clsSim;
        bestCenter = ctrSim;
        bestSpatial = gridSim;
      } else {
        if (clsSim > bestCls) bestCls = clsSim;
        if (ctrSim > bestCenter) bestCenter = ctrSim;
        if (gridSim > bestSpatial) bestSpatial = gridSim;
      }
    }

    // Virtual lighting/tilt bank only boosts when real center/spatial foreground
    // already clears the floor, preventing synthetic variants from matching
    // unrelated objects.
    if (augmentedBank.isNotEmpty) {
      final augCls = maxSimilarityForEmbedding(live.window, augmentedBank);
      final normAugCls = live.normalizedWindow != null
          ? maxSimilarityForEmbedding(live.normalizedWindow!, augmentedBank)
          : 0.0;
      final effectiveAugCls =
          math.max(augCls, normAugCls * _normalizedPassFactor) *
          _augmentedBankFactor;

      if (windowBank.isEmpty) {
        bestScore = math.max(bestScore, effectiveAugCls);
        bestCls = math.max(bestCls, effectiveAugCls);
      } else if ((!hasCenterBank || bestCenter >= minCenterFloor) &&
          (!hasSpatialBank ||
              bestSpatial >= minSpatialFloor * _augmentedSpatialFloorFactor)) {
        final augBlended = hasSpatialBank
            ? (_windowWeight * effectiveAugCls +
                  _centerWeight * bestCenter +
                  _spatialWeight * bestSpatial)
            : (hasCenterBank
                  ? (_windowOnlyWeight * effectiveAugCls +
                        _centerOnlyWeight * bestCenter)
                  : effectiveAugCls);
        if (augBlended > bestScore) {
          bestScore = augBlended;
          bestCls = math.max(bestCls, effectiveAugCls);
        }
      }
    }

    return RecognitionMatchResult(
      score: bestScore.clamp(0.0, 1.0),
      windowSimilarity: bestCls.clamp(0.0, 1.0),
      centerSimilarity: bestCenter.clamp(0.0, 1.0),
      spatialSimilarity: bestSpatial.clamp(0.0, 1.0),
    );
  }

  Future<MultiCropEmbeddings> _runTensorMultiToken(Float32List input) async {
    final session = _session;
    if (session == null) {
      throw StateError('ObjectEmbeddingService is not initialized.');
    }

    final inputTensor = await OrtValue.fromList(input, [
      1,
      3,
      inputSize,
      inputSize,
    ]);

    Map<String, OrtValue> outputs;
    try {
      outputs = await session.run({_inputName: inputTensor});
    } finally {
      await inputTensor.dispose();
    }

    try {
      final hiddenTensor = outputs[outputName];
      if (hiddenTensor == null) {
        throw StateError('Model output "$outputName" not found.');
      }
      final flat = await hiddenTensor.asFlattenedList();
      return _parseDinov2Tokens(flat);
    } finally {
      for (final tensor in outputs.values) {
        await tensor.dispose();
      }
    }
  }

  MultiCropEmbeddings _parseDinov2Tokens(List<dynamic> flatValues) {
    const patchCount = patchGridSide * patchGridSide; // 256
    const minTokens = 1 + patchCount; // 257 (CLS + 256 patches)
    final tokenCount = flatValues.length ~/ embeddingSize;

    // Also support legacy/custom 1D 384-dim output if ever injected.
    if (flatValues.length == embeddingSize) {
      final vec = _l2NormalizeSlice(flatValues, 0, embeddingSize);
      return MultiCropEmbeddings(window: vec, center: vec);
    }
    if (tokenCount < minTokens || flatValues.length % embeddingSize != 0) {
      throw StateError(
        'Expected at least $minTokens x $embeddingSize tokens, '
        'got ${flatValues.length} floats.',
      );
    }

    // Token 0 is CLS; spatial patches are always the final 256 tokens
    // (handles both plain DINOv2 [257] and DINOv2-with-registers [261]).
    final cls = _l2NormalizeSlice(flatValues, 0, embeddingSize);
    final patchStartToken = tokenCount - patchCount;

    // 1. Center foreground vector: average of inner 8x8 patches (rows/cols 4..11).
    final centerAccum = List<double>.filled(embeddingSize, 0.0);
    for (var r = 4; r < 12; r++) {
      for (var c = 4; c < 12; c++) {
        final tokenOffset =
            (patchStartToken + r * patchGridSide + c) * embeddingSize;
        for (var k = 0; k < embeddingSize; k++) {
          centerAccum[k] += (flatValues[tokenOffset + k] as num).toDouble();
        }
      }
    }
    final center = _l2NormalizeDoubles(centerAccum);

    // 2. 3x3 spatial layout grid over center 12x12 patches (rows/cols 2..13,
    // 4x4 patches averaged per cell).
    final spatialGrid = <double>[];
    for (var gr = 0; gr < spatialGridSide; gr++) {
      for (var gc = 0; gc < spatialGridSide; gc++) {
        final cellAccum = List<double>.filled(embeddingSize, 0.0);
        final r0 = 2 + gr * 4;
        final c0 = 2 + gc * 4;
        for (var r = r0; r < r0 + 4; r++) {
          for (var c = c0; c < c0 + 4; c++) {
            final tokenOffset =
                (patchStartToken + r * patchGridSide + c) * embeddingSize;
            for (var k = 0; k < embeddingSize; k++) {
              cellAccum[k] += (flatValues[tokenOffset + k] as num).toDouble();
            }
          }
        }
        spatialGrid.addAll(_l2NormalizeDoubles(cellAccum));
      }
    }

    return MultiCropEmbeddings(
      window: cls,
      center: center,
      spatialGrid: spatialGrid,
    );
  }

  /// Serializes inference calls so the ONNX session is never hit
  /// concurrently.
  Future<T> _enqueue<T>(Future<T> Function() task) {
    final run = _queue.then((_) => task());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  List<double> _l2NormalizeSlice(List<dynamic> values, int start, int length) {
    var sumSquares = 0.0;
    for (var i = 0; i < length; i++) {
      final v = (values[start + i] as num).toDouble();
      sumSquares += v * v;
    }
    final norm = math.sqrt(sumSquares);
    if (norm == 0) return List<double>.filled(length, 0.0);
    return [
      for (var i = 0; i < length; i++)
        (values[start + i] as num).toDouble() / norm,
    ];
  }

  List<double> _l2NormalizeDoubles(List<double> values) {
    var sumSquares = 0.0;
    for (final v in values) {
      sumSquares += v * v;
    }
    final norm = math.sqrt(sumSquares);
    if (norm == 0) return List<double>.filled(values.length, 0.0);
    return [for (final v in values) v / norm];
  }

  /// Cosine similarity in [-1, 1]. Both vectors must have length
  /// [embeddingSize].
  static double cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != embeddingSize || b.length != embeddingSize) {
      throw ArgumentError(
        'Embeddings must have length $embeddingSize '
        '(got ${a.length} and ${b.length}).',
      );
    }

    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < embeddingSize; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }

    final denominator = math.sqrt(normA) * math.sqrt(normB);
    if (denominator == 0) return 0;
    return dot / denominator;
  }

  Future<void> dispose() async {
    await _session?.close();
    _session = null;
  }
}
