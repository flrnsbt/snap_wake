import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/scan_reference_capture_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/scan_verification_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/widgets/scan_overlay_frame.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:camera/camera.dart'
    show CameraImage, CameraLensDirection, ImageFormat, ImageFormatGroup, Plane;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;

class _FakeCameraService extends CameraService {
  void Function(CameraImage image)? onFrame;

  @override
  bool get isInitialized => true;

  @override
  bool get supportsImageStreaming => true;

  @override
  bool get hasMultipleCameras => false;

  @override
  Future<void> initialize({CameraLensDirection? preferredLens}) async {}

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
  Future<Uint8List> capturePhoto() async {
    final image = img.Image(width: 8, height: 8);
    return Uint8List.fromList(img.encodeJpg(image));
  }

  @override
  Future<void> dispose() async {
    onFrame = null;
  }
}

class _FakeEmbeddingService extends ObjectEmbeddingService {
  bool initialized = false;
  final List<List<double>> nextEmbeddings = [];
  double nextSimilarity = 0.2;

  @override
  bool get isInitialized => initialized;

  @override
  Future<void> initialize({CameraLensDirection? preferredLens}) async {
    initialized = true;
  }

  @override
  Future<List<double>> extractSnapshotEmbedding(
    CameraFrameSnapshot snapshot,
  ) async {
    if (nextEmbeddings.isNotEmpty) {
      return nextEmbeddings.removeAt(0);
    }
    return List<double>.filled(ObjectEmbeddingService.embeddingSize, 0.01);
  }

  @override
  Future<List<double>> extractCameraImageEmbedding(
    CameraImage image, {
    int rotationDegrees = 0,
  }) async {
    if (nextEmbeddings.isNotEmpty) {
      return nextEmbeddings.removeAt(0);
    }
    return List<double>.filled(ObjectEmbeddingService.embeddingSize, 0.01);
  }

  @override
  Future<double> maxSimilarityForCameraImage(
    CameraImage image,
    List<List<double>> referenceEmbeddings, {
    int rotationDegrees = 0,
  }) async {
    return nextSimilarity;
  }

  @override
  Future<void> dispose() async {}
}

class _FakeClassifierService extends ImageClassifierService {
  @override
  List<String> labels = const ['coffee mug'];

  @override
  Future<void> initialize({CameraLensDirection? preferredLens}) async {}

  List<ClassificationResult> _results() => [
    for (var i = 0; i < labels.length; i++)
      ClassificationResult(
        index: i,
        label: labels[i],
        confidence: (0.95 - i * 0.1).clamp(0.0, 1.0),
      ),
  ];

  @override
  Future<List<ClassificationResult>> classify(
    Uint8List imageBytes, {
    int topK = 5,
  }) async {
    return _results();
  }

  @override
  Future<List<ClassificationResult>> classifyCameraImage(
    CameraImage image, {
    int topK = 5,
    int rotationDegrees = 0,
  }) async {
    return _results();
  }

  @override
  Future<void> dispose() async {}
}

class _FakePlane implements Plane {
  _FakePlane(this.bytes, this.bytesPerRow);

  @override
  final Uint8List bytes;

  @override
  int? get bytesPerPixel => 4;

  @override
  final int bytesPerRow;

  @override
  int? get height => 24;

  @override
  int? get width => 24;
}

class _FakeImageFormat implements ImageFormat {
  @override
  ImageFormatGroup get group => ImageFormatGroup.bgra8888;

  @override
  dynamic get raw => 0;
}

class _FakeCameraImage implements CameraImage {
  _FakeCameraImage({int boxCx = 12, int boxCy = 12})
    : _planes = [_FakePlane(_buildBgra(boxCx, boxCy), 24 * 4)];

