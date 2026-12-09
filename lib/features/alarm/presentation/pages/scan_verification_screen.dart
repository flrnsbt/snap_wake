import 'dart:async';
import 'dart:convert';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/presentation/widgets/scan_overlay_frame.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/widgets/camera_preview_frame.dart';
import 'package:camera/camera.dart' show CameraImage, CameraLensDirection;
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, defaultTargetPlatform;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadIconButton;

/// Live hands-free verification screen for an [AlarmScanChallenge].
///
/// Continuously inspects live camera frames against the registered multi-angle
/// embeddings and pops with `true` automatically once the object matches.
class ScanVerificationScreen extends StatefulWidget {
  const ScanVerificationScreen({
    super.key,
    required this.challenge,
    this.cameraService,
    this.embeddingService,
    this.classifierService,
    this.matchThreshold = 0.70,
    this.requiredConsecutiveMatches = 2,
    this.now,
    this.blockDismiss = false,
  });

  static const Duration _frameThrottle = Duration(milliseconds: 320);

  /// Similarity at or above this verifies on embedding evidence alone.
  /// Whole-image embeddings are dominated by the surrounding scene, so
  /// mid-range scores are only trusted when the classifier agrees with the
  /// label recorded at capture time.
  static const double strictSimilarity = 0.90;

  final AlarmScanChallenge challenge;
  final CameraService? cameraService;
  final ObjectEmbeddingService? embeddingService;
  final ImageClassifierService? classifierService;
  final double matchThreshold;
  final int requiredConsecutiveMatches;
  final DateTime Function()? now;

  /// When true (alarm ringing flow), back navigation and the swipe-back
  /// gesture are blocked until the object verifies or the camera fails —
  /// the user must not be able to abandon an active alarm challenge.
  final bool blockDismiss;

  @override
  State<ScanVerificationScreen> createState() => _ScanVerificationScreenState();
}

class _ScanVerificationScreenState extends State<ScanVerificationScreen> {
  late final CameraService _cameraService;
  late final ObjectEmbeddingService _embeddingService;
  late final ImageClassifierService? _classifierService;
  late final bool _ownsCamera;
  late final bool _ownsEmbedding;
  late final bool _ownsClassifier;
  bool _classifierReady = false;
  Set<String> _liveLabels = const {};

  Uint8List? _thumbnailBytes;
  List<List<double>> _referenceEmbeddings = const [];
  bool _cameraReady = false;
  bool _embeddingReady = false;
  bool _isFrameBusy = false;
  bool _verified = false;
  double _similarity = 0.0;
  int _consecutiveMatches = 0;
  String? _error;
  DateTime _lastFrameAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pollTimer;
  Timer? _popTimer;

  double get _matchProgress {
    const floor = 0.30;
    final span = (widget.matchThreshold - floor).clamp(0.1, 1.0);
    return ((_similarity - floor) / span).clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _ownsCamera = widget.cameraService == null;
    _ownsEmbedding = widget.embeddingService == null;
    _ownsClassifier = widget.classifierService == null;
    _cameraService = widget.cameraService ?? CameraService();
    _embeddingService = widget.embeddingService ?? ObjectEmbeddingService();
    final needsClassifier =
        widget.classifierService != null ||
        (widget.challenge.detectedLabel ?? '').trim().isNotEmpty;
    _classifierService =
        widget.classifierService ??
        (needsClassifier ? ImageClassifierService() : null);

    final primaryB64 = widget.challenge.primaryReferenceImageBase64;
    if (primaryB64.isNotEmpty) {
      try {
        _thumbnailBytes = base64Decode(primaryB64);
      } catch (_) {}
    }

    _initialize();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _popTimer?.cancel();
    if (_ownsCamera) {
      _cameraService.dispose();
    } else {
      _cameraService.stopImageStream();
    }
    if (_ownsEmbedding) {
      _embeddingService.dispose();
    }
    if (_ownsClassifier) {
      _classifierService?.dispose();
    }
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      final preferredLens = switch (widget.challenge.cameraLens) {
        'front' => CameraLensDirection.front,
        'back' => CameraLensDirection.back,
        _ => null,
      };
      await _cameraService.initialize(preferredLens: preferredLens);
      if (!mounted) return;
      setState(() {
        _cameraReady = true;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'camera_init_failed');
      return;
    }

    try {
      await _embeddingService.initialize();
      final embeddings = await _resolveReferenceEmbeddings();
      if (!mounted) return;
      setState(() {
        _referenceEmbeddings = embeddings;
        _embeddingReady = embeddings.isNotEmpty;
      });
      if (_embeddingReady) {
        await _startClassifier();
        await _startLiveVerification();
      }
    } catch (_) {
      if (mounted) setState(() => _embeddingReady = false);
    }
  }

