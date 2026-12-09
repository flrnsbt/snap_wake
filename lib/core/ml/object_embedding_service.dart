import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:camera/camera.dart' show CameraImage;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// Multi-crop embeddings extracted from a single camera frame or photo.
class MultiCropEmbeddings {
  const MultiCropEmbeddings({
    required this.window,
    required this.center,
    this.normalizedWindow,
  });

  /// Embedding of the object scan window (`~0.68` of frame shortest side).
  final List<double> window;

  /// Embedding of the tight inner core (`~0.49` of frame shortest side) to
  /// isolate the object from changing backgrounds.
  final List<double> center;

  /// Optional exposure/white-balance normalized embedding for dim/harsh frames.
  final List<double>? normalizedWindow;
}

/// Detailed match breakdown returned by [ObjectEmbeddingService.scoreMatch].
class RecognitionMatchResult {
  const RecognitionMatchResult({
    required this.score,
    required this.windowSimilarity,
    required this.centerSimilarity,
    required this.topKConsensus,
  });

  final double score;
  final double windowSimilarity;
  final double centerSimilarity;
  final double topKConsensus;
}

/// Extracts 576-dim instance-level embeddings from MobileNetV3-Small via
/// ONNX Runtime for object matching (e.g. alarm scan challenges).
///
/// Unlike [ImageClassifierService] this model has no classification head:
/// it outputs the backbone's pooled feature vector, L2-normalized, so that
/// cosine similarity between embeddings measures visual similarity.
///
/// Input `image_tensor`: [1, 3, 224, 224] RGB float32 in [0, 1]
/// (center-crop, resize, NCHW — see [imageToNchwTensor]).
/// Output `embedding`: [1, 576] float32.
class ObjectEmbeddingService {
  ObjectEmbeddingService({
    OnnxRuntime? onnxRuntime,
    this.modelAsset = defaultModelAsset,
    this.outputName = defaultOutputName,
    this.inputSize = defaultInputSize,
  }) : _ort = onnxRuntime ?? OnnxRuntime();

  static const defaultModelAsset =
      'assets/models/mobilenetv3_small_embedding.onnx';
  static const defaultOutputName = 'embedding';
  static const defaultInputSize = 224;
  static const embeddingSize = 576;

  /// Fraction of the shortest frame side matching the live [ScanOverlayFrame]
  /// object box (`0.66` overlay + tiny margin).
  static const double liveWindowCropFraction = 0.68;

  /// Tight inner core crop inside the scan window to verify the foreground
  /// object itself rather than surrounding background.
  static const double liveCenterCropFraction = 0.49;

  /// Reference photos saved by registration are pre-cropped to `0.72` of the
  /// frame shortest side, so `0.94` maps to `~0.68` and `0.68` maps to `~0.49`.
  static const double referenceSavedCropFraction = 0.72;
  static const double referenceWindowInSavedCrop = 0.94;
  static const double referenceCenterInSavedCrop = 0.68;

  static const _inputName = 'image_tensor';

  final OnnxRuntime _ort;
  final String modelAsset;
  final String outputName;
  final int inputSize;

  OrtSession? _session;
  Future<void> _queue = Future.value();

  bool get isInitialized => _session != null;

  Future<void> initialize() async {
    if (_session != null) return;
    if (kIsWeb) {
      // Flutter Web serves pubspec assets under `assets/<assetKey>`.
      try {
        _session = await _ort.createSession('assets/$modelAsset');
      } catch (_) {
        _session = await _ort.createSession(modelAsset);
      }
      return;
    }
    _session = await _ort.createSessionFromAsset(
      modelAsset,
      options: OrtSessionOptions(intraOpNumThreads: 4),
    );
  }

  /// Embedding for an encoded reference/enrollment photo.
  Future<List<double>> extractEmbedding(
    Uint8List imageBytes, {
    double cropFraction = 1.0,
  }) {
    return _enqueue(() {
      final input = imageToNchwTensor(
        imageBytes,
        size: inputSize,
        cropFraction: cropFraction,
      );
      return _runTensor(input);
    });
  }

