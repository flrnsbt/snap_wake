import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/repositories/challenge_attempt_store.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/challenge_pin_dialog.dart';
import 'package:ai_alarm/features/alarm/presentation/widgets/scan_overlay_frame.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/widgets/camera_preview_frame.dart';
import 'package:camera/camera.dart'
    show CameraImage, CameraLensDirection, ImageFormatGroup;
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, debugPrint, defaultTargetPlatform;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadIconButton, ShadTooltip;

/// Live hands-free verification screen for an [AlarmScanChallenge].
///
/// Continuously inspects live camera frames using DINOv2 multi-token embeddings
/// (CLS + inner foreground center + 3x3 shift-tolerant spatial grid) against
/// the object's registered multi-angle and virtual lighting/tilt bank, popping
/// with `true` automatically once the object matches.
class ScanVerificationScreen extends StatefulWidget {
  const ScanVerificationScreen({
    super.key,
    required this.challenge,
    this.cameraService,
    this.embeddingService,
    this.matchThreshold = 0.72,
    this.minCenterFloor = 0.48,
    this.minSpatialFloor = 0.48,
    this.requiredConsecutiveMatches = 2,
    this.now,
    this.blockDismiss = false,
    this.onCancel,
    this.alarmId,
    this.attemptStore,
  });

  static const Duration _frameThrottle = Duration(milliseconds: 300);

  final AlarmScanChallenge challenge;
  final CameraService? cameraService;
  final ObjectEmbeddingService? embeddingService;

  final double matchThreshold;
  final double minCenterFloor;
  final double minSpatialFloor;
  final int requiredConsecutiveMatches;
  final DateTime Function()? now;

  /// When true (alarm ringing flow), back navigation and the swipe-back
  /// gesture are blocked until the object verifies or the camera fails —
  /// the user must not be able to abandon an active alarm challenge.
  final bool blockDismiss;

  /// Called after the user verifies their safety PIN to cancel the alarm.
  /// When null, the emergency cancel button is hidden (e.g. test mode).
  final Future<void> Function()? onCancel;

  /// Alarm this challenge belongs to; together with [attemptStore] it gates
  /// the cancel button behind accumulated scan screen time. Both are null in
  /// test mode.
  final String? alarmId;
  final ChallengeAttemptStore? attemptStore;

  @override
  State<ScanVerificationScreen> createState() => _ScanVerificationScreenState();
}

class _ScanVerificationScreenState extends State<ScanVerificationScreen> {
  late final CameraService _cameraService;
  late final ObjectEmbeddingService _embeddingService;
  late final bool _ownsCamera;
  late final bool _ownsEmbedding;

  Uint8List? _thumbnailBytes;
  List<List<double>> _windowEmbeddings = const [];
  List<List<double>> _centerEmbeddings = const [];
  List<List<double>> _spatialEmbeddings = const [];
  List<List<double>> _augmentedEmbeddings = const [];
  bool _cameraReady = false;
  bool _embeddingReady = false;
  bool _isFrameBusy = false;
  bool _isDarkFrame = false;
  bool _verified = false;
  bool _cancelled = false;
  double _similarity = 0.0;
  int _consecutiveMatches = 0;
  String? _error;
  DateTime _lastFrameAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pollTimer;
  Timer? _popTimer;
  Timer? _meterTimer;
  int _scanSeconds = 0;

  bool get _showCancelButton =>
      widget.onCancel != null &&
      _scanSeconds >= ChallengeAttemptStore.scanCancelDelaySeconds;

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
    _cameraService = widget.cameraService ?? CameraService();
    _embeddingService = widget.embeddingService ?? ObjectEmbeddingService();

    final primaryB64 = widget.challenge.primaryReferenceImageBase64;
    if (primaryB64.isNotEmpty) {
      try {
        _thumbnailBytes = base64Decode(primaryB64);
      } catch (e) {
        debugPrint('Failed to decode reference thumbnail: $e');
      }
    }