  Future<void> _startClassifier() async {
    final classifier = _classifierService;
    if (classifier == null || _classifierReady) return;
    try {
      await classifier.initialize();
      if (mounted) setState(() => _classifierReady = true);
    } catch (_) {}
  }

  Future<List<List<double>>> _resolveReferenceEmbeddings() async {
    if (widget.challenge.referenceEmbeddings.isNotEmpty) {
      return widget.challenge.referenceEmbeddings;
    }

    final computed = <List<double>>[];
    for (final b64 in widget.challenge.effectiveReferenceImagesBase64) {
      try {
        final bytes = base64Decode(b64);
        final emb = await _embeddingService.extractEmbedding(bytes);
        computed.add(emb);
      } catch (_) {}
    }
    return computed;
  }

  Future<void> _startLiveVerification() async {
    if (!mounted || _verified || !_embeddingReady) return;

    if (_cameraService.supportsImageStreaming) {
      try {
        await _cameraService.startImageStream(_onStreamFrame);
        return;
      } catch (_) {}
    }

    if (_cameraService.isInitialized) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(
        const Duration(milliseconds: 550),
        (_) => _pollFrame(),
      );
    }
  }

  Future<void> _stopLiveVerification() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    try {
      await _cameraService.stopImageStream();
    } catch (_) {}
  }

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  void _onStreamFrame(CameraImage image) {
    if (!mounted || _verified || !_embeddingReady || _isFrameBusy) return;
    final now = _now();
    if (now.difference(_lastFrameAt) < ScanVerificationScreen._frameThrottle) {
      return;
    }
    _lastFrameAt = now;
    _isFrameBusy = true;

    final rotation =
        defaultTargetPlatform == TargetPlatform.android &&
            image.width > image.height
        ? _cameraService.sensorOrientation
        : 0;

    unawaited(
      Future.wait<Object?>([
            _embeddingService
                .maxSimilarityForCameraImage(
                  image,
                  _referenceEmbeddings,
                  rotationDegrees: rotation,
                )
                .then<Object?>((value) => value)
                .catchError((_) => null),
            _classifyCameraFrame(image, rotation),
          ])
          .then((results) {
            final similarity = results[0];
            if (similarity is! double || !mounted) return;
            _liveLabels = results[1] as Set<String>;
            _handleSimilarity(similarity);
          })
          .whenComplete(() {
            _isFrameBusy = false;
          }),
    );
  }

  Future<Set<String>> _classifyCameraFrame(CameraImage image, int rotation) {
    final classifier = _classifierService;
    if (classifier == null || !_classifierReady) {
      return Future.value(const <String>{});
    }
    return classifier
        .classifyCameraImage(image, topK: 5, rotationDegrees: rotation)
        .then((results) => _labelsOf(results))
        .catchError((_) => const <String>{});
  }

  Future<Set<String>> _classifyPhoto(Uint8List bytes) {
    final classifier = _classifierService;
    if (classifier == null || !_classifierReady) {
      return Future.value(const <String>{});
    }
    return classifier
        .classify(bytes, topK: 5)
        .then((results) => _labelsOf(results))
        .catchError((_) => const <String>{});
  }

  static Set<String> _labelsOf(List<ClassificationResult> results) {
    return {for (final result in results) result.label.toLowerCase()};
  }

  Future<void> _pollFrame() async {
    if (!mounted ||
        _verified ||
        !_embeddingReady ||
        _isFrameBusy ||
        !_cameraService.isInitialized) {
      return;
    }
    _isFrameBusy = true;
    try {
      final bytes = await _cameraService.capturePhoto();
      if (!mounted || _verified) return;
      final results = await Future.wait<Object>([
        _embeddingService.maxSimilarity(bytes, _referenceEmbeddings),
        _classifyPhoto(bytes),
      ]);
      if (!mounted || _verified) return;
      _liveLabels = results[1] as Set<String>;
      _handleSimilarity(results[0] as double);
    } catch (_) {
    } finally {
      _isFrameBusy = false;
    }
  }

  /// A frame counts as a match when the embedding similarity is very high,
  /// or when it clears [ScanVerificationScreen.matchThreshold] AND the live
  /// classifier top-k contains the label recorded at capture time. The
  /// classifier gate is what rejects different objects held in front of a
  /// similar background, which whole-image embeddings cannot distinguish.
  bool _frameMatches(double similarity) {
    if (similarity >= ScanVerificationScreen.strictSimilarity) return true;
    if (similarity < widget.matchThreshold) return false;
    final label = widget.challenge.detectedLabel?.trim().toLowerCase();
    if (label == null || label.isEmpty) return false;
    return _liveLabels.contains(label);
  }

  void _handleSimilarity(double similarity) {
    if (!mounted || _verified) return;

    final matchedFrame = _frameMatches(similarity);
    final nextConsecutive = matchedFrame ? _consecutiveMatches + 1 : 0;
    final achieved = nextConsecutive >= widget.requiredConsecutiveMatches;

    setState(() {
      _similarity = similarity;
      _consecutiveMatches = nextConsecutive;
      _verified = achieved;
    });

    if (achieved) {
      HapticFeedback.mediumImpact();
      unawaited(_stopLiveVerification());
      _popTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    const canvasColor = Color(0xFF09090B);

    return AppDarkScope(
      child: MaxWidth(
        maxWidth: 720,
        child: PopScope(
          canPop: !widget.blockDismiss || _verified || _error != null,
          child: Scaffold(
            backgroundColor: canvasColor,
            appBar: AppBar(
              backgroundColor: canvasColor,
              foregroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              title: Text(l10n.scanVerifyTitle),
              actions: [
                if (_cameraReady &&
                    _cameraService.hasMultipleCameras &&
                    !_verified)
                  Tooltip(
                    message: l10n.cameraSwitch,
                    child: ShadIconButton.ghost(
                      foregroundColor: Colors.white,
                      icon: const Icon(LucideIcons.switchCamera, size: 19),
                      onPressed: () async {
                        await _stopLiveVerification();
                        await _cameraService.switchCamera();
                        if (mounted) {
                          setState(() {});
                          await _startLiveVerification();
                        }
                      },
                    ),
                  ),
              ],
            ),
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _buildBody(l10n),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            const Icon(LucideIcons.cameraOff, size: 32, color: Colors.white70),
            Text(
              l10n.scanCameraUnavailable,
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            ShadButton.outline(onPressed: _initialize, child: Text(l10n.retry)),
          ],
        ),
      );
    }

    if (!_cameraReady) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    final displayName = widget.challenge.name.isNotEmpty
        ? widget.challenge.name
        : widget.challenge.detectedLabel ?? l10n.challengeScanObject;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CameraPreviewFrame(controller: _cameraService.controller),
                ScanOverlayFrame(
                  isScanning: _embeddingReady && !_verified,
                  verified: _verified,
                  matchProgress: _matchProgress,
                  topBanner: _TargetHeaderPill(
                    thumbnailBytes: _thumbnailBytes,
                    label: l10n.scanVerifyLookingFor(displayName),
                    matchPercent: (_matchProgress * 100).round(),
                    verified: _verified,
                  ),
                ),
              ],
            ),
          ),
        ),
        _VerificationStatusCard(
          verified: _verified,
          embeddingReady: _embeddingReady,
          almostThere:
              !_verified && (_consecutiveMatches > 0 || _matchProgress >= 0.65),
          matchProgress: _matchProgress,
        ),
      ],
    );
  }
}

