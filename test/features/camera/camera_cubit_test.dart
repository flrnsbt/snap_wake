import 'dart:typed_data';

import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/bloc/camera_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeCameraService extends CameraService {
  bool initializeShouldFail = false;
  bool captureShouldFail = false;
  int captureCalls = 0;
  bool disposed = false;

  @override
  Future<void> initialize() async {
    if (initializeShouldFail) throw StateError('no camera');
  }

  @override
  Future<Uint8List> capturePhoto() async {
    captureCalls++;
    if (captureShouldFail) throw StateError('capture failed');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class FakeClassifier extends ImageClassifierService {
  bool initializeShouldFail = false;
  bool classifyShouldFail = false;
  List<ClassificationResult> results = const [];
  Uint8List? lastInput;
  bool disposed = false;

  @override
  Future<void> initialize() async {
    if (initializeShouldFail) throw StateError('model missing');
  }

  @override
  Future<List<ClassificationResult>> classify(
    Uint8List imageBytes, {
    int topK = 5,
  }) async {
    lastInput = imageBytes;
    if (classifyShouldFail) throw StateError('inference failed');
    return results.take(topK).toList();
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  late FakeCameraService cameraService;
  late FakeClassifier classifier;
  late CameraCubit bloc;

  CameraCubit buildBloc() {
    cameraService = FakeCameraService();
    classifier = FakeClassifier();
    return bloc = CameraCubit(service: cameraService, imageClassifier: classifier);
  }

  tearDown(() async {
    await bloc.close();
  });

  test('emits ready after camera and classifier initialize', () async {
    buildBloc();

    bloc.add(const CameraStarted());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraReady,
    );

    expect(state, isA<CameraReady>());
    expect((state as CameraReady).isClassifying, isFalse);
  });

  test('emits failure when the camera cannot initialize', () async {
    buildBloc();
    cameraService.initializeShouldFail = true;

    bloc.add(const CameraStarted());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraFailure,
    );

    expect(state, isA<CameraFailure>());
  });

  test('still becomes ready when the classifier fails to load', () async {
    buildBloc();
    classifier.initializeShouldFail = true;

    bloc.add(const CameraStarted());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraReady,
    );

    expect(state, isA<CameraReady>());
  });

  test('capture stores the photo and its predictions', () async {
    buildBloc();
    classifier.results = const [
      ClassificationResult(index: 0, label: 'mug', confidence: 0.9),
      ClassificationResult(index: 1, label: 'cup', confidence: 0.1),
    ];

    bloc.add(const CameraStarted());
    await bloc.stream.firstWhere((s) => s is CameraReady);

    bloc.add(const CameraCaptureRequested());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraReady && s.predictions.isNotEmpty,
    ) as CameraReady;

    expect(cameraService.captureCalls, 1);
    expect(state.lastCapture, isNotNull);
    expect(state.predictions, hasLength(2));
    expect(state.isClassifying, isFalse);
    expect(classifier.lastInput, state.lastCapture);
  });

  test('capture failure keeps the camera usable', () async {
    buildBloc();

    bloc.add(const CameraStarted());
    await bloc.stream.firstWhere((s) => s is CameraReady);

    cameraService.captureShouldFail = true;
    bloc.add(const CameraCaptureRequested());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraReady && s.error == 'capture_failed',
    ) as CameraReady;

    expect(state.isClassifying, isFalse);
    expect(state.lastCapture, isNull);
  });

  test('classification failure keeps the captured photo', () async {
    buildBloc();

    bloc.add(const CameraStarted());
    await bloc.stream.firstWhere((s) => s is CameraReady);

    classifier.classifyShouldFail = true;
    bloc.add(const CameraCaptureRequested());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraReady && s.error == 'classification_failed',
    ) as CameraReady;

    expect(state.isClassifying, isFalse);
    expect(state.lastCapture, isNotNull);
    expect(state.predictions, isEmpty);
  });

  test('clearing a capture resets photo and predictions', () async {
    buildBloc();
    classifier.results = const [
      ClassificationResult(index: 0, label: 'mug', confidence: 0.9),
    ];

    bloc.add(const CameraStarted());
    await bloc.stream.firstWhere((s) => s is CameraReady);

    bloc.add(const CameraCaptureRequested());
    await bloc.stream.firstWhere(
      (s) => s is CameraReady && s.predictions.isNotEmpty,
    );

    bloc.add(const CameraCaptureCleared());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraReady && s.lastCapture == null,
    ) as CameraReady;

    expect(state.predictions, isEmpty);
  });

  test('closing the bloc disposes both services', () async {
    buildBloc();

    bloc.add(const CameraStarted());
    await bloc.stream.firstWhere((s) => s is CameraReady);
    await bloc.close();

    expect(cameraService.disposed, isTrue);
    expect(classifier.disposed, isTrue);
  });
}
