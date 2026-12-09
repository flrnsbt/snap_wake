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
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/services/multi_angle_tracker.dart';
import 'package:ai_alarm/features/alarm/presentation/widgets/scan_overlay_frame.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/widgets/camera_preview_frame.dart';
import 'package:camera/camera.dart' show CameraImage, ImageFormatGroup;
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, defaultTargetPlatform;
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
        ShadTheme;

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
    } catch (_) {
      if (mounted) setState(() => _error = 'camera_init_failed');
      return;
    }

    _embeddingService
        .initialize()
        .then((_) {
          if (mounted) setState(() => _embeddingReady = true);
        })
        .catchError((_) {});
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
      } catch (_) {}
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
    } catch (_) {}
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
      } catch (_) {}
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
        } catch (_) {}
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
    } catch (_) {
    } finally {
      _isFrameBusy = false;
    }
  }

  Future<void> _captureManualAngle() async {
    if (!_cameraReady || _isAtMaxShots || _isFrameBusy) return;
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
      _tracker.recordManualShot(lumaGrid, _now());

      MultiCropEmbeddings? multiEmb;
      if (_embeddingReady) {
        try {
          multiEmb = await _embeddingService.extractImageMultiCropEmbeddings(
            jpeg,
            windowCropFraction:
                ObjectEmbeddingService.referenceWindowInSavedCrop,
          );
        } catch (_) {}
      }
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
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.tr.scanCaptureFailed)));
      }
    } finally {
      _isFrameBusy = false;
    }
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

    final shot = _CapturedAngleShot(
      jpegBytes: jpegBytes,
      base64Data: base64Encode(jpegBytes),
      lumaGrid: lumaGrid,
      windowEmbedding: windowEmbedding,
      centerEmbedding: centerEmbedding,
      spatialEmbedding: spatialEmbedding,
      lensDirection: _cameraService.currentLensDirection?.name,
    );

    setState(() {
      _shots.add(shot);
      _moveProgress = 0.0;
      _selectedReviewIndex = 0;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_stripScrollController.hasClients) {
        _stripScrollController.animateTo(
          _stripScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });

    if (_isAtMaxShots) {
      await _enterReview();
    }
  }

  Future<void> _enterReview() async {
    await _stopAutoScan();
    if (!mounted || _shots.isEmpty) return;
    setState(() {
      _inReview = true;
      _selectedReviewIndex = _selectedReviewIndex.clamp(0, _shots.length - 1);
    });
  }

  Future<void> _resumeAddingAngles() async {
    if (_isAtMaxShots) return;
    setState(() => _inReview = false);
    await _startAutoScan();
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
        } catch (_) {}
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
          } catch (_) {}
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
          } catch (_) {}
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
      _selectedReviewIndex = _shots.isEmpty
          ? 0
          : index.clamp(0, _shots.length - 1);
    });
    _tracker.syncCapturedGrids([for (final s in _shots) s.lumaGrid]);
    if (!_hasMinShots && _cameraReady) {
      setState(() => _inReview = false);
      await _startAutoScan();
    }
  }

  String _guidanceMessage(AppLocalizations l10n) {
    if (!_isAutoCapturing) return l10n.scanMultiAngleHintStart;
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

  String _coverageLabel(AppLocalizations l10n) {
    final count = _shots.length;
    if (count < _effectiveMinShots) {
      return l10n.scanAngleCoverageMin(count, _effectiveMinShots);
    }
    if (count >= _effectiveMaxShots) {
      return l10n.scanAngleCoverageMax(count);
    }
    if (count >= (_effectiveMaxShots * 0.65).round()) {
      return l10n.scanAngleCoverageGreat(count);
    }
    return l10n.scanAngleCoverageGood(count);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    const canvasColor = Color(0xFF09090B);

    return AppDarkScope(
      child: MaxWidth(
        maxWidth: 720,
        child: Scaffold(
          backgroundColor: canvasColor,
          appBar: AppBar(
            backgroundColor: canvasColor,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                Text(l10n.scanChallengeTitle),
                if (_cameraReady)
                  ShadBadge.secondary(
                    child: Text('${_shots.length}/$_effectiveMaxShots'),
                  ),
                if (_shots.isNotEmpty && widget.targetShots == null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _hasMinShots
                          ? const Color(0xFF22C55E).withValues(alpha: 0.18)
                          : Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _coverageLabel(l10n),
                      style: TextStyle(
                        color: _hasMinShots
                            ? const Color(0xFF86EFAC)
                            : Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              if (_cameraReady &&
                  _cameraService.hasMultipleCameras &&
                  !_inReview)
                Tooltip(
                  message: l10n.cameraSwitch,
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
                Expanded(
                  child: ShadButton.outline(
                    enabled: !_isFinalizing,
                    onPressed: _resetShots,
                    leading: const Icon(LucideIcons.rotateCcw, size: 15),
                    child: Text(l10n.scanRetakeAll),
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
                  return SizedBox(
                    width: 50,
                    child: i < _shots.length
                        ? ClipRRect(
                            borderRadius: theme.radius,
                            child: Image.memory(
                              _shots[i].jpegBytes,
                              key: ValueKey(
                                'strip_${i}_${_shots[i].base64Data.hashCode}',
                              ),
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            ),
                          )
                        : Container(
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
          if (!_isAutoCapturing)
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: ShadButton(
                    enabled: _cameraReady,
                    onPressed: _startAutoScan,
                    leading: const Icon(LucideIcons.scanEye, size: 16),
                    child: Text(l10n.scanMultiAngleStart),
                  ),
                ),
                if (_hasMinShots)
                  ShadButton.outline(
                    onPressed: _enterReview,
                    child: Text(l10n.scanDoneAction(_shots.length)),
                  ),
              ],
            )
          else
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: _captureManualAngle,
                    leading: const Icon(LucideIcons.camera, size: 15),
                    child: Text(l10n.scanCaptureManual),
                  ),
                ),
                if (_hasMinShots)
                  Expanded(
                    child: ShadButton(
                      size: ShadButtonSize.sm,
                      onPressed: _enterReview,
                      leading: const Icon(LucideIcons.check, size: 15),
                      child: Text(l10n.scanDoneAction(_shots.length)),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