  static Uint8List _buildBgra(int boxCx, int boxCy) {
    final bytes = Uint8List(24 * 24 * 4);
    for (var y = 0; y < 24; y++) {
      for (var x = 0; x < 24; x++) {
        final idx = (y * 24 + x) * 4;
        final inBox = (x - boxCx).abs() <= 3 && (y - boxCy).abs() <= 3;
        bytes[idx] = inBox ? 50 : 25;
        bytes[idx + 1] = inBox ? 160 : 25;
        bytes[idx + 2] = inBox ? 240 : 25;
        bytes[idx + 3] = 255;
      }
    }
    return bytes;
  }

  final List<Plane> _planes;

  @override
  ImageFormat get format => _FakeImageFormat();

  @override
  int get height => 24;

  @override
  int get width => 24;

  @override
  List<Plane> get planes => _planes;

  @override
  double? get lensAperture => null;

  @override
  int? get sensorExposureTime => null;

  @override
  double? get sensorSensitivity => null;
}

List<double> _unitBasis(int idxA, int idxB, double weightA, double weightB) {
  final vec = List<double>.filled(ObjectEmbeddingService.embeddingSize, 0.0);
  vec[idxA] = weightA;
  vec[idxB] = weightB;
  return vec;
}

void main() {
  testWidgets(
    'ScanReferenceCaptureScreen captures only on expected moves and outputs non-black JPEGs',
    (tester) async {
      final camera = _FakeCameraService();
      final embeddings = _FakeEmbeddingService();
      final classifier = _FakeClassifierService();

      final emb1 = _unitBasis(0, 1, 1.0, 0.0);
      final emb2 = _unitBasis(0, 2, 0.6, 0.8);
      final emb3 = _unitBasis(0, 3, 0.5, 0.866);
      embeddings.nextEmbeddings.addAll([
        emb1, // front frame 1
        emb1, // front frame 2
        emb1, // front frame 3 (captures Shot 1)
        emb1, // static check on step 2 (must NOT advance)
        emb2, // horizontal move on step 2 (waits for steady)
        emb2, // steady frame on step 2 (captures Shot 2)
        emb3, // opposite horizontal move on step 3 (waits for steady)
        emb3, // steady frame on step 3 (captures Shot 3)
      ]);

      AlarmScanChallenge? result;
      var fakeNow = DateTime(2026, 12, 9, 10, 0, 0);

      await tester.pumpWidget(
        ShadApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context)
                        .push<AlarmScanChallenge>(
                          MaterialPageRoute(
                            builder: (_) => ScanReferenceCaptureScreen(
                              cameraService: camera,
                              embeddingService: embeddings,
                              classifierService: classifier,
                              targetShots: 3,
                              now: () => fakeNow,
                            ),
                          ),
                        );
                  },
                  child: const Text('Start'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Start'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(ScanOverlayFrame), findsOneWidget);
      expect(find.text('0/3'), findsOneWidget);

      await tester.tap(find.text('Start multi-angle scan'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(camera.onFrame, isNotNull);

      // Step 1 (Front): 3 steady frames -> Shot 1 captured.
      for (var i = 0; i < 3; i++) {
        fakeNow = fakeNow.add(const Duration(milliseconds: 350));
        camera.onFrame!(_FakeCameraImage(boxCx: 12, boxCy: 12));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('1/3'), findsOneWidget);

      // Step 2 (Side 1): static frame after 2s MUST NOT advance!
      fakeNow = fakeNow.add(const Duration(seconds: 2));
      camera.onFrame!(_FakeCameraImage(boxCx: 12, boxCy: 12));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('1/3'), findsOneWidget);

      // Step 2 (Side 1): horizontal move waits for a steady frame, then
      // Shot 2 is captured.
      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      camera.onFrame!(_FakeCameraImage(boxCx: 16, boxCy: 12));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('1/3'), findsOneWidget);

      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      camera.onFrame!(_FakeCameraImage(boxCx: 16, boxCy: 12));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('2/3'), findsOneWidget);

      // Step 3 (Side 2): opposite horizontal move + steady frame ->
      // Shot 3 captured & complete!
      fakeNow = fakeNow.add(const Duration(milliseconds: 900));
      camera.onFrame!(_FakeCameraImage(boxCx: 11, boxCy: 12));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      camera.onFrame!(_FakeCameraImage(boxCx: 11, boxCy: 12));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('3/3'), findsOneWidget);
      expect(camera.onFrame, isNull);
      expect(find.text('Use photo'), findsOneWidget);
      expect(find.text('Looks like: coffee mug'), findsOneWidget);

      await tester.tap(find.text('Use photo'));
      await tester.pump(const Duration(milliseconds: 200));

      expect(result, isNotNull);
      expect(result!.shotCount, 3);
      expect(result!.referenceImagesBase64, hasLength(3));
      expect(result!.referenceEmbeddings, hasLength(3));
      expect(result!.name, 'coffee mug');

      // Verify all saved JPEGs decode to real non-black images.
      for (final b64 in result!.referenceImagesBase64) {
        final decoded = img.decodeJpg(base64Decode(b64));
        expect(decoded, isNotNull);
        var maxChannel = 0;
        for (final pixel in decoded!) {
          if (pixel.r > maxChannel) maxChannel = pixel.r.toInt();
        }
        expect(maxChannel, greaterThan(150));
      }
    },
  );

  testWidgets(
    'ScanVerificationScreen shows fancy overlay and verifies live without pressing any button',
    (tester) async {
      final camera = _FakeCameraService();
      final embeddings = _FakeEmbeddingService();
      final classifier = _FakeClassifierService();
      final dummyJpg = base64Encode(
        img.encodeJpg(img.Image(width: 4, height: 4)),
      );
      final challenge = AlarmScanChallenge(
        id: 'scan_1',
        name: 'Coffee mug',
        referenceImageBase64: dummyJpg,
        referenceImagesBase64: [dummyJpg, dummyJpg],
        referenceEmbeddings: [
          _unitBasis(0, 1, 1.0, 0.0),
          _unitBasis(0, 2, 0.6, 0.8),
        ],
        detectedLabel: 'coffee mug',
      );

      bool? verified;
      var fakeNow = DateTime(2026, 12, 9, 10, 0, 0);

      await tester.pumpWidget(
        ShadApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    verified = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => ScanVerificationScreen(
                          challenge: challenge,
                          cameraService: camera,
                          embeddingService: embeddings,
                          classifierService: classifier,
                          matchThreshold: 0.70,
                          requiredConsecutiveMatches: 2,
                          now: () => fakeNow,
                        ),
                      ),
                    );
                  },
                  child: const Text('Verify'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Verify'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(ScanOverlayFrame), findsOneWidget);
      expect(find.text('Show: Coffee mug'), findsOneWidget);
      expect(
        find.text('Align the object inside the frame — checking automatically'),
        findsOneWidget,
      );
      expect(camera.onFrame, isNotNull);

      // Non-matching frame keeps scanning.
      embeddings.nextSimilarity = 0.45;
      camera.onFrame!(_FakeCameraImage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(verified, isNull);

      // High similarity but a different detected label must NOT match:
      // whole-image embeddings alone cannot tell objects apart on a
      // similar background.
      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      embeddings.nextSimilarity = 0.86;
      classifier.labels = const ['computer keyboard', 'desk', 'office'];
      camera.onFrame!(_FakeCameraImage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(verified, isNull);

      // First matching frame -> "Hold steady… matching".
      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      embeddings.nextSimilarity = 0.84;
      classifier.labels = const ['coffee mug', 'cup', 'tableware'];
      camera.onFrame!(_FakeCameraImage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Hold steady… matching'), findsOneWidget);
      expect(verified, isNull);

      // Second consecutive matching frame -> verified and auto-pops true!
      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      embeddings.nextSimilarity = 0.86;
      camera.onFrame!(_FakeCameraImage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Object verified!'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 350));
      expect(verified, isTrue);
    },
  );
}
