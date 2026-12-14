import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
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
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons, ShadApp;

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
  final List<MultiCropEmbeddings> nextMultiEmbeddings = [];
  MultiCropEmbeddings? liveMultiEmbedding;
  int tensorEmbeddingsComputed = 0;

  @override
  bool get isInitialized => initialized;

  @override
  Future<void> initialize({CameraLensDirection? preferredLens}) async {
    initialized = true;
  }

  @override
  Future<MultiCropEmbeddings> extractSnapshotMultiCropEmbeddings(
    CameraFrameSnapshot snapshot, {
    double windowCropFraction = ObjectEmbeddingService.liveWindowCropFraction,
    double centerCropFraction = ObjectEmbeddingService.liveCenterCropFraction,
    bool includeNormalized = false,
  }) async {
    if (nextMultiEmbeddings.isNotEmpty) {
      return nextMultiEmbeddings.removeAt(0);
    }
    if (liveMultiEmbedding != null) {
      return liveMultiEmbedding!;
    }
    final fallback = List<double>.filled(
      ObjectEmbeddingService.embeddingSize,
      0.01,
    );
    return MultiCropEmbeddings(window: fallback, center: fallback);
  }

  @override
  Future<MultiCropEmbeddings> extractImageMultiCropEmbeddings(
    Uint8List imageBytes, {
    double windowCropFraction = ObjectEmbeddingService.liveWindowCropFraction,
    double centerCropFraction = ObjectEmbeddingService.liveCenterCropFraction,
    bool includeNormalized = false,
  }) async {
    final fallback = List<double>.filled(
      ObjectEmbeddingService.embeddingSize,
      0.01,
    );
    return MultiCropEmbeddings(
      window: fallback,
      center: fallback,
      spatialGrid: _spatialGridWithBasis(50),
    );
  }

  @override
  Future<List<double>> extractTensorEmbedding(Float32List tensor) async {
    tensorEmbeddingsComputed++;
    return _unitBasis(0, 5, 0.7, 0.7141);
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

List<double> _spatialGridWithBasis(int baseIdx) {
  return [
    for (
      var cell = 0;
      cell < ObjectEmbeddingService.spatialGridCellCount;
      cell++
    )
      ..._unitBasis(baseIdx + cell, baseIdx + cell + 1, 1.0, 0.0),
  ];
}

void main() {
  testWidgets(
    'ScanReferenceCaptureScreen hides lighting adjusters, captures multi-angle spatial tokens, and trains silent virtual augmentations',
    (tester) async {
      final camera = _FakeCameraService();
      final embeddings = _FakeEmbeddingService();

      final emb1 = MultiCropEmbeddings(
        window: _unitBasis(0, 1, 1.0, 0.0),
        center: _unitBasis(10, 11, 1.0, 0.0),
        spatialGrid: _spatialGridWithBasis(20),
      );
      final emb2 = MultiCropEmbeddings(
        window: _unitBasis(0, 2, 0.6, 0.8),
        center: _unitBasis(10, 12, 0.6, 0.8),
        spatialGrid: _spatialGridWithBasis(30),
      );
      final emb3 = MultiCropEmbeddings(
        window: _unitBasis(0, 3, 0.5, 0.866),
        center: _unitBasis(10, 13, 0.5, 0.866),
        spatialGrid: _spatialGridWithBasis(40),
      );
      embeddings.nextMultiEmbeddings.addAll([
        emb1, // front frame 1
        emb1, // front frame 2
        emb1, // front frame 3 (captures Shot 1)
        emb1, // static check on step 2 (must NOT advance)
        emb2, // distinct angle 2 (waits for steady)
        emb2, // steady frame 2 (captures Shot 2)
        emb3, // distinct angle 3 (waits for steady)
        emb3, // steady frame 3 (captures Shot 3)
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

      await tester.tap(find.byIcon(LucideIcons.scanEye));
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

      // Static frame after 2s MUST NOT advance!
      fakeNow = fakeNow.add(const Duration(seconds: 2));
      camera.onFrame!(_FakeCameraImage(boxCx: 12, boxCy: 12));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('1/3'), findsOneWidget);

      // Angle 2: move + settle -> Shot 2 captured.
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

      // Angle 3: move + settle -> Shot 3 captured & enters Review!
      fakeNow = fakeNow.add(const Duration(milliseconds: 900));
      camera.onFrame!(_FakeCameraImage(boxCx: 11, boxCy: 9));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      camera.onFrame!(_FakeCameraImage(boxCx: 11, boxCy: 9));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('3/3'), findsOneWidget);
      expect(camera.onFrame, isNull);
      // Color/lighting adjusters must be hidden from the UI.
      expect(find.text('Virtual light & environment'), findsNothing);
      expect(find.text('Dim room'), findsNothing);
      expect(find.text('Use photo'), findsOneWidget);

      // Enter custom item name and save.
      await tester.enterText(find.byType(EditableText), 'Desk mug');
      await tester.tap(find.text('Use photo'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.shotCount, 3);
      expect(result!.referenceImagesBase64, hasLength(3));
      expect(result!.referenceEmbeddings, hasLength(3));
      expect(result!.centerEmbeddings, hasLength(3));
      expect(result!.spatialEmbeddings, hasLength(3));
      expect(result!.augmentedEmbeddings, isNotEmpty);
      expect(result!.name, 'Desk mug');
      expect(embeddings.tensorEmbeddingsComputed, greaterThan(0));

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
    'ScanReferenceCaptureScreen defaults to encouraging up to 12 angles while allowing Done at 4',
    (tester) async {
      final camera = _FakeCameraService();
      final embeddings = _FakeEmbeddingService();

      for (var i = 0; i < 12; i++) {
        embeddings.nextMultiEmbeddings.add(
          MultiCropEmbeddings(
            window: _unitBasis(0, (i % 10) + 1, 0.5, 0.866),
            center: _unitBasis(10, (i % 10) + 11, 0.5, 0.866),
            spatialGrid: _spatialGridWithBasis(20 + (i % 5) * 10),
          ),
        );
      }
      for (var j = 0; j < 2; j++) {
        embeddings.nextMultiEmbeddings.insert(
          0,
          MultiCropEmbeddings(
            window: _unitBasis(0, 1, 1.0, 0.0),
            center: _unitBasis(10, 11, 1.0, 0.0),
            spatialGrid: _spatialGridWithBasis(20),
          ),
        );
      }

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

      expect(find.text('0/12'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.scanEye));
      await tester.pump(const Duration(milliseconds: 100));

      // Front shot
      for (var i = 0; i < 3; i++) {
        fakeNow = fakeNow.add(const Duration(milliseconds: 350));
        camera.onFrame!(_FakeCameraImage(boxCx: 12, boxCy: 12));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(find.text('1/12'), findsOneWidget);

      // 3 more distinct angles -> Done (4) appears while scan encourages more.
      const positions = [(16, 12), (8, 12), (12, 16)];
      for (final (cx, cy) in positions) {
        fakeNow = fakeNow.add(const Duration(milliseconds: 700));
        camera.onFrame!(_FakeCameraImage(boxCx: cx, boxCy: cy));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        fakeNow = fakeNow.add(const Duration(milliseconds: 350));
        camera.onFrame!(_FakeCameraImage(boxCx: cx, boxCy: cy));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
      }

      expect(find.text('4/12'), findsOneWidget);
      expect(find.text('Done (4)'), findsOneWidget);

      await tester.tap(find.text('Done (4)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save object'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.shotCount, 4);
      expect(result!.spatialEmbeddings, hasLength(4));
      expect(result!.augmentedEmbeddings, isNotEmpty);
    },
  );

  testWidgets(
    'ScanReferenceCaptureScreen captures manually and retakes a single shot',
    (tester) async {
      final camera = _FakeCameraService();
      final embeddings = _FakeEmbeddingService();

      AlarmScanChallenge? result;
      final fakeNow = DateTime(2026, 12, 9, 10, 0, 0);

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
                              targetShots: 2,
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

      // Manual capture is the primary action — no auto scan required.
      expect(camera.onFrame, isNull);
      await tester.tap(find.text('Capture'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('1/2'), findsOneWidget);

      await tester.tap(find.text('Capture'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('2/2'), findsOneWidget);

      // Max shots reached -> review mode with per-shot retake/remove buttons.
      expect(find.text('Use photo'), findsOneWidget);

      // Retake the first shot: returns to camera, next capture replaces it.
      await tester.tap(find.byIcon(LucideIcons.refreshCcw).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Retake photo'), findsOneWidget);

      await tester.tap(find.text('Retake photo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Use photo'), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'Mug');
      await tester.tap(find.text('Use photo'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.shotCount, 2);
      expect(result!.name, 'Mug');
    },
  );

  testWidgets(
    'ScanVerificationScreen verifies label-free using DINOv2 CLS, center, and spatial tokens',
    (tester) async {
      final camera = _FakeCameraService();
      final embeddings = _FakeEmbeddingService();
      final dummyJpg = base64Encode(
        img.encodeJpg(img.Image(width: 8, height: 8)),
      );
      final challenge = AlarmScanChallenge(
        id: 'scan_1',
        name: 'Fireplace',
        referenceImageBase64: dummyJpg,
        referenceImagesBase64: [dummyJpg, dummyJpg],
        referenceEmbeddings: [
          _unitBasis(0, 1, 1.0, 0.0),
          _unitBasis(0, 2, 0.6, 0.8),
        ],
        centerEmbeddings: [
          _unitBasis(10, 11, 1.0, 0.0),
          _unitBasis(10, 12, 0.6, 0.8),
        ],
        spatialEmbeddings: [
          _spatialGridWithBasis(20),
          _spatialGridWithBasis(30),
        ],
        augmentedEmbeddings: [_unitBasis(0, 3, 0.8, 0.6)],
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
                          matchThreshold: 0.72,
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
      expect(find.text('Show: Fireplace'), findsOneWidget);
      expect(camera.onFrame, isNotNull);

      // Different object (e.g. dark coat): CLS matches partially, but center
      // foreground and spatial grid disagree -> MUST NOT verify!
      embeddings.liveMultiEmbedding = MultiCropEmbeddings(
        window: _unitBasis(0, 4, 0.78, 0.6258),
        center: _unitBasis(60, 61, 1.0, 0.0),
        spatialGrid: _spatialGridWithBasis(70),
      );
      camera.onFrame!(_FakeCameraImage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(verified, isNull);

      // First matching frame (matches augmented lighting + center + spatial grid)
      // -> "Hold still… verifying object".
      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
      embeddings.liveMultiEmbedding = MultiCropEmbeddings(
        window: _unitBasis(0, 3, 0.8, 0.6),
        center: _unitBasis(10, 11, 0.92, 0.3919),
        spatialGrid: _spatialGridWithBasis(20),
      );
      camera.onFrame!(_FakeCameraImage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Hold still… verifying object'), findsOneWidget);
      expect(verified, isNull);

      // Second consecutive matching frame -> verified and auto-pops true!
      fakeNow = fakeNow.add(const Duration(milliseconds: 400));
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
