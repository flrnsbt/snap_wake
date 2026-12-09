import 'dart:typed_data';

import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/bloc/camera_cubit.dart';
import 'package:camera/camera.dart'
    show CameraImage, CameraLensDirection, ImageFormat, ImageFormatGroup, Plane;
import 'package:flutter_test/flutter_test.dart';

class FakeCameraService extends CameraService {
  bool initializeShouldFail = false;
  bool captureShouldFail = false;
  bool fakeIsInitialized = false;
  bool fakeSupportsStreaming = false;
  bool fakeHasMultipleCameras = false;
  int captureCalls = 0;
  int switchCalls = 0;
  bool disposed = false;
  void Function(CameraImage image)? streamListener;

  @override
  bool get isInitialized => fakeIsInitialized;

  @override
  bool get supportsImageStreaming => fakeSupportsStreaming;

  @override
  bool get hasMultipleCameras => fakeHasMultipleCameras;

  @override
  Future<void> initialize({CameraLensDirection? preferredLens}) async {
    if (initializeShouldFail) throw StateError('no camera');
  }

  @override
  Future<void> startImageStream(
    void Function(CameraImage image) onAvailable,
  ) async {
    streamListener = onAvailable;
  }

  @override
  Future<void> stopImageStream() async {
    streamListener = null;
  }

  @override
  Future<void> switchCamera() async {
    switchCalls++;
  }

  @override
  Future<Uint8List> capturePhoto() async {
    captureCalls++;
    if (captureShouldFail) throw StateError('capture failed');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> dispose() async {
    streamListener = null;
    disposed = true;
  }
}

class FakeClassifier extends ImageClassifierService {
  bool initializeShouldFail = false;
  bool classifyShouldFail = false;
  List<ClassificationResult> results = const [];
  Uint8List? lastInput;
  int streamClassifyCalls = 0;
  bool disposed = false;

  @override
  Future<void> initialize({CameraLensDirection? preferredLens}) async {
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
  Future<List<ClassificationResult>> classifyCameraImage(
    CameraImage image, {
    int topK = 5,
    int rotationDegrees = 0,
  }) async {
    streamClassifyCalls++;
    if (classifyShouldFail) throw StateError('inference failed');
    return results.take(topK).toList();
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _FakePlane implements Plane {
  @override
  Uint8List get bytes => Uint8List(16);

  @override
  int? get bytesPerPixel => 4;

  @override
  int get bytesPerRow => 8;

  @override
  int? get height => 2;

  @override
  int? get width => 2;
}

class _FakeImageFormat implements ImageFormat {
  @override
  ImageFormatGroup get group => ImageFormatGroup.bgra8888;

  @override
  dynamic get raw => 0;
}

class _FakeCameraImage implements CameraImage {
  @override
  ImageFormat get format => _FakeImageFormat();

  @override
  int get height => 2;

  @override
  int get width => 2;

  @override
  List<Plane> get planes => [_FakePlane()];

  @override
  double? get lensAperture => null;

  @override
  int? get sensorExposureTime => null;

  @override
  double? get sensorSensitivity => null;
}

CameraImage _fakeBgraCameraImage() => _FakeCameraImage();

void main() {
  late FakeCameraService cameraService;
  late FakeClassifier classifier;
  late CameraCubit bloc;

  CameraCubit buildBloc({
    Duration liveInterval = Duration.zero,
    Duration pollInterval = const Duration(milliseconds: 20),
  }) {
    cameraService = FakeCameraService();
    classifier = FakeClassifier();
    return bloc = CameraCubit(
      service: cameraService,
      imageClassifier: classifier,
      liveInterval: liveInterval,
      pollInterval: pollInterval,
    );
  }

  tearDown(() async {
    await bloc.close();
  });

  test('emits ready after camera and classifier initialize', () async {
    buildBloc();

    bloc.add(const CameraStarted());
    final state = await bloc.stream.firstWhere((s) => s is CameraReady);

    expect(state, isA<CameraReady>());
    expect((state as CameraReady).isClassifying, isFalse);
    expect(state.isLive, isTrue);
    expect(state.classifierAvailable, isTrue);
  });

  test('emits failure when the camera cannot initialize', () async {
    buildBloc();
    cameraService.initializeShouldFail = true;

    bloc.add(const CameraStarted());
    final state = await bloc.stream.firstWhere((s) => s is CameraFailure);

    expect(state, isA<CameraFailure>());
  });

  test('still becomes ready when the classifier fails to load', () async {
    buildBloc();
    classifier.initializeShouldFail = true;

    bloc.add(const CameraStarted());
    final state =
        await bloc.stream.firstWhere((s) => s is CameraReady) as CameraReady;

    expect(state.classifierAvailable, isFalse);
    expect(state.isLive, isFalse);
  });

  test('live stream automatically classifies incoming camera frames', () async {
    buildBloc();
    cameraService.fakeIsInitialized = true;
    cameraService.fakeSupportsStreaming = true;
    classifier.results = const [
      ClassificationResult(index: 0, label: 'coffee mug', confidence: 0.92),
      ClassificationResult(index: 1, label: 'cup', confidence: 0.05),
    ];

    bloc.add(const CameraStarted());
    await bloc.stream.firstWhere((s) => s is CameraReady);
    expect(cameraService.streamListener, isNotNull);

    cameraService.streamListener!(_fakeBgraCameraImage());
    final state = await bloc.stream.firstWhere(
      (s) => s is CameraReady && s.predictions.isNotEmpty,
    ) as CameraReady;

    expect(classifier.streamClassifyCalls, 1);
    expect(state.predictions.first.label, 'coffee mug');
    expect(state.lastCapture, isNull);
    expect(state.isLive, isTrue);
  });

  test('CameraLiveToggled pauses and resumes live detection', () async {
    buildBloc();
    cameraService.fakeIsInitialized = true;
    cameraService.fakeSupportsStreaming = true;

    bloc.add(const CameraStarted());
    await bloc.stream.firstWhere((s) => s is CameraReady);
    expect(cameraService.streamListener, isNotNull);

    bloc.add(const CameraLiveToggled());
    final paused = await bloc.stream.firstWhere(
      (s) => s is CameraReady && !s.isLive,
    ) as CameraReady;
    expect(paused.isLive, isFalse);
    expect(cameraService.streamListener, isNull);

    bloc.add(const CameraLiveToggled());
    final resumed = await bloc.stream.firstWhere(
      (s) => s is CameraReady && s.isLive,
    ) as CameraReady;
    expect(resumed.isLive, isTrue);
    expect(cameraService.streamListener, isNotNull);
  });

  test(
    'CameraSwitchRequested switches camera and restarts live stream',
    () async {
      buildBloc();
      cameraService.fakeIsInitialized = true;
      cameraService.fakeSupportsStreaming = true;
      cameraService.fakeHasMultipleCameras = true;

      bloc.add(const CameraStarted());
      await bloc.stream.firstWhere((s) => s is CameraReady);

      bloc.add(const CameraSwitchRequested());
      final switched = await bloc.stream.firstWhere(
        (s) =>
            s is CameraReady &&
            !s.isSwitching &&
            cameraService.switchCalls == 1,
      ) as CameraReady;

      expect(switched.isLive, isTrue);
      expect(cameraService.streamListener, isNotNull);
    },
  );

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
