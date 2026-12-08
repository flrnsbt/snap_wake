import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// Runs MobileNetV3-Small (ImageNet-1k, 224x224) on-device via ONNX Runtime.
///
/// Works on Android, iOS and web (onnxruntime-web). The model expects an
/// `image_tensor` input of shape [1, 3, 224, 224] with RGB pixels scaled to
/// [0, 1] (normalization is baked into the graph) and returns `class_logits`
/// of shape [1, 1000].
class ImageClassifierService {
  ImageClassifierService({
    OnnxRuntime? onnxRuntime,
    this._modelAsset = defaultModelAsset,
    this._labelsAsset = defaultLabelsAsset,
    this._inputSize = defaultInputSize,
  }) : _ort = onnxRuntime ?? OnnxRuntime();

  static const defaultModelAsset = 'assets/models/mobilenetv3_small.onnx';
  static const defaultLabelsAsset = 'assets/models/imagenet_labels.txt';
  static const defaultInputSize = 224;

  static const _inputName = 'image_tensor';
  static const _outputName = 'class_logits';

  final OnnxRuntime _ort;
  final String _modelAsset;
  final String _labelsAsset;
  final int _inputSize;

  OrtSession? _session;
  List<String> _labels = const [];
  Future<void> _queue = Future.value();

  bool get isInitialized => _session != null;

  List<String> get labels => List.unmodifiable(_labels);

  Future<void> initialize() async {
    final session = _session;
    if (session != null) return;

    final labelsText = await rootBundle.loadString(_labelsAsset);
    _labels = labelsText
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    _session = await _ort.createSessionFromAsset(
      _modelAsset,
      options: OrtSessionOptions(intraOpNumThreads: 4),
    );
  }

  /// Classifies an encoded image (PNG/JPEG/etc.) and returns the top [topK]
  /// predictions sorted by descending confidence.
  Future<List<ClassificationResult>> classify(
    Uint8List imageBytes, {
    int topK = 5,
  }) {
    final run = _queue.then((_) => _classify(imageBytes, topK: topK));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<List<ClassificationResult>> _classify(
    Uint8List imageBytes, {
    required int topK,
  }) async {
    final session = _session;
    if (session == null) {
      throw StateError('ImageClassifierService is not initialized.');
    }

    final input = _preprocess(imageBytes);
    final inputTensor = await OrtValue.fromList(
      input,
      [1, 3, _inputSize, _inputSize],
    );

    final outputs = await session.run({_inputName: inputTensor});
    await inputTensor.dispose();

    try {
      final logitsTensor = outputs[_outputName];
      if (logitsTensor == null) {
        throw StateError('Model output "$_outputName" not found.');
      }
      final logits = await logitsTensor.asFlattenedList();
      return _topK(_softmax(logits), topK);
    } finally {
      for (final tensor in outputs.values) {
        await tensor.dispose();
      }
    }
  }

  Float32List _preprocess(Uint8List imageBytes) {
    return imageToNchwTensor(imageBytes, size: _inputSize);
  }

  List<double> _softmax(List<dynamic> logits) {
    var max = double.negativeInfinity;
    for (final value in logits) {
      final v = (value as num).toDouble();
      if (v > max) max = v;
    }

    final exp = List<double>.filled(logits.length, 0);
    var sum = 0.0;
    for (var i = 0; i < logits.length; i++) {
      final v = math.exp((logits[i] as num).toDouble() - max);
      exp[i] = v;
      sum += v;
    }
    return exp.map((v) => v / sum).toList();
  }

  List<ClassificationResult> _topK(List<double> probabilities, int topK) {
    final indices = List<int>.generate(probabilities.length, (i) => i)
      ..sort((a, b) => probabilities[b].compareTo(probabilities[a]));

    return [
      for (final index in indices.take(topK))
        ClassificationResult(
          index: index,
          label: index < _labels.length ? _labels[index] : 'class_$index',
          confidence: probabilities[index],
        ),
    ];
  }

  Future<void> dispose() async {
    await _session?.close();
    _session = null;
  }
}
