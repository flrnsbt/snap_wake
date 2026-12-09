import 'dart:typed_data';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/bloc/camera_cubit.dart';
import 'package:ai_alarm/features/camera/presentation/pages/camera_screen.dart';
import 'package:camera/camera.dart'
    show CameraImage, ImageFormat, ImageFormatGroup, Plane;
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;

class _FakeCameraService extends CameraService {
  bool shouldFailInit = false;
  bool streamingSupported = true;
  bool hasMultiple = true;
  void Function(CameraImage image)? onFrame;

  @override
  bool get isInitialized => !shouldFailInit;

  @override
  bool get supportsImageStreaming => streamingSupported;

  @override
  bool get hasMultipleCameras => hasMultiple;

  @override
  Future<void> initialize() async {
    if (shouldFailInit) throw StateError('no camera');
  }

  @override
  Future<void> startImageStream(
    void Function(CameraImage image) onAvailable,
  ) async {
    onFrame = onAvailable;
  }

  @override
  Future<void> stopImageStream() async {
    onFrame = null;
  }

  @override
  Future<Uint8List> capturePhoto() async => Uint8List.fromList([1, 2, 3]);
}

class _FakeClassifier extends ImageClassifierService {
  List<ClassificationResult> results = const [];

  @override
  Future<void> initialize() async {}

  @override
  Future<List<ClassificationResult>> classifyCameraImage(
    CameraImage image, {
    int topK = 5,
    int rotationDegrees = 0,
  }) async {
    return results.take(topK).toList();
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

void main() {
  testWidgets(
    'CameraScreen shows live status, updates predictions automatically, and pauses/resumes',
    (tester) async {
      final cameraService = _FakeCameraService();
      final classifier = _FakeClassifier()
        ..results = const [
          ClassificationResult(index: 0, label: 'espresso', confidence: 0.88),
          ClassificationResult(index: 1, label: 'coffee mug', confidence: 0.09),
        ];

      final cubit = CameraCubit(
        service: cameraService,
        imageClassifier: classifier,
        liveInterval: Duration.zero,
      )..add(const CameraStarted());
      addTearDown(cubit.close);

      await tester.pumpWidget(
        ShadApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: CameraScreen(cubit: cubit),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Live pill & scanning hint appear automatically with no shutter button.
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Point the camera at an object'), findsOneWidget);
      expect(find.byTooltip('Switch camera'), findsOneWidget);

      // Push a frame into the stream -> predictions update automatically.
      cameraService.onFrame!(_FakeCameraImage());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('TOP MATCH'), findsOneWidget);
      expect(find.text('espresso'), findsOneWidget);
      expect(find.text('88.0%'), findsOneWidget);
      expect(find.text('coffee mug'), findsOneWidget);
      expect(find.text('9.0%'), findsOneWidget);

      // Pause detection via header control.
      await tester.tap(find.byTooltip('Pause detection'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Paused'), findsOneWidget);
      expect(cameraService.onFrame, isNull);

      // Resume detection.
      await tester.tap(find.byTooltip('Resume detection'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Live'), findsOneWidget);
      expect(cameraService.onFrame, isNotNull);
    },
  );

  testWidgets('CameraScreen renders retry state when camera initialization fails', (
    tester,
  ) async {
    final cameraService = _FakeCameraService()..shouldFailInit = true;
    final cubit = CameraCubit(
      service: cameraService,
      imageClassifier: _FakeClassifier(),
    )..add(const CameraStarted());
    addTearDown(cubit.close);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: CameraScreen(cubit: cubit),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Camera is not available.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
