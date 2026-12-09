import 'dart:async';
import 'dart:convert';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';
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
    required this.embedding,
    this.lensDirection,
  });

  final Uint8List jpegBytes;
  final String base64Data;
  final List<double>? embedding;
  final String? lensDirection;
}

/// Captures multiple angles of a real-world object smoothly, advancing only
/// when the expected directional motion and distinct angle are detected.
///
/// Push this screen and await the result:
/// ```dart
/// final challenge = await Navigator.of(context).push<AlarmScanChallenge>(
///   MaterialPageRoute(builder: (_) => const ScanReferenceCaptureScreen()),
/// );
/// ```
class ScanReferenceCaptureScreen extends StatefulWidget {
  const ScanReferenceCaptureScreen({
    super.key,
    this.cameraService,
    this.embeddingService,
    this.classifierService,
    this.tracker,
    this.targetShots = 4,
    this.now,
  });

  static const int _referenceMaxDimension = 640;
  static const int _jpegQuality = 90;
  static const Duration _frameThrottle = Duration(milliseconds: 280);

  final CameraService? cameraService;
  final ObjectEmbeddingService? embeddingService;
  final ImageClassifierService? classifierService;
  final MultiAngleTracker? tracker;
  final int targetShots;
  final DateTime Function()? now;

  @override
  State<ScanReferenceCaptureScreen> createState() =>
      _ScanReferenceCaptureScreenState();
}

