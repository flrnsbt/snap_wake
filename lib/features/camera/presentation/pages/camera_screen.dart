import 'dart:typed_data';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/core/theme/app_theme.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/bloc/camera_cubit.dart';
import 'package:camera/camera.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadButtonSize, ShadIconButton, ShadTheme;

class CameraScreen extends StatelessWidget {
  const CameraScreen({
    super.key,
    this.cameraService,
    this.imageClassifierService,
  });
  final CameraService? cameraService;
  final ImageClassifierService? imageClassifierService;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CameraCubit(
        service: cameraService ?? CameraService(),
        imageClassifier: imageClassifierService ?? ImageClassifierService(),
      )..add(const CameraStarted()),
      child: const _CameraView(),
    );
  }
}

class _CameraView extends StatelessWidget {
  const _CameraView();

  static const _canvasColor = Color(0xFF09090B);

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return AppDarkScope(
      child: MaxWidth(
        child: Scaffold(
          backgroundColor: _canvasColor,
          appBar: AppBar(
            backgroundColor: _canvasColor,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: BlocBuilder<CameraCubit, CameraState>(
              buildWhen: (prev, curr) =>
                  (prev is CameraReady ? prev.isLive : null) !=
                      (curr is CameraReady ? curr.isLive : null) ||
                  (prev is CameraReady ? prev.classifierAvailable : null) !=
                      (curr is CameraReady ? curr.classifierAvailable : null),
              builder: (context, state) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 10,
                  children: [
                    Text(localizations.cameraTitle),
                    if (state is CameraReady && state.classifierAvailable)
                      _LiveStatusPill(isLive: state.isLive),
                  ],
                );
              },
            ),
            actions: [
              BlocBuilder<CameraCubit, CameraState>(
                builder: (context, state) {
                  if (state is! CameraReady) return const SizedBox.shrink();
                  final cubit = context.read<CameraCubit>();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.hasMultipleCameras)
                        Tooltip(
                          message: localizations.cameraSwitch,
                          child: ShadIconButton.ghost(
                            foregroundColor: Colors.white,
                            enabled: !state.isSwitching,
                            icon: const Icon(
                              LucideIcons.switchCamera,
                              size: 19,
                            ),
                            onPressed: () =>
                                cubit.add(const CameraSwitchRequested()),
                          ),
                        ),
                      if (state.classifierAvailable)
                        Tooltip(
                          message: state.isLive
                              ? localizations.cameraPauseDetection
                              : localizations.cameraResumeDetection,
                          child: ShadIconButton.ghost(
                            foregroundColor: Colors.white,
                            icon: Icon(
                              state.isLive
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              size: 19,
                            ),
                            onPressed: () =>
                                cubit.add(const CameraLiveToggled()),
                          ),
                        ),
                      const SizedBox(width: 4),
                    ],
                  );
                },
              ),
            ],
          ),
          body: SafeArea(
            child: BlocBuilder<CameraCubit, CameraState>(
              builder: (context, state) {
                return switch (state) {
                  CameraInitial() || CameraLoading() => _CameraLoadingView(
                    label: localizations.cameraStarting,
                  ),
                  CameraFailure(:final message) => _CameraError(
                    message: _errorMessage(localizations, message),
                    permissionDenied: message == 'camera_permission_denied',
                    onRetry: () =>
                        context.read<CameraCubit>().add(const CameraStarted()),
                  ),
                  CameraReady() => _CameraReadyView(state: state),
                  _ => const SizedBox.shrink(),
                };
              },
            ),
          ),
        ),
      ),
    );
  }

  String _errorMessage(AppLocalizations localizations, String code) {
    return switch (code) {
      'camera_unavailable' => localizations.cameraUnavailable,
      'camera_permission_denied' => localizations.cameraPermissionRequired,
      _ => localizations.cameraCaptureFailed,
    };
  }
}