  /// Embedding for a pre-built NCHW float32 tensor in `[0, 1]`.
  Future<List<double>> extractTensorEmbedding(Float32List tensor) {
    return _enqueue(() => _runTensor(tensor));
  }

  /// Embedding for a live [CameraImage] frame.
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

  /// Embedding for an owned [CameraFrameSnapshot].
  Future<List<double>> extractSnapshotEmbedding(
    CameraFrameSnapshot snapshot, {
    double cropFraction = 1.0,
  }) {
    return _enqueue(() {
      final input = snapshot.toNchwTensor(
        size: inputSize,
        cropFraction: cropFraction,
      );
      return _runTensor(input);
    });
  }

  /// Extracts window, tight center-core, and optional exposure-normalized
  /// embeddings for an owned [CameraFrameSnapshot].
  Future<MultiCropEmbeddings> extractSnapshotMultiCropEmbeddings(
    CameraFrameSnapshot snapshot, {
    double windowCropFraction = liveWindowCropFraction,
    double centerCropFraction = liveCenterCropFraction,
    bool includeNormalized = false,
  }) {
    return _enqueue(() async {
      final windowTensor = snapshot.toNchwTensor(
        size: inputSize,
        cropFraction: windowCropFraction,
      );
      final centerTensor = snapshot.toNchwTensor(
        size: inputSize,
        cropFraction: centerCropFraction,
      );
      final windowEmb = await _runTensor(windowTensor);
      final centerEmb = await _runTensor(centerTensor);
      List<double>? normEmb;
      if (includeNormalized) {
        final normTensor = autoNormalizeNchwTensor(
          windowTensor,
          size: inputSize,
        );
        normEmb = await _runTensor(normTensor);
      }
      return MultiCropEmbeddings(
        window: windowEmb,
        center: centerEmb,
        normalizedWindow: normEmb,
      );
    });
  }