    final store = widget.attemptStore;
    final alarmId = widget.alarmId;
    _scanSeconds = store != null && alarmId != null
        ? store.scanSeconds(alarmId)
        : 0;
    if (store != null && alarmId != null) {
      _meterTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        _recordScanSecond();
      });
    }

    _initialize();
  }

  /// Accumulates one second of scan screen time per tick and persists the
  /// running total so the cancel gate survives app restarts.
  Future<void> _recordScanSecond() async {
    final store = widget.attemptStore;
    final alarmId = widget.alarmId;
    if (store == null || alarmId == null || !mounted) return;
    final total = await store.recordScanSecond(alarmId);
    if (!mounted) return;
    setState(() => _scanSeconds = total);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _popTimer?.cancel();
    _meterTimer?.cancel();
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
    } catch (e) {
      debugPrint('Camera init failed: $e');
      if (mounted) setState(() => _error = 'camera_init_failed');
      return;
    }

    try {
      await _embeddingService.initialize();
      final (windows, centers, spatials, augmented) =
          await _resolveReferenceBanks();
      if (!mounted) return;
      setState(() {
        _windowEmbeddings = windows;
        _centerEmbeddings = centers;
        _spatialEmbeddings = spatials;
        _augmentedEmbeddings = augmented;
        _embeddingReady = windows.isNotEmpty || augmented.isNotEmpty;
      });
      if (_embeddingReady) {
        await _startLiveVerification();
      }
    } catch (e) {
      debugPrint('Embedding init failed: $e');
      if (mounted) setState(() => _embeddingReady = false);
    }
  }

  Future<
    (
      List<List<double>>,
      List<List<double>>,
      List<List<double>>,
      List<List<double>>,
    )
  >
  _resolveReferenceBanks() async {
    final storedWin = widget.challenge.referenceEmbeddings;
    final matchesCurrentDim =
        storedWin.isNotEmpty &&
        storedWin.first.length == ObjectEmbeddingService.embeddingSize;

    if (matchesCurrentDim) {
      final compatibleAug = [
        for (final a in widget.challenge.augmentedEmbeddings)
          if (a.length == ObjectEmbeddingService.embeddingSize) a,
      ];
      return (
        storedWin,
        widget.challenge.centerEmbeddings,
        widget.challenge.spatialEmbeddings,
        compatibleAug,
      );
    }

    // Recompute DINOv2 multi-token embeddings from saved JPEGs for legacy
    // challenges (e.g. 576-dim MobileNetV3 challenges saved previously).
    final windows = <List<double>>[];
    final centers = <List<double>>[];
    final spatials = <List<double>>[];
    for (final b64 in widget.challenge.effectiveReferenceImagesBase64) {
      try {
        final bytes = base64Decode(b64);
        final multi = await _embeddingService.extractImageMultiCropEmbeddings(
          bytes,
          windowCropFraction: ObjectEmbeddingService.referenceWindowInSavedCrop,
        );
        windows.add(multi.window);
        centers.add(multi.center);
        if (multi.spatialGrid.isNotEmpty) {
          spatials.add(multi.spatialGrid);
        }
      } catch (e) {
        debugPrint('Failed to embed reference image: $e');
      }
    }
    return (windows, centers, spatials, const <List<double>>[]);
  }

  Future<void> _startLiveVerification() async {
    if (!mounted || _verified || !_embeddingReady) return;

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
    } catch (e) {
      debugPrint('Failed to stop image stream: $e');
    }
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

    final snapshot = CameraFrameSnapshot.fromCameraImage(
      image,
      rotationDegrees: rotation,
    );

    unawaited(
      _evaluateSnapshot(snapshot).whenComplete(() {
        _isFrameBusy = false;
      }),
    );
  }

  Future<void> _evaluateSnapshot(CameraFrameSnapshot snapshot) async {
    if (snapshot.resolvedFormat == ImageFormatGroup.unknown) return;

    final lumaGrid = snapshot.toLumaGrid(
      gridSize: 24,
      cropFraction: ObjectEmbeddingService.liveWindowCropFraction,
    );
    final quality = analyzeLumaGrid(lumaGrid, gridSize: 24);
    if (quality.isTooDark) {
      if (!mounted || _verified) return;
      setState(() {
        _isDarkFrame = true;
        _similarity = 0.0;
        _consecutiveMatches = 0;
      });
      return;
    }

    final liveEmb = await _embeddingService.extractSnapshotMultiCropEmbeddings(
      snapshot,
      includeNormalized: quality.isDim || quality.contrastSpread < 95,
    );
    if (!mounted || _verified) return;

    final match = ObjectEmbeddingService.scoreMatch(
      live: liveEmb,
      windowBank: _windowEmbeddings,
      centerBank: _centerEmbeddings,
      spatialBank: _spatialEmbeddings,
      augmentedBank: _augmentedEmbeddings,
      minCenterFloor: widget.minCenterFloor,
      minSpatialFloor: widget.minSpatialFloor,
    );
    _handleMatchScore(match.score, isDark: false);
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

      final lumaGrid = imageBytesToLumaGrid(
        bytes,
        gridSize: 24,
        cropFraction: ObjectEmbeddingService.liveWindowCropFraction,
      );
      final quality = analyzeLumaGrid(lumaGrid, gridSize: 24);
      if (quality.isTooDark) {
        if (mounted && !_verified) {
          setState(() {
            _isDarkFrame = true;
            _similarity = 0.0;
            _consecutiveMatches = 0;
          });
        }
        return;
      }

      final liveEmb = await _embeddingService.extractImageMultiCropEmbeddings(
        bytes,
        includeNormalized: quality.isDim || quality.contrastSpread < 95,
      );
      if (!mounted || _verified) return;

      final match = ObjectEmbeddingService.scoreMatch(
        live: liveEmb,
        windowBank: _windowEmbeddings,
        centerBank: _centerEmbeddings,
        spatialBank: _spatialEmbeddings,
        augmentedBank: _augmentedEmbeddings,
        minCenterFloor: widget.minCenterFloor,
        minSpatialFloor: widget.minSpatialFloor,
      );
      _handleMatchScore(match.score, isDark: false);
    } catch (_) {
    } finally {
      _isFrameBusy = false;
    }
  }

  Future<void> _requestCancel() async {
    final verified = await showChallengePinEntryDialog(context);
    if (!verified || !mounted) return;
    setState(() => _cancelled = true);
    await _stopLiveVerification();
    if (!mounted) return;
    Navigator.of(context).pop(false);
    await widget.onCancel?.call();
  }

  void _handleMatchScore(double score, {required bool isDark}) {
    if (!mounted || _verified) return;

    final matchedFrame = score >= widget.matchThreshold;
    final nextConsecutive = matchedFrame ? _consecutiveMatches + 1 : 0;
    final achieved = nextConsecutive >= widget.requiredConsecutiveMatches;

    setState(() {
      _isDarkFrame = isDark;
      _similarity = score;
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
          canPop:
              !widget.blockDismiss || _verified || _error != null || _cancelled,
          child: ShadScaffold(
            backgroundColor: canvasColor,
            appBar: ShadAppBar(
              title: l10n.scanVerifyTitle,
              backgroundColor: canvasColor,
              foregroundColor: Colors.white,
              actions: [
                if (_cameraReady &&
                    _cameraService.hasMultipleCameras &&
                    !_verified)
                  ShadTooltip(
                    builder: (_) => Text(l10n.cameraSwitch),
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
          isDarkFrame: _isDarkFrame,
          almostThere:
              !_verified && (_consecutiveMatches > 0 || _matchProgress >= 0.65),
          matchProgress: _matchProgress,
        ),
        if (_showCancelButton && !_verified)
          TextButton.icon(
            onPressed: _requestCancel,
            icon: const Icon(LucideIcons.lifeBuoy, size: 16),
            label: Text(l10n.challengeCancelAlarm),
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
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
              child: GestureDetector(
                onTap: () {
                  const blurSigma = 10.0;
                  showGeneralDialog(
                    barrierDismissible: true,
                    barrierLabel: 'image-dialog-barrier',
                    context: context,
                    pageBuilder: ((context, animation, secondaryAnimation) {
                      return AnimatedBuilder(
                        animation: animation,
                        builder: (context, _) {
                          final sigma =
                              blurSigma *
                              Curves.easeOut.transform(animation.value);
                          final opacity = Curves.easeOut.transform(
                            animation.value,
                          );
                          if (sigma <= 0.01) {
                            return const SizedBox.shrink();
                          }
                          return ClipRect(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(
                                sigmaX: sigma,
                                sigmaY: sigma,
                              ),
                              child: Opacity(
                                opacity: opacity,
                                child: Dialog(
                                  clipBehavior: Clip.hardEdge,
                                  child: Stack(
                                    children: [
                                      Image.memory(
                                        thumbnailBytes!,
                                        width: 512,
                                        fit: BoxFit.cover,
                                      ),
                                      Positioned(
                                        top: 12,
                                        right: 12,
                                        child: ShadIconButton.ghost(
                                          onPressed: () {
                                            Navigator.pop(context);
                                          },
                                          icon: const Icon(LucideIcons.x),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    }),
                  );
                },
                child: Image.memory(
                  thumbnailBytes!,
                  width: 36,
                  height: 36,
                  fit: BoxFit.cover,
                ),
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
    required this.isDarkFrame,
    required this.almostThere,
    required this.matchProgress,
  });

  final bool verified;
  final bool embeddingReady;
  final bool isDarkFrame;
  final bool almostThere;
  final double matchProgress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final statusText = !embeddingReady
        ? l10n.scanVerifyEmbeddingUnavailable
        : verified
        ? l10n.scanVerifyMatched
        : isDarkFrame
        ? l10n.scanVerifyDarkHint
        : almostThere
        ? l10n.scanVerifyAlmostThere
        : l10n.scanVerifyPositionHint;

    final barColor = verified
        ? const Color(0xFF22C55E)
        : isDarkFrame
        ? const Color(0xFFFBBF24)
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
                verified
                    ? LucideIcons.circleCheck
                    : isDarkFrame
                    ? LucideIcons.sun
                    : LucideIcons.scanEye,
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