class _LiveStatusPill extends StatelessWidget {
  const _LiveStatusPill({required this.isLive});

  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final dotColor = isLive
        ? const Color(0xFF22C55E)
        : Colors.white.withValues(alpha: 0.45);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isLive
            ? const Color(0xFF22C55E).withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isLive
              ? const Color(0xFF22C55E).withValues(alpha: 0.4)
              : Colors.white.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          Text(
            isLive ? l10n.cameraLiveStatus : l10n.cameraPausedStatus,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isLive ? const Color(0xFF86EFAC) : Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraLoadingView extends StatelessWidget {
  const _CameraLoadingView({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          const CircularProgressIndicator(color: Colors.white),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _CameraReadyView extends StatelessWidget {
  const _CameraReadyView({required this.state});

  final CameraReady state;

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF18181B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const _CameraPreviewArea(),
                    if (state.classifierAvailable)
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _ViewfinderReticlePainter(
                            active: state.isLive,
                          ),
                        ),
                      ),
                    if (state.isSwitching)
                      ColoredBox(
                        color: Colors.black.withValues(alpha: 0.55),
                        child: const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                    if (state.error != null)
                      Positioned(
                        top: 12,
                        left: 12,
                        right: 12,
                        child: _ViewfinderBanner(
                          icon: LucideIcons.circleAlert,
                          text: state.error == 'classification_failed'
                              ? localizations.cameraClassifyFailed
                              : localizations.cameraCaptureFailed,
                          isError: true,
                        ),
                      ),
                    if (!state.classifierAvailable)
                      Positioned(
                        bottom: 12,
                        left: 12,
                        right: 12,
                        child: _ViewfinderBanner(
                          icon: LucideIcons.info,
                          text: localizations.cameraModelUnavailable,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (state.classifierAvailable)
            _LivePredictionsPanel(
              predictions: state.predictions,
              isLive: state.isLive,
              onToggleLive: () =>
                  context.read<CameraCubit>().add(const CameraLiveToggled()),
            ),
        ],
      ),
    );
  }
}

class _ViewfinderBanner extends StatelessWidget {
  const _ViewfinderBanner({
    required this.icon,
    required this.text,
    this.isError = false,
  });

  final IconData icon;
  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final bg = isError
        ? const Color(0xCC7F1D1D)
        : Colors.black.withValues(alpha: 0.72);
    final border = isError
        ? const Color(0xFFFCA5A5).withValues(alpha: 0.35)
        : Colors.white.withValues(alpha: 0.16);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        spacing: 8,
        children: [
          Icon(
            icon,
            size: 16,
            color: isError ? const Color(0xFFFCA5A5) : Colors.white70,
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Live preview / last capture. Rebuilds only when [CameraReady.lastCapture]
/// or [CameraReady.isSwitching] changes.
class _CameraPreviewArea extends StatelessWidget {
  const _CameraPreviewArea();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CameraCubit, CameraState, (Uint8List?, bool)>(
      selector: (state) => state is CameraReady
          ? (state.lastCapture, state.isSwitching)
          : (null, false),
      builder: (context, data) {
        final (capture, isSwitching) = data;
        if (isSwitching) {
          return const SizedBox.shrink();
        }
        if (capture != null) {
          return Image.memory(capture, fit: BoxFit.cover);
        }

        final controller = context.read<CameraCubit>().cameraService.controller;
        if (controller == null || !controller.value.isInitialized) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final sensorRatio = controller.value.aspectRatio;
            final isPortraitBox = constraints.maxHeight > constraints.maxWidth;
            final displayRatio = isPortraitBox && sensorRatio > 1
                ? 1 / sensorRatio
                : sensorRatio;

            final previewHeight = 1000.0;
            final previewWidth = previewHeight * displayRatio;

            return FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: previewWidth,
                height: previewHeight,
                child: CameraPreview(controller),
              ),
            );
          },
        );
      },
    );
  }
}

class _ViewfinderReticlePainter extends CustomPainter {
  const _ViewfinderReticlePainter({required this.active});

  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final side = (size.shortestSide * 0.62).clamp(120.0, 320.0);
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
    const corner = 24.0;
    const radius = 14.0;

    final paint = Paint()
      ..color = Colors.white.withValues(alpha: active ? 0.65 : 0.28)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.top + corner)
        ..lineTo(rect.left, rect.top + radius)
        ..quadraticBezierTo(rect.left, rect.top, rect.left + radius, rect.top)
        ..lineTo(rect.left + corner, rect.top),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - corner, rect.top)
        ..lineTo(rect.right - radius, rect.top)
        ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + radius)
        ..lineTo(rect.right, rect.top + corner),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.bottom - corner)
        ..lineTo(rect.left, rect.bottom - radius)
        ..quadraticBezierTo(
          rect.left,
          rect.bottom,
          rect.left + radius,
          rect.bottom,
        )
        ..lineTo(rect.left + corner, rect.bottom),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - corner, rect.bottom)
        ..lineTo(rect.right - radius, rect.bottom)
        ..quadraticBezierTo(
          rect.right,
          rect.bottom,
          rect.right,
          rect.bottom - radius,
        )
        ..lineTo(rect.right, rect.bottom - corner),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ViewfinderReticlePainter oldDelegate) =>
      oldDelegate.active != active;
}

class _LivePredictionsPanel extends StatelessWidget {
  const _LivePredictionsPanel({
    required this.predictions,
    required this.isLive,
    required this.onToggleLive,
  });

