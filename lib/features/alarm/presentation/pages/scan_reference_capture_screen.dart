import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/core/ml/virtual_environment_augmenter.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/services/multi_angle_tracker.dart';
import 'package:ai_alarm/features/alarm/presentation/widgets/scan_overlay_frame.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/widgets/camera_preview_frame.dart';
import 'package:camera/camera.dart' show CameraImage, ImageFormatGroup;
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, debugPrint, defaultTargetPlatform;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadBadge,
        ShadButton,
        ShadButtonSize,
        ShadIconButton,
        ShadInput,
        ShadSonner,
        ShadTheme,
        ShadToast,
        ShadTooltip;

class _CapturedAngleShot {
  const _CapturedAngleShot({
    required this.jpegBytes,
    required this.base64Data,
    required this.lumaGrid,
    required this.windowEmbedding,
    required this.centerEmbedding,
    required this.spatialEmbedding,
    this.lensDirection,
  });

  final Uint8List jpegBytes;
  final String base64Data;
  final Uint8List lumaGrid;
  final List<double>? windowEmbedding;
  final List<double>? centerEmbedding;
  final List<double>? spatialEmbedding;
  final String? lensDirection;
}

/// Captures as many angles of a real-world object as possible (up to [maxShots],
/// with [minShots] required to finish early), then extracts multi-token DINOv2
/// embeddings plus silent virtual lighting/tilt variations before saving.
class ScanReferenceCaptureScreen extends StatefulWidget {
  const ScanReferenceCaptureScreen({
    super.key,
    this.cameraService,
    this.embeddingService,
    this.tracker,
    this.targetShots,
    this.minShots = 4,
    this.maxShots = 12,
    this.now,
  });

  static const int _referenceMaxDimension = 480;
  static const int _jpegQuality = 84;
  static const Duration _frameThrottle = Duration(milliseconds: 260);

  final CameraService? cameraService;
  final ObjectEmbeddingService? embeddingService;
  final MultiAngleTracker? tracker;

  /// Optional fixed shot count override (used in tests or callers that want
  /// auto-finish at an exact count).
  final int? targetShots;

  /// Minimum angles required before the user can tap Done.
  final int minShots;

  /// Maximum angles encouraged during multi-angle sweep.
  final int maxShots;

  final DateTime Function()? now;

  @override
  State<ScanReferenceCaptureScreen> createState() =>
      _ScanReferenceCaptureScreenState();
}