class _ScanReferenceCaptureScreenState
    extends State<ScanReferenceCaptureScreen> {
  late final CameraService _cameraService;
  late final ObjectEmbeddingService _embeddingService;
  late final ImageClassifierService _classifier;
  late final MultiAngleTracker _tracker;
  late final bool _ownsCamera;
  late final bool _ownsEmbedding;
  late final bool _ownsClassifier;

  final TextEditingController _nameController = TextEditingController();
  final List<_CapturedAngleShot> _shots = [];

  bool _cameraReady = false;
  bool _embeddingReady = false;
  bool _isAutoCapturing = false;
  bool _isFrameBusy = false;
  bool _isClassifying = false;
  double _moveProgress = 0.0;
  AngleGuidance _guidance = AngleGuidance.holdSteady;
  int _selectedReviewIndex = 0;
  String? _detectedLabel;
  String? _error;
  bool _recognitionUncertain = false;
  DateTime _lastFrameAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pollTimer;

  bool get _isComplete => _shots.length >= widget.targetShots;

  @override
  void initState() {
    super.initState();
    _ownsCamera = widget.cameraService == null;
    _ownsEmbedding = widget.embeddingService == null;
    _ownsClassifier = widget.classifierService == null;
    _cameraService = widget.cameraService ?? CameraService();
    _embeddingService = widget.embeddingService ?? ObjectEmbeddingService();
    _classifier = widget.classifierService ?? ImageClassifierService();
    _tracker = widget.tracker ?? MultiAngleTracker();

    _initializeServices();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _nameController.dispose();
    if (_ownsCamera) {
      _cameraService.dispose();
    } else {
      _cameraService.stopImageStream();
    }
    if (_ownsEmbedding) {
      _embeddingService.dispose();
    }
    if (_ownsClassifier) {
      _classifier.dispose();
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

    _classifier.initialize().catchError((_) {});
  }

  Future<void> _startAutoScan() async {
    if (!_cameraReady || _isAutoCapturing || _isComplete) return;
    setState(() {
      _isAutoCapturing = true;
      _moveProgress = 0.0;
      _guidance = _shots.isEmpty
          ? AngleGuidance.holdSteady
          : AngleGuidance.moveLeft;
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
    if (!mounted || !_isAutoCapturing || _isComplete || _isFrameBusy) return;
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

    final lumaGrid = snapshot.toLumaGrid(gridSize: _tracker.gridSize);

    List<double>? embedding;
    if (_embeddingReady) {
      try {
        embedding = await _embeddingService.extractSnapshotEmbedding(snapshot);
      } catch (_) {}
    }

    if (!mounted || !_isAutoCapturing || _isComplete) return;

    final existingEmbeddings = [
      for (final shot in _shots)
        if (shot.embedding != null) shot.embedding!,
    ];

    final evaluation = _tracker.evaluate(
      shotIndex: _shots.length,
      lumaGrid: lumaGrid,
      now: now,
      embedding: embedding,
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
    );
    await _recordShot(jpeg, embedding);
  }

  Future<void> _pollCaptureFrame() async {
    if (!mounted ||
        !_isAutoCapturing ||
        _isComplete ||
        _isFrameBusy ||
        !_cameraService.isInitialized) {
      return;
    }

    _isFrameBusy = true;
    try {
      final rawBytes = await _cameraService.capturePhoto();
      if (!mounted || !_isAutoCapturing || _isComplete) return;

      final lumaGrid = imageBytesToLumaGrid(
        rawBytes,
        gridSize: _tracker.gridSize,
      );

      List<double>? embedding;
      if (_embeddingReady) {
        try {
          embedding = await _embeddingService.extractEmbedding(rawBytes);
        } catch (_) {}
      }

      if (!mounted || !_isAutoCapturing || _isComplete) return;

      final existingEmbeddings = [
        for (final shot in _shots)
          if (shot.embedding != null) shot.embedding!,
      ];

      final evaluation = _tracker.evaluate(
        shotIndex: _shots.length,
        lumaGrid: lumaGrid,
        now: _now(),
        embedding: embedding,
        existingEmbeddings: existingEmbeddings,
      );

      if (!evaluation.shouldCapture) {
        setState(() {
          _moveProgress = evaluation.moveProgress;
          _guidance = evaluation.guidance;
        });
        return;
      }

      final jpeg = encodeReferenceJpeg(
        rawBytes,
        maxDimension: ScanReferenceCaptureScreen._referenceMaxDimension,
        quality: ScanReferenceCaptureScreen._jpegQuality,
      );
      await _recordShot(jpeg, embedding);
    } catch (_) {
    } finally {
      _isFrameBusy = false;
    }
  }

  Future<void> _captureManualAngle() async {
    if (!_cameraReady || _isComplete || _isFrameBusy) return;
    _isFrameBusy = true;
    try {
      await _stopAutoScan();
      final rawBytes = await _cameraService.capturePhoto();
      if (!mounted) return;
      final jpeg = encodeReferenceJpeg(
        rawBytes,
        maxDimension: ScanReferenceCaptureScreen._referenceMaxDimension,
        quality: ScanReferenceCaptureScreen._jpegQuality,
      );
      final lumaGrid = imageBytesToLumaGrid(jpeg, gridSize: _tracker.gridSize);
      _tracker.recordManualShot(lumaGrid, _now());

      List<double>? embedding;
      if (_embeddingReady) {
        try {
          embedding = await _embeddingService.extractEmbedding(jpeg);
        } catch (_) {}
      }
      await _recordShot(jpeg, embedding);
      if (mounted && !_isComplete) {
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

  Future<void> _recordShot(Uint8List jpegBytes, List<double>? embedding) async {
    if (!mounted || _isComplete) return;
    HapticFeedback.lightImpact();

    final isFirst = _shots.isEmpty;
    final shot = _CapturedAngleShot(
      jpegBytes: jpegBytes,
      base64Data: base64Encode(jpegBytes),
      embedding: embedding,
      lensDirection: _cameraService.currentLensDirection?.name,
    );

    setState(() {
      _shots.add(shot);
      _moveProgress = 0.0;
      _selectedReviewIndex = 0;
    });

    if (isFirst) {
      unawaited(_suggestLabel(jpegBytes));
    }

    if (_isComplete) {
      await _stopAutoScan();
    }
  }

  Future<void> _suggestLabel(Uint8List bytes) async {
    if (!mounted) return;
    setState(() => _isClassifying = true);
    try {
      await _classifier.initialize();
      final results = await _classifier.classify(bytes, topK: 3);
      final best = results.isEmpty ? null : results.first;
      final label = best == null || best.confidence < 0.15 ? null : best.label;
      if (!mounted) return;
      setState(() {
        _detectedLabel = label;
        _recognitionUncertain = best == null || best.confidence < 0.15;
        _isClassifying = false;
        if (_nameController.text.trim().isEmpty && label != null) {
          _nameController.text = label;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isClassifying = false;
          _recognitionUncertain = true;
        });
      }
    }
  }

  Future<void> _resetShots() async {
    await _stopAutoScan();
    _tracker.reset();
    if (!mounted) return;
    _initializeServices();
    setState(() {
      _shots.clear();
      _detectedLabel = null;
      _recognitionUncertain = false;
      _isClassifying = false;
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

  void _confirm() {
    if (!_isComplete) return;
    final images = [for (final shot in _shots) shot.base64Data];
    final embeddings = [
      for (final shot in _shots)
        if (shot.embedding != null) shot.embedding!,
    ];
    final name = _nameController.text.trim();

    Navigator.of(context).pop(
      AlarmScanChallenge(
        id: AlarmChallenge.newId('scan'),
        name: name.isEmpty ? _detectedLabel ?? 'Scan object' : name,
        referenceImageBase64: images.first,
        referenceImagesBase64: images,
        referenceEmbeddings: embeddings.length == images.length
            ? embeddings
            : const [],
        detectedLabel: _detectedLabel,
        cameraLens: _dominantLens,
      ),
    );
  }

  /// Removes the shot at [index] during review so the user can discard a
  /// blurry or poorly framed capture, then resumes auto-capture for the
  /// remaining angles.
  Future<void> _removeShot(int index) async {
    if (index < 0 || index >= _shots.length) return;
    await _stopAutoScan();
    if (!mounted) return;
    setState(() {
      _shots.removeAt(index);
      _selectedReviewIndex = _shots.isEmpty
          ? 0
          : index.clamp(0, _shots.length - 1);
    });
    if (!_isComplete && _cameraReady) {
      await _startAutoScan();
    }
  }

  String _guidanceMessage(AppLocalizations l10n) {
    if (!_isAutoCapturing) return l10n.scanMultiAngleHintStart;
    return switch (_guidance) {
      AngleGuidance.darkFrame => l10n.scanGuidanceDarkFrame,
      AngleGuidance.holdSteady => l10n.scanGuidanceHoldSteady,
      AngleGuidance.moveHorizontally => l10n.scanGuidanceMoveHorizontally,
      AngleGuidance.moveVertically => l10n.scanGuidanceMoveVertically,
      AngleGuidance.angleTooSimilar => l10n.scanGuidanceAngleTooSimilar,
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
                    child: Text('${_shots.length}/${widget.targetShots}'),
                  ),
              ],
            ),
            actions: [
              if (_cameraReady &&
                  _cameraService.hasMultipleCameras &&
                  !_isComplete)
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

    if (_isComplete) {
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
                      key: ValueKey('main_${selectedShot.base64Data.hashCode}'),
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
                  height: 72,
                  child: Row(
                    spacing: 8,
                    children: [
                      for (var i = 0; i < _shots.length; i++)
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _selectedReviewIndex = i),
                            child: Container(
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
                                        width: 20,
                                        height: 20,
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
                                            fontSize: 11,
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
                                            width: 20,
                                            height: 20,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(
                                                alpha: 0.72,
                                              ),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              LucideIcons.x,
                                              size: 12,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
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
              verified: _isComplete,
              matchProgress: _moveProgress,
              completedSteps: _shots.length,
              totalSteps: widget.targetShots,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomPanel(AppLocalizations l10n) {
    final theme = ShadTheme.of(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF18181B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: _isComplete
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  l10n.scanMultiAngleHintComplete,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                ShadInput(
                  controller: _nameController,
                  placeholder: Text(
                    l10n.scanChallengeNameHint,
                    style: const TextStyle(color: Colors.white54),
                  ),
                  style: const TextStyle(color: Colors.white),
                ),
                if (_isClassifying)
                  Text(
                    l10n.scanClassifying,
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  )
                else if (_detectedLabel != null)
                  Text(
                    '${l10n.scanDetectedAs}: $_detectedLabel',
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  )
                else if (_recognitionUncertain)
                  Text(
                    l10n.scanRecognitionUncertain,
                    style: const TextStyle(
                      color: Color(0xFFFBBF24),
                      fontSize: 12,
                    ),
                  ),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: ShadButton.outline(
                        onPressed: _resetShots,
                        leading: const Icon(LucideIcons.rotateCcw, size: 15),
                        child: Text(l10n.scanRetakeAll),
                      ),
                    ),
                    Expanded(
                      child: ShadButton(
                        onPressed: _confirm,
                        leading: const Icon(LucideIcons.check, size: 15),
                        child: Text(l10n.scanUsePhoto),
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (_shots.isNotEmpty)
                  SizedBox(
                    height: 52,
                    child: Row(
                      spacing: 8,
                      children: [
                        for (var i = 0; i < widget.targetShots; i++)
                          Expanded(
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
                                        color: Colors.white.withValues(
                                          alpha: 0.16,
                                        ),
                                      ),
                                      color: Colors.white.withValues(
                                        alpha: 0.04,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.45,
                                        ),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                          ),
                      ],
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
                  ShadButton(
                    enabled: _cameraReady,
                    onPressed: _startAutoScan,
                    leading: const Icon(LucideIcons.scanEye, size: 16),
                    child: Text(l10n.scanMultiAngleStart),
                  )
                else
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: _captureManualAngle,
                    leading: const Icon(LucideIcons.camera, size: 15),
                    child: Text(l10n.scanCaptureManual),
                  ),
              ],
            ),
    );
  }
}