  final List<ClassificationResult> predictions;
  final bool isLive;
  final VoidCallback onToggleLive;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF18181B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: predictions.isEmpty
          ? Row(
              spacing: 12,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: theme.radius,
                  ),
                  child: const Icon(
                    LucideIcons.scanSearch,
                    size: 18,
                    color: Colors.white70,
                  ),
                ),
                Expanded(
                  child: Text(
                    isLive ? l10n.cameraScanningHint : l10n.cameraPausedStatus,
                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                ),
                if (!isLive)
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: onToggleLive,
                    leading: const Icon(LucideIcons.play, size: 14),
                    child: Text(l10n.cameraResumeDetection),
                  ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                _TopPredictionHeader(
                  top: predictions.first,
                  isLive: isLive,
                  onToggleLive: onToggleLive,
                ),
                if (predictions.length > 1)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      for (final prediction in predictions.skip(1))
                        _PredictionConfidenceRow(prediction: prediction),
                    ],
                  ),
              ],
            ),
    );
  }
}

class _TopPredictionHeader extends StatelessWidget {
  const _TopPredictionHeader({
    required this.top,
    required this.isLive,
    required this.onToggleLive,
  });

  final ClassificationResult top;
  final bool isLive;
  final VoidCallback onToggleLive;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final pct = (top.confidence * 100).clamp(0.0, 100.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    l10n.cameraTopMatch.toUpperCase(),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                  Text(
                    top.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: const Color(0xFF22C55E).withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                '${pct.toStringAsFixed(1)}%',
                style: const TextStyle(
                  color: Color(0xFF86EFAC),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (!isLive)
              ShadIconButton.outline(
                width: 34,
                height: 34,
                iconSize: 15,
                foregroundColor: Colors.white,
                icon: const Icon(LucideIcons.play),
                onPressed: onToggleLive,
              ),
          ],
        ),
        _ConfidenceTrack(
          confidence: top.confidence,
          color: const Color(0xFF22C55E),
          height: 6,
        ),
      ],
    );
  }
}

class _PredictionConfidenceRow extends StatelessWidget {
  const _PredictionConfidenceRow({required this.prediction});

  final ClassificationResult prediction;

  @override
  Widget build(BuildContext context) {
    final pct = (prediction.confidence * 100).clamp(0.0, 100.0);

    return Row(
      spacing: 10,
      children: [
        Expanded(
          flex: 3,
          child: Text(
            prediction.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        Expanded(
          flex: 2,
          child: _ConfidenceTrack(
            confidence: prediction.confidence,
            color: Colors.white.withValues(alpha: 0.55),
            height: 4,
          ),
        ),
        SizedBox(
          width: 46,
          child: Text(
            '${pct.toStringAsFixed(1)}%',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 12,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _ConfidenceTrack extends StatelessWidget {
  const _ConfidenceTrack({
    required this.confidence,
    required this.color,
    required this.height,
  });

  final double confidence;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fraction = confidence.clamp(0.0, 1.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: Container(
        height: height,
        color: Colors.white.withValues(alpha: 0.12),
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          widthFactor: fraction,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(height / 2),
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraError extends StatefulWidget {
  const _CameraError({
    required this.message,
    required this.onRetry,
    this.permissionDenied = false,
  });

  final String message;
  final VoidCallback onRetry;
  final bool permissionDenied;

  @override
  State<_CameraError> createState() => _CameraErrorState();
}

class _CameraErrorState extends State<_CameraError>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    if (widget.permissionDenied) {
      WidgetsBinding.instance.addObserver(this);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check after the user returns from system settings.
    if (state == AppLifecycleState.resumed && widget.permissionDenied) {
      widget.onRetry();
    }
  }

  Future<void> _enableCamera() async {
    final permissions = context.read<PermissionService>();
    final granted = await permissions.requestCameraPermission();
    if (!mounted) return;
    if (granted) {
      widget.onRetry();
    } else {
      await permissions.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF18181B),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 14,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    widget.permissionDenied
                        ? LucideIcons.lock
                        : LucideIcons.cameraOff,
                    size: 22,
                    color: Colors.white70,
                  ),
                ),
                Text(
                  widget.message,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  textAlign: TextAlign.center,
                ),
                if (widget.permissionDenied)
                  ShadButton(
                    onPressed: _enableCamera,
                    leading: const Icon(LucideIcons.camera, size: 16),
                    child: Text(localizations.cameraGrantAccess),
                  )
                else
                  ShadButton.outline(
                    onPressed: widget.onRetry,
                    child: Text(localizations.retry),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
