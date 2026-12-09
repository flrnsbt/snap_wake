import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:camera/camera.dart' show CameraImage;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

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
  Future<List<double>> extractEmbedding(Uint8List imageBytes) {
    return _enqueue(() {
      final input = imageToNchwTensor(imageBytes, size: inputSize);
      return _runTensor(input);
    });
  }

  /// Embedding for a live [CameraImage] frame.
  Future<List<double>> extractCameraImageEmbedding(
    CameraImage image, {
    int rotationDegrees = 0,
  }) {
    final snapshot = CameraFrameSnapshot.fromCameraImage(
      image,
      rotationDegrees: rotationDegrees,
    );
    return extractSnapshotEmbedding(snapshot);
  }

  /// Embedding for an owned [CameraFrameSnapshot].
  Future<List<double>> extractSnapshotEmbedding(CameraFrameSnapshot snapshot) {
    return _enqueue(() {
      final input = snapshot.toNchwTensor(size: inputSize);
      return _runTensor(input);
    });
  }

  /// Highest cosine similarity between [liveImageBytes] and any of the
  /// stored [referenceEmbeddings]. Returns 0.0 for an empty reference list.
  Future<double> maxSimilarity(
    Uint8List liveImageBytes,
    List<List<double>> referenceEmbeddings,
  ) {
    if (referenceEmbeddings.isEmpty) return Future.value(0.0);
    return _enqueue(() async {
      final input = imageToNchwTensor(liveImageBytes, size: inputSize);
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
  }) {
    if (referenceEmbeddings.isEmpty) return Future.value(0.0);
    final snapshot = CameraFrameSnapshot.fromCameraImage(
      image,
      rotationDegrees: rotationDegrees,
    );
    return _enqueue(() async {
      final input = snapshot.toNchwTensor(size: inputSize);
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