  /// Extracts window, tight center-core, and optional exposure-normalized
  /// embeddings for encoded image bytes.
  Future<MultiCropEmbeddings> extractImageMultiCropEmbeddings(
    Uint8List imageBytes, {
    double windowCropFraction = liveWindowCropFraction,
    double centerCropFraction = liveCenterCropFraction,
    bool includeNormalized = false,
  }) {
    return _enqueue(() async {
      final windowTensor = imageToNchwTensor(
        imageBytes,
        size: inputSize,
        cropFraction: windowCropFraction,
      );
      final centerTensor = imageToNchwTensor(
        imageBytes,
        size: inputSize,
        cropFraction: centerCropFraction,
      );
      final windowEmb = await _runTensor(windowTensor);
      final centerEmb = await _runTensor(centerTensor);
      List<double>? normEmb;
      if (includeNormalized) {
        final normTensor = autoNormalizeNchwTensor(
          windowTensor,
          size: inputSize,
        );
        normEmb = await _runTensor(normTensor);
      }
      return MultiCropEmbeddings(
        window: windowEmb,
        center: centerEmb,
        normalizedWindow: normEmb,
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
      );
      final live = await _runTensor(input);
      return maxSimilarityForEmbedding(live, referenceEmbeddings);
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
      );
      final live = await _runTensor(input);
      return maxSimilarityForEmbedding(live, referenceEmbeddings);
    });
  }

  /// Highest cosine similarity between [embedding] and [referenceEmbeddings].
  static double maxSimilarityForEmbedding(
    List<double> embedding,
    List<List<double>> referenceEmbeddings,
  ) {
    var best = 0.0;
    for (final reference in referenceEmbeddings) {
      final similarity = cosineSimilarity(embedding, reference);
      if (similarity > best) best = similarity;
    }
    return best;
  }

  /// Computes a label-free multi-crop + virtual-bank recognition score.
  ///
  /// When [centerBank] is empty (legacy challenges without center embeddings),
  /// falls back cleanly to max window similarity. When [centerBank] is present,
  /// requires foreground center-core agreement so a different object in front
  /// of the same background cannot trigger a false match, while a moved/re-lit
  /// original object passes reliably.
  static RecognitionMatchResult scoreMatch({
    required MultiCropEmbeddings live,
    required List<List<double>> windowBank,
    List<List<double>> centerBank = const [],
    List<List<double>> augmentedBank = const [],
    double minCenterFloor = 0.50,
  }) {
    final fullWindowBank = <List<double>>[...windowBank, ...augmentedBank];
    if (fullWindowBank.isEmpty) {
      return const RecognitionMatchResult(
        score: 0.0,
        windowSimilarity: 0.0,
        centerSimilarity: 0.0,
        topKConsensus: 0.0,
      );
    }

    final windowSims = <double>[
      for (final ref in fullWindowBank) cosineSimilarity(live.window, ref),
    ];

    var rawWindowMax = 0.0;
    for (final s in windowSims) {
      if (s > rawWindowMax) rawWindowMax = s;
    }

    var normWindowMax = 0.0;
    if (live.normalizedWindow != null) {
      normWindowMax = maxSimilarityForEmbedding(
        live.normalizedWindow!,
        fullWindowBank,
      );
    }

    // Lighting-normalized view uses a slight 0.97 calibration factor so well-lit
    // exact views still dominate while dim/tinted frames get a strong recovery.
    final windowSim = math.max(rawWindowMax, normWindowMax * 0.97);

    final sortedSims = [...windowSims]..sort((a, b) => b.compareTo(a));
    final k = math.min(3, sortedSims.length);
    var topSum = 0.0;
    for (var i = 0; i < k; i++) {
      topSum += sortedSims[i];
    }
    final topK = k == 0 ? 0.0 : topSum / k;

    if (centerBank.isEmpty) {
      return RecognitionMatchResult(
        score: windowSim,
        windowSimilarity: windowSim,
        centerSimilarity: windowSim,
        topKConsensus: topK,
      );
    }

    final centerSim = maxSimilarityForEmbedding(live.center, centerBank);

    // Reject if the foreground core disagrees strongly even if outer room
    // background matches.
    if (centerSim < minCenterFloor) {
      return RecognitionMatchResult(
        score: math.min(windowSim, centerSim * 1.1),
        windowSimilarity: windowSim,
        centerSimilarity: centerSim,
        topKConsensus: topK,
      );
    }

    final blended = 0.50 * windowSim + 0.35 * centerSim + 0.15 * topK;
    // When the center foreground matches strongly (e.g. item moved to a new
    // table/room), boost center weighting so changed surroundings don't hurt.
    final envInvariantScore = centerSim >= 0.74 && windowSim >= 0.58
        ? math.max(blended, 0.40 * windowSim + 0.60 * centerSim)
        : blended;

    return RecognitionMatchResult(
      score: envInvariantScore.clamp(0.0, 1.0),
      windowSimilarity: windowSim,
      centerSimilarity: centerSim,
      topKConsensus: topK,
    );
  }

  Future<List<double>> _runTensor(Float32List input) async {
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
      final embeddingTensor = outputs[outputName];
      if (embeddingTensor == null) {
        throw StateError('Model output "$outputName" not found.');
      }
      final values = await embeddingTensor.asFlattenedList();
      return _l2Normalize(values);
    } finally {
      for (final tensor in outputs.values) {
        await tensor.dispose();
      }
    }
  }

  /// Serializes inference calls so the ONNX session is never hit
  /// concurrently.
  Future<T> _enqueue<T>(Future<T> Function() task) {
    final run = _queue.then((_) => task());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  List<double> _l2Normalize(List<dynamic> values) {
    if (values.length != embeddingSize) {
      throw StateError(
        'Expected $embeddingSize-dim embedding, got ${values.length}.',
      );
    }

    var sumSquares = 0.0;
    for (final value in values) {
      final v = (value as num).toDouble();
      sumSquares += v * v;
    }

    final norm = math.sqrt(sumSquares);
    if (norm == 0) return List<double>.filled(embeddingSize, 0);

    return [for (final value in values) (value as num).toDouble() / norm];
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