class _ScanReferenceCaptureScreenState
    extends State<ScanReferenceCaptureScreen> {
  late final CameraService _cameraService;
  late final ObjectEmbeddingService _embeddingService;
  late final MultiAngleTracker _tracker;
  late final bool _ownsCamera;
  late final bool _ownsEmbedding;

  final TextEditingController _nameController = TextEditingController();
  final ScrollController _stripScrollController = ScrollController();
  final ScrollController _reviewScrollController = ScrollController();
  final List<_CapturedAngleShot> _shots = [];

  bool _cameraReady = false;
  bool _embeddingReady = false;
  bool _isAutoCapturing = false;
  bool _isFrameBusy = false;
  bool _inReview = false;
  bool _isFinalizing = false;
  double _moveProgress = 0.0;
  AngleGuidance _guidance = AngleGuidance.holdSteady;
  int _selectedReviewIndex = 0;

  /// Index of the shot being retaken, or null when capturing appends a new
  /// angle. Set when the user taps retake on a thumbnail in review.
  int? _pendingRetakeIndex;
  String? _error;
  DateTime _lastFrameAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pollTimer;

  int get _effectiveMinShots =>
      widget.targetShots ?? widget.minShots.clamp(1, _effectiveMaxShots);

  int get _effectiveMaxShots =>
      widget.targetShots ?? (widget.maxShots < 1 ? 1 : widget.maxShots);

  bool get _hasMinShots => _shots.length >= _effectiveMinShots;
  bool get _isAtMaxShots => _shots.length >= _effectiveMaxShots;

  @override
  void initState() {
    super.initState();
    _ownsCamera = widget.cameraService == null;
    _ownsEmbedding = widget.embeddingService == null;
    _cameraService = widget.cameraService ?? CameraService();
    _embeddingService = widget.embeddingService ?? ObjectEmbeddingService();
    _tracker = widget.tracker ?? MultiAngleTracker();

    _initializeServices();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _nameController.dispose();
    _stripScrollController.dispose();
    _reviewScrollController.dispose();
    if (_ownsCamera) {
      _cameraService.dispose();
    } else {
      _cameraService.stopImageStream();
    }
    if (_ownsEmbedding) {
      _embeddingService.dispose();
    }
    super.dispose();
  }

  Future<void> _initializeServices() async {
    try {
      await _cameraService.initialize();
      if (!mounted) return;
      setState(() => _cameraReady = true);
    } catch (e) {
      debugPrint('Camera init failed: $e');
      if (mounted) setState(() => _error = 'camera_init_failed');
      return;
    }

    _embeddingService
        .initialize()
        .then((_) {
          if (mounted) setState(() => _embeddingReady = true);
        })
        .catchError((Object e) {
          debugPrint('Embedding model init failed: $e');
        });
  }

  Future<void> _startAutoScan() async {
    if (!_cameraReady || _isAutoCapturing || _isAtMaxShots) return;
    setState(() {
      _inReview = false;
      _isAutoCapturing = true;
      _moveProgress = 0.0;
      _guidance = _shots.isEmpty
          ? AngleGuidance.holdSteady
          : AngleGuidance.moveToNewAngle;
    });

    if (_cameraService.supportsImageStreaming) {
      try {
        await _cameraService.startImageStream(_onStreamFrame);
        return;
      } catch (e) {
        debugPrint('Image stream unavailable, falling back to polling: $e');
      }
    }

    if (_cameraService.isInitialized) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(
        const Duration(milliseconds: 450),
        (_) => _pollCaptureFrame(),
      );
      unawaited(_pollCaptureFrame());
    }
  }

  Future<void> _stopAutoScan() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    try {
      await _cameraService.stopImageStream();
    } catch (e) {
      debugPrint('Failed to stop image stream: $e');
    }
    if (mounted) {
      setState(() => _isAutoCapturing = false);
    }
  }

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  void _onStreamFrame(CameraImage image) {
    if (!mounted ||
        !_isAutoCapturing ||
        _inReview ||
        _isAtMaxShots ||
        _isFrameBusy) {
      return;
    }
    final now = _now();
    if (now.difference(_lastFrameAt) <
        ScanReferenceCaptureScreen._frameThrottle) {
      return;
    }
    _lastFrameAt = now;
    _isFrameBusy = true;

    final rotation =
        defaultTargetPlatform == TargetPlatform.android &&
            image.width > image.height
        ? _cameraService.sensorOrientation
        : 0;

    // Copy camera bytes synchronously before returning from the stream callback
    // so native camera buffers cannot be recycled or zeroed during inference.
    final snapshot = CameraFrameSnapshot.fromCameraImage(
      image,
      rotationDegrees: rotation,
    );

    unawaited(
      _evaluateSnapshot(snapshot, now).whenComplete(() {
        _isFrameBusy = false;
      }),
    );
  }

  Future<void> _evaluateSnapshot(
    CameraFrameSnapshot snapshot,
    DateTime now,
  ) async {
    if (snapshot.resolvedFormat == ImageFormatGroup.unknown) {
      return;
    }

    final lumaGrid = snapshot.toLumaGrid(
      gridSize: _tracker.gridSize,
      cropFraction: ObjectEmbeddingService.liveWindowCropFraction,
    );

    MultiCropEmbeddings? multiEmb;
    if (_embeddingReady) {
      try {
        multiEmb = await _embeddingService.extractSnapshotMultiCropEmbeddings(
          snapshot,
        );
      } catch (_) {
        // Runs per frame — stay quiet and keep tracking on luma grids.
      }
    }

    if (!mounted || !_isAutoCapturing || _inReview || _isAtMaxShots) return;

    final existingEmbeddings = [
      for (final shot in _shots)
        if (shot.windowEmbedding != null) shot.windowEmbedding!,
    ];

    final evaluation = _tracker.evaluate(
      shotIndex: _shots.length,
      lumaGrid: lumaGrid,
      now: now,
      embedding: multiEmb?.window,
      existingEmbeddings: existingEmbeddings,
    );

    if (!evaluation.shouldCapture) {
      setState(() {
        _moveProgress = evaluation.moveProgress;
        _guidance = evaluation.guidance;
      });
      return;
    }

    final jpeg = snapshot.toJpeg(
      maxDimension: ScanReferenceCaptureScreen._referenceMaxDimension,
      quality: ScanReferenceCaptureScreen._jpegQuality,
      cropFraction: ObjectEmbeddingService.referenceSavedCropFraction,
    );
    await _recordShot(
      jpeg,
      lumaGrid: lumaGrid,
      windowEmbedding: multiEmb?.window,
      centerEmbedding: multiEmb?.center,
      spatialEmbedding: multiEmb?.spatialGrid,
    );
  }

  Future<void> _pollCaptureFrame() async {
    if (!mounted ||
        !_isAutoCapturing ||
        _inReview ||
        _isAtMaxShots ||
        _isFrameBusy ||
        !_cameraService.isInitialized) {
      return;
    }

    _isFrameBusy = true;
    try {
      final rawBytes = await _cameraService.capturePhoto();
      if (!mounted || !_isAutoCapturing || _inReview || _isAtMaxShots) return;

      final croppedJpeg = encodeReferenceJpeg(
        rawBytes,
        maxDimension: ScanReferenceCaptureScreen._referenceMaxDimension,
        quality: ScanReferenceCaptureScreen._jpegQuality,
        cropFraction: ObjectEmbeddingService.referenceSavedCropFraction,
      );
      final lumaGrid = imageBytesToLumaGrid(
        croppedJpeg,
        gridSize: _tracker.gridSize,
      );

      MultiCropEmbeddings? multiEmb;
      if (_embeddingReady) {
        try {
          multiEmb = await _embeddingService.extractImageMultiCropEmbeddings(
            croppedJpeg,
            windowCropFraction:
                ObjectEmbeddingService.referenceWindowInSavedCrop,
          );
        } catch (_) {
          // Runs per frame — stay quiet and keep tracking on luma grids.
        }
      }

      if (!mounted || !_isAutoCapturing || _inReview || _isAtMaxShots) return;

      final existingEmbeddings = [
        for (final shot in _shots)
          if (shot.windowEmbedding != null) shot.windowEmbedding!,
      ];

      final evaluation = _tracker.evaluate(
        shotIndex: _shots.length,
        lumaGrid: lumaGrid,
        now: _now(),
        embedding: multiEmb?.window,
        existingEmbeddings: existingEmbeddings,
      );

      if (!evaluation.shouldCapture) {
        setState(() {
          _moveProgress = evaluation.moveProgress;
          _guidance = evaluation.guidance;
        });
        return;
      }

      await _recordShot(
        croppedJpeg,
        lumaGrid: lumaGrid,
        windowEmbedding: multiEmb?.window,
        centerEmbedding: multiEmb?.center,
        spatialEmbedding: multiEmb?.spatialGrid,
      );
    } catch (e) {
      debugPrint('Auto-capture frame failed: $e');
    } finally {
      _isFrameBusy = false;
    }
  }

  Future<void> _captureManualAngle() async {
    final retakeIndex = _pendingRetakeIndex;
    if (!_cameraReady || _isFrameBusy) return;
    if (retakeIndex == null && _isAtMaxShots) return;
    if (retakeIndex != null &&
        (retakeIndex < 0 || retakeIndex >= _shots.length)) {
      setState(() => _pendingRetakeIndex = null);
      return;
    }
    _isFrameBusy = true;
    try {
      final wasAuto = _isAutoCapturing;
      await _stopAutoScan();
      final rawBytes = await _cameraService.capturePhoto();
      if (!mounted) return;
      final jpeg = encodeReferenceJpeg(
        rawBytes,
        maxDimension: ScanReferenceCaptureScreen._referenceMaxDimension,
        quality: ScanReferenceCaptureScreen._jpegQuality,
        cropFraction: ObjectEmbeddingService.referenceSavedCropFraction,
      );
      final lumaGrid = imageBytesToLumaGrid(jpeg, gridSize: _tracker.gridSize);

      MultiCropEmbeddings? multiEmb;
      if (_embeddingReady) {
        try {
          multiEmb = await _embeddingService.extractImageMultiCropEmbeddings(
            jpeg,
            windowCropFraction:
                ObjectEmbeddingService.referenceWindowInSavedCrop,
          );
        } catch (e) {
          debugPrint('Embedding extraction failed for manual shot: $e');
        }
      }
      if (!mounted) return;

      if (retakeIndex != null) {
        await _recordRetakeShot(
          retakeIndex,
          jpeg,
          lumaGrid: lumaGrid,
          windowEmbedding: multiEmb?.window,
          centerEmbedding: multiEmb?.center,
          spatialEmbedding: multiEmb?.spatialGrid,
        );
        return;
      }

      _tracker.recordManualShot(lumaGrid, _now());
      await _recordShot(
        jpeg,
        lumaGrid: lumaGrid,
        windowEmbedding: multiEmb?.window,
        centerEmbedding: multiEmb?.center,
        spatialEmbedding: multiEmb?.spatialGrid,
      );
      if (mounted && !_inReview && !_isAtMaxShots && wasAuto) {
        await _startAutoScan();
      }
    } catch (e) {
      debugPrint('Manual capture failed: $e');
      if (mounted) {
        ShadSonner.of(context).show(
          ShadToast.destructive(title: Text(context.tr.scanCaptureFailed)),
        );
      }
    } finally {
      _isFrameBusy = false;
    }
  }

  _CapturedAngleShot _buildShot(
    Uint8List jpegBytes, {
    required Uint8List lumaGrid,
    List<double>? windowEmbedding,
    List<double>? centerEmbedding,
    List<double>? spatialEmbedding,
  }) {
    return _CapturedAngleShot(
      jpegBytes: jpegBytes,
      base64Data: base64Encode(jpegBytes),
      lumaGrid: lumaGrid,
      windowEmbedding: windowEmbedding,
      centerEmbedding: centerEmbedding,
      spatialEmbedding: spatialEmbedding,
      lensDirection: _cameraService.currentLensDirection?.name,
    );
  }

  Future<void> _recordShot(
    Uint8List jpegBytes, {
    required Uint8List lumaGrid,
    List<double>? windowEmbedding,
    List<double>? centerEmbedding,
    List<double>? spatialEmbedding,
  }) async {
    if (!mounted || _isAtMaxShots) return;
    HapticFeedback.lightImpact();

    setState(() {
      _shots.add(
        _buildShot(
          jpegBytes,
          lumaGrid: lumaGrid,
          windowEmbedding: windowEmbedding,
          centerEmbedding: centerEmbedding,
          spatialEmbedding: spatialEmbedding,
        ),
      );
      _moveProgress = 0.0;
      _selectedReviewIndex = 0;
    });

    if (_isAtMaxShots) {
      await _enterReview();
    }
  }

  /// Replaces the shot at [index] with a freshly captured photo and returns
  /// to the review strip so the user sees the updated image.
  Future<void> _recordRetakeShot(
    int index,
    Uint8List jpegBytes, {
    required Uint8List lumaGrid,
    List<double>? windowEmbedding,
    List<double>? centerEmbedding,
    List<double>? spatialEmbedding,
  }) async {
    if (!mounted || index < 0 || index >= _shots.length) return;
    HapticFeedback.lightImpact();

    setState(() {
      _shots[index] = _buildShot(
        jpegBytes,
        lumaGrid: lumaGrid,
        windowEmbedding: windowEmbedding,
        centerEmbedding: centerEmbedding,
        spatialEmbedding: spatialEmbedding,
      );
      _pendingRetakeIndex = null;
      _selectedReviewIndex = index.clamp(0, _shots.length - 1);
    });
    _tracker.syncCapturedGrids([for (final s in _shots) s.lumaGrid]);
    await _enterReview();
  }

  /// Sends the user back to the camera to retake the shot at [index]. The
  /// next manual capture replaces that shot instead of appending a new one.
  Future<void> _startRetake(int index) async {
    if (index < 0 || index >= _shots.length || _isFinalizing) return;
    await _stopAutoScan();
    if (!mounted) return;
    setState(() {
      _pendingRetakeIndex = index;
      _selectedReviewIndex = index;
      _inReview = false;
      _moveProgress = 0.0;
    });
  }

  Future<void> _enterReview() async {
    await _stopAutoScan();
    if (!mounted || _shots.isEmpty) return;
    setState(() {
      _inReview = true;
      _pendingRetakeIndex = null;
      _selectedReviewIndex = _selectedReviewIndex.clamp(0, _shots.length - 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_reviewScrollController.hasClients) {
        _reviewScrollController.jumpTo(0);
      }
    });
  }

  Future<void> _resumeAddingAngles() async {
    if (_isAtMaxShots) return;
    setState(() {
      _inReview = false;
      _pendingRetakeIndex = null;
    });
  }

  Future<void> _resetShots() async {
    await _stopAutoScan();
    _tracker.reset();
    if (!mounted) return;
    _initializeServices();
    setState(() {
      _shots.clear();
      _inReview = false;
      _moveProgress = 0.0;
      _guidance = AngleGuidance.holdSteady;
      _selectedReviewIndex = 0;
      _pendingRetakeIndex = null;
    });
  }

  /// Lens used for the majority of captured shots — verification opens the
  /// same camera so the registered angles match what the user will show.
  String? get _dominantLens {
    final counts = <String, int>{};
    for (final shot in _shots) {
      final lens = shot.lensDirection;
      if (lens != null) counts[lens] = (counts[lens] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  Future<void> _confirm() async {
    if (!_hasMinShots || _isFinalizing) return;
    setState(() => _isFinalizing = true);

    try {
      if (!_embeddingService.isInitialized) {
        try {
          await _embeddingService.initialize();
        } catch (e) {
          debugPrint('Embedding model init failed: $e');
        }
      }

      final windowEmbeddings = <List<double>>[];
      final centerEmbeddings = <List<double>>[];
      final spatialEmbeddings = <List<double>>[];

      for (final shot in _shots) {
        var win = shot.windowEmbedding;
        var ctr = shot.centerEmbedding;
        var spa = shot.spatialEmbedding;
        if ((win == null || ctr == null) && _embeddingService.isInitialized) {
          try {
            final multi = await _embeddingService
                .extractImageMultiCropEmbeddings(
                  shot.jpegBytes,
                  windowCropFraction:
                      ObjectEmbeddingService.referenceWindowInSavedCrop,
                );
            win ??= multi.window;
            ctr ??= multi.center;
            spa ??= multi.spatialGrid;
          } catch (e) {
            debugPrint('Failed to re-extract shot embedding: $e');
          }
        }
        if (win != null) {
          windowEmbeddings.add(ObjectEmbeddingService.compactEmbedding(win));
        }
        if (ctr != null) {
          centerEmbeddings.add(ObjectEmbeddingService.compactEmbedding(ctr));
        }
        if (spa != null && spa.isNotEmpty) {
          spatialEmbeddings.add(ObjectEmbeddingService.compactEmbedding(spa));
        }
      }

      // Silently generate virtual lighting, color-temp, shadow, and tilt
      // variations across captured angles for morning-light resilience.
      final augmentedEmbeddings = <List<double>>[];
      if (_embeddingService.isInitialized) {
        final plan = VirtualEnvironmentAugmenter.buildSimulationPlan(
          shotCount: _shots.length,
        );
        final decodedCache = <int, img.Image>{};
        for (final task in plan) {
          try {
            final baseImage = decodedCache.putIfAbsent(task.shotIndex, () {
              final decoded = img.decodeImage(_shots[task.shotIndex].jpegBytes);
              if (decoded == null) {
                throw StateError('Failed to decode shot ${task.shotIndex}');
              }
              return img.bakeOrientation(decoded);
            });
            final augmented = VirtualEnvironmentAugmenter.apply(
              baseImage,
              task.config,
              outputSize: _embeddingService.inputSize,
            );
            final tensor = rgbImageToNchwTensor(
              augmented,
              size: _embeddingService.inputSize,
              cropFraction: ObjectEmbeddingService.referenceWindowInSavedCrop,
              normalizeImageNet: true,
            );
            final emb = await _embeddingService.extractTensorEmbedding(tensor);
            augmentedEmbeddings.add(
              ObjectEmbeddingService.compactEmbedding(emb),
            );
          } catch (e) {
            debugPrint(
              'Virtual augmentation failed for shot ${task.shotIndex}: $e',
            );
          }
        }
      }

      if (!mounted) return;
      final images = [for (final shot in _shots) shot.base64Data];
      final rawName = _nameController.text.trim();
      final fallbackName = context.tr.scanDefaultObjectName;

      Navigator.of(context).pop(
        AlarmScanChallenge(
          id: AlarmChallenge.newId('scan'),
          name: rawName.isEmpty ? fallbackName : rawName,
          referenceImageBase64: images.first,
          referenceImagesBase64: images,
          referenceEmbeddings: windowEmbeddings.length == images.length
              ? windowEmbeddings
              : const [],
          centerEmbeddings: centerEmbeddings.length == images.length
              ? centerEmbeddings
              : const [],
          spatialEmbeddings: spatialEmbeddings.length == images.length
              ? spatialEmbeddings
              : const [],
          augmentedEmbeddings: augmentedEmbeddings,
          cameraLens: _dominantLens,
        ),
      );
    } finally {
      if (mounted) setState(() => _isFinalizing = false);
    }
  }

  /// Removes the shot at [index] during review, updates the tracker, and
  /// returns to camera capture if fewer than [_effectiveMinShots] remain.
  Future<void> _removeShot(int index) async {
    if (index < 0 || index >= _shots.length || _isFinalizing) return;
    await _stopAutoScan();
    if (!mounted) return;
    setState(() {
      _shots.removeAt(index);
      if (_pendingRetakeIndex == index) {
        _pendingRetakeIndex = null;
      } else if (_pendingRetakeIndex != null && _pendingRetakeIndex! > index) {
        _pendingRetakeIndex = _pendingRetakeIndex! - 1;
      }
      _selectedReviewIndex = _shots.isEmpty
          ? 0
          : index.clamp(0, _shots.length - 1);
    });
    _tracker.syncCapturedGrids([for (final s in _shots) s.lumaGrid]);
    if (!_hasMinShots && _cameraReady) {
      setState(() => _inReview = false);
    }
  }

  String _guidanceMessage(AppLocalizations l10n) {
    final retakeIndex = _pendingRetakeIndex;
    if (retakeIndex != null) {
      return l10n.scanRetakeAngle(retakeIndex + 1);
    }
    if (!_isAutoCapturing) {
      return _shots.isEmpty
          ? l10n.scanMultiAngleHintStart
          : l10n.scanCaptureHintManual;
    }
    if (_hasMinShots &&
        _guidance != AngleGuidance.darkFrame &&
        _guidance != AngleGuidance.holdSteady) {
      return l10n.scanEncourageMoreAngles(_shots.length, _effectiveMaxShots);
    }
    return switch (_guidance) {
      AngleGuidance.darkFrame => l10n.scanGuidanceDarkFrame,
      AngleGuidance.holdSteady => l10n.scanGuidanceHoldSteady,
      AngleGuidance.moveHorizontally => l10n.scanGuidanceMoveHorizontally,
      AngleGuidance.moveVertically => l10n.scanGuidanceMoveVertically,
      AngleGuidance.angleTooSimilar => l10n.scanGuidanceAngleTooSimilar,
      AngleGuidance.moveToNewAngle => l10n.scanGuidanceMoveToNewAngle,
      AngleGuidance.moveLeft => l10n.scanAngleLeft,
      AngleGuidance.moveRight => l10n.scanAngleRight,
      AngleGuidance.tiltUp => l10n.scanAngleTop,
      AngleGuidance.captured => l10n.scanMultiAngleHintMove,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    const canvasColor = Color(0xFF09090B);

    return AppDarkScope(
      child: MaxWidth(
        maxWidth: 720,
        child: ShadScaffold(
          backgroundColor: canvasColor,
          appBar: ShadAppBar(
            title: l10n.scanChallengeTitle,
            backgroundColor: canvasColor,
            foregroundColor: Colors.white,
            actions: [
              if (_cameraReady)
                ShadBadge.secondary(
                  child: Text('${_shots.length}/$_effectiveMaxShots'),
                ),
              if (_cameraReady &&
                  _cameraService.hasMultipleCameras &&
                  !_inReview)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: ShadTooltip(
                    builder: (_) => Text(l10n.cameraSwitch),
                    child: ShadIconButton.ghost(
                      foregroundColor: Colors.white,
                      icon: const Icon(LucideIcons.switchCamera, size: 19),
                      onPressed: () async {
                        await _stopAutoScan();
                        _tracker.reset();
                        await _cameraService.switchCamera();
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _buildStage(l10n)),
                _buildBottomPanel(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStage(AppLocalizations l10n) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error == 'no_camera'
                ? l10n.scanNoCamera
                : l10n.scanCameraUnavailable,
            style: const TextStyle(color: Colors.white70),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_inReview && _shots.isNotEmpty) {
      final selectedIndex = _selectedReviewIndex.clamp(0, _shots.length - 1);
      final selectedShot = _shots[selectedIndex];

      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            color: const Color(0xFF18181B),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(
                      selectedShot.jpegBytes,
                      key: ValueKey(
                        'main_${selectedIndex}_${selectedShot.base64Data.hashCode}',
                      ),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(
                          LucideIcons.imageOff,
                          color: Colors.white54,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 68,
                  child: ListView.separated(
                    controller: _reviewScrollController,
                    scrollDirection: Axis.horizontal,
                    itemCount: _shots.length + (_isAtMaxShots ? 0 : 1),
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      if (i == _shots.length) {
                        return GestureDetector(
                          onTap: _isFinalizing ? null : _resumeAddingAngles,
                          child: Container(
                            width: 68,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                              color: Colors.white.withValues(alpha: 0.06),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 2,
                              children: [
                                const Icon(
                                  LucideIcons.plus,
                                  color: Colors.white70,
                                  size: 18,
                                ),
                                Text(
                                  l10n.scanAddMoreAngles,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return GestureDetector(
                        onTap: () => setState(() => _selectedReviewIndex = i),
                        child: Container(
                          width: 68,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: i == selectedIndex
                                  ? const Color(0xFF22C55E)
                                  : Colors.white.withValues(alpha: 0.16),
                              width: i == selectedIndex ? 2 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(
                                  _shots[i].jpegBytes,
                                  key: ValueKey(
                                    'thumb_${i}_${_shots[i].base64Data.hashCode}',
                                  ),
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Icon(
                                      LucideIcons.imageOff,
                                      color: Colors.white54,
                                      size: 18,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  left: 4,
                                  child: Container(
                                    width: 19,
                                    height: 19,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.72,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      '${i + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_shots.length > 1)
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: GestureDetector(
                                      onTap: () => _removeShot(i),
                                      child: Container(
                                        width: 19,
                                        height: 19,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.72,
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          LucideIcons.x,
                                          size: 11,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  bottom: 4,
                                  right: 4,
                                  child: GestureDetector(
                                    onTap: _isFinalizing
                                        ? null
                                        : () => _startRetake(i),
                                    child: Container(
                                      width: 19,
                                      height: 19,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.72,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        LucideIcons.refreshCcw,
                                        size: 11,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_cameraReady) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CameraPreviewFrame(controller: _cameraService.controller),
            ScanOverlayFrame(
              isScanning: _isAutoCapturing,
              verified: _isAtMaxShots,
              matchProgress: _moveProgress,
              completedSteps: _shots.length,
              totalSteps: _effectiveMaxShots,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomPanel(AppLocalizations l10n) {
    final theme = ShadTheme.of(context);

    if (_inReview) {
      final maxScrollHeight = math.min(
        180.0,
        MediaQuery.sizeOf(context).height * 0.28,
      );

      return Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF18181B),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxScrollHeight),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Text(
                      l10n.scanMultiAngleHintComplete,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    ShadInput(
                      controller: _nameController,
                      placeholder: Text(
                        l10n.scanChallengeNameHint,
                        style: const TextStyle(color: Colors.white54),
                      ),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            Row(
              spacing: 12,
              children: [
                ShadButton.outline(
                  enabled: !_isFinalizing,
                  onPressed: _resetShots,
                  leading: const Icon(LucideIcons.rotateCcw, size: 15),
                  child: Text(
                    l10n.scanRetakeAll,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),

                Expanded(
                  flex: 2,
                  child: ShadButton(
                    enabled: !_isFinalizing,
                    onPressed: _confirm,
                    leading: _isFinalizing
                        ? const SizedBox.square(
                            dimension: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(LucideIcons.check, size: 15),
                    child: Text(
                      _isFinalizing
                          ? l10n.scanSavingEmbeddings
                          : (widget.targetShots != null
                                ? l10n.scanUsePhoto
                                : l10n.scanSaveObject),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF18181B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_shots.isNotEmpty)
            SizedBox(
              height: 50,
              child: ListView.separated(
                controller: _stripScrollController,
                scrollDirection: Axis.horizontal,
                itemCount: _effectiveMaxShots,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  if (i >= _shots.length) {
                    return SizedBox(
                      width: 50,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: theme.radius,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                          color: Colors.white.withValues(alpha: 0.04),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.45),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    );
                  }

                  return GestureDetector(
                    onTap: _isFinalizing
                        ? null
                        : () {
                            setState(() => _selectedReviewIndex = i);
                            _enterReview();
                          },
                    child: SizedBox(
                      width: 50,
                      child: ClipRRect(
                        borderRadius: theme.radius,
                        child: Image.memory(
                          _shots[i].jpegBytes,
                          key: ValueKey(
                            'strip_${i}_${_shots[i].base64Data.hashCode}',
                          ),
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_isAutoCapturing)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 5,
                color: Colors.white.withValues(alpha: 0.12),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  widthFactor: _moveProgress.clamp(0.0, 1.0),
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFF38BDF8),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
          Text(
            _guidanceMessage(l10n),
            style: const TextStyle(color: Colors.white70, fontSize: 13),
            textAlign: TextAlign.center,
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: ShadButton(
                  size: ShadButtonSize.sm,
                  enabled: _cameraReady && !_isFinalizing,
                  onPressed: _captureManualAngle,
                  leading: Icon(
                    _pendingRetakeIndex != null
                        ? LucideIcons.refreshCcw
                        : LucideIcons.camera,
                    size: 15,
                  ),
                  child: Text(
                    _pendingRetakeIndex != null
                        ? l10n.scanRetake
                        : l10n.scanCaptureManual,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ),
              ShadTooltip(
                builder: (_) => Text(
                  _isAutoCapturing
                      ? l10n.scanAutoScanStop
                      : l10n.scanMultiAngleStart,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                child: ShadIconButton.outline(
                  enabled:
                      _cameraReady &&
                      !_isFinalizing &&
                      _pendingRetakeIndex == null,
                  onPressed: _isAutoCapturing ? _stopAutoScan : _startAutoScan,
                  icon: Icon(
                    _isAutoCapturing ? LucideIcons.square : LucideIcons.scanEye,
                    size: 16,
                  ),
                ),
              ),
              if (_hasMinShots)
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  enabled: !_isFinalizing,
                  onPressed: _enterReview,
                  child: Text(
                    l10n.scanDoneAction(_shots.length),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