class _TargetHeaderPill extends StatelessWidget {
  const _TargetHeaderPill({
    required this.thumbnailBytes,
    required this.label,
    required this.matchPercent,
    required this.verified,
  });

  final Uint8List? thumbnailBytes;
  final String label;
  final int matchPercent;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        spacing: 10,
        children: [
          if (thumbnailBytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                thumbnailBytes!,
                width: 36,
                height: 36,
                fit: BoxFit.cover,
              ),
            )
          else
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                LucideIcons.scanLine,
                size: 18,
                color: Colors.white70,
              ),
            ),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: verified
                  ? const Color(0xFF22C55E).withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$matchPercent%',
              style: TextStyle(
                color: verified ? const Color(0xFF86EFAC) : Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VerificationStatusCard extends StatelessWidget {
  const _VerificationStatusCard({
    required this.verified,
    required this.embeddingReady,
    required this.almostThere,
    required this.matchProgress,
  });

  final bool verified;
  final bool embeddingReady;
  final bool almostThere;
  final double matchProgress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final statusText = !embeddingReady
        ? l10n.scanVerifyEmbeddingUnavailable
        : verified
        ? l10n.scanVerifyMatched
        : almostThere
        ? l10n.scanVerifyAlmostThere
        : l10n.scanVerifyPositionHint;

    final barColor = verified
        ? const Color(0xFF22C55E)
        : almostThere
        ? const Color(0xFF34D399)
        : const Color(0xFF38BDF8);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.76),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: verified
              ? const Color(0xFF22C55E).withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(
                verified ? LucideIcons.circleCheck : LucideIcons.scanEye,
                size: 18,
                color: barColor,
              ),
              Expanded(
                child: Text(
                  statusText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (embeddingReady)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 6,
                color: Colors.white.withValues(alpha: 0.14),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  widthFactor: verified ? 1.0 : matchProgress,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
