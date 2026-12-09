import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

/// Fancy animated scan overlay with a dimmed cutout scrim, glowing corner
/// brackets, sweeping scan beam, optional multi-angle progress segments, and
/// top/bottom guidance slots positioned around the target window.
class ScanOverlayFrame extends StatefulWidget {
  const ScanOverlayFrame({
    super.key,
    this.isScanning = true,
    this.verified = false,
    this.matchProgress = 0.0,
    this.completedSteps,
    this.totalSteps,
    this.topBanner,
    this.bottomContent,
  });

  final bool isScanning;
  final bool verified;

  /// Match confidence progress in `[0.0, 1.0]` used to tint the frame glow.
  final double matchProgress;

  /// Optional discrete step progress (e.g. 2 of 4 angles captured).
  final int? completedSteps;
  final int? totalSteps;

  final Widget? topBanner;
  final Widget? bottomContent;

  @override
  State<ScanOverlayFrame> createState() => _ScanOverlayFrameState();
}

class _ScanOverlayFrameState extends State<ScanOverlayFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanController;

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    if (widget.isScanning && !widget.verified) {
      _scanController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(ScanOverlayFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldAnimate = widget.isScanning && !widget.verified;
    if (shouldAnimate && !_scanController.isAnimating) {
      _scanController.repeat(reverse: true);
    } else if (!shouldAnimate && _scanController.isAnimating) {
      _scanController.stop();
    }
  }

  @override
  void dispose() {
    _scanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final side = (size.shortestSide * 0.66).clamp(160.0, 300.0);
        // Slightly above center when bottomContent is provided so the window
        // doesn't crowd the bottom guidance panel.
        final centerY = widget.bottomContent != null
            ? (size.height * 0.44).clamp(side / 2 + 24, size.height - side / 2)
            : size.height * 0.5;
        final windowRect = Rect.fromCenter(
          center: Offset(size.width / 2, centerY),
          width: side,
          height: side,
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _scanController,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _ScanOverlayPainter(
                      windowRect: windowRect,
                      scanProgress: _scanController.value,
                      isScanning: widget.isScanning,
                      verified: widget.verified,
                      matchProgress: widget.matchProgress,
                      completedSteps: widget.completedSteps,
                      totalSteps: widget.totalSteps,
                    ),
                  );
                },
              ),
            ),
            if (widget.verified)
              Positioned.fromRect(
                rect: windowRect,
                child: IgnorePointer(
                  child: Center(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1.0),
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutBack,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E).withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFF22C55E,
                              ).withValues(alpha: 0.5),
                              blurRadius: 24,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: const Icon(
                          LucideIcons.check,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.topBanner != null)
              Positioned(
                top: 12,
                left: 16,
                right: 16,
                child: widget.topBanner!,
              ),
            if (widget.bottomContent != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: widget.bottomContent!,
              ),
          ],
        );
      },
    );
  }
}

class _ScanOverlayPainter extends CustomPainter {
  _ScanOverlayPainter({
    required this.windowRect,
    required this.scanProgress,
    required this.isScanning,
    required this.verified,
    required this.matchProgress,
    this.completedSteps,
    this.totalSteps,
  });

  final Rect windowRect;
  final double scanProgress;
  final bool isScanning;
  final bool verified;
  final double matchProgress;
  final int? completedSteps;
  final int? totalSteps;

  static const _scanCyan = Color(0xFF38BDF8);
  static const _matchGreen = Color(0xFF22C55E);

  @override
  void paint(Canvas canvas, Size size) {
    const cornerRadius = 22.0;
    final rRect = RRect.fromRectAndRadius(
      windowRect,
      const Radius.circular(cornerRadius),
    );

    // 1. Dimmed backdrop outside the rounded-square scan window.
    final fullPath = Path()..addRect(Offset.zero & size);
    final holePath = Path()..addRRect(rRect);
    final scrimPath = Path.combine(
      PathOperation.difference,
      fullPath,
      holePath,
    );
    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );

    final accentColor = verified
        ? _matchGreen
        : Color.lerp(
            _scanCyan,
            _matchGreen,
            matchProgress.clamp(0.0, 1.0),
          )!;

    // 2. Subtle inner hairline border & optional faint alignment cross.
    canvas.drawRRect(
      rRect,
      Paint()
        ..color = verified
            ? _matchGreen.withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // 3. Sweeping laser scan beam clipped inside the rounded window.
    if (isScanning && !verified) {
      canvas.save();
      canvas.clipRRect(rRect);

      final beamY = windowRect.top + 18 + (windowRect.height - 36) * scanProgress;
      const trailHeight = 44.0;
      final trailTop = (beamY - trailHeight).clamp(windowRect.top, windowRect.bottom);
      final trailRect = Rect.fromLTRB(
        windowRect.left,
        trailTop,
        windowRect.right,
        beamY,
      );

      canvas.drawRect(
        trailRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accentColor.withValues(alpha: 0.0),
              accentColor.withValues(alpha: 0.24),
            ],
          ).createShader(trailRect),
      );

      final lineRect = Rect.fromLTWH(
        windowRect.left + 8,
        beamY - 1,
        windowRect.width - 16,
        2.4,
      );
      canvas.drawRect(
        lineRect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              accentColor.withValues(alpha: 0.0),
              accentColor,
              accentColor.withValues(alpha: 0.0),
            ],
          ).createShader(lineRect),
      );

      canvas.restore();
    }

    // 4. Glowing corner brackets.
    final bracketColor = isScanning || verified
        ? accentColor
        : Colors.white.withValues(alpha: 0.55);
    const bracketLen = 28.0;
    const strokeWidth = 3.5;

    final glowPaint = Paint()
      ..color = bracketColor.withValues(alpha: verified ? 0.45 : 0.28)
      ..strokeWidth = strokeWidth + 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    final bracketPaint = Paint()
      ..color = bracketColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    void drawBracket(Path path) {
      if (isScanning || verified) {
        canvas.drawPath(path, glowPaint);
      }
      canvas.drawPath(path, bracketPaint);
    }

    // Top-left
    drawBracket(
      Path()
        ..moveTo(windowRect.left, windowRect.top + bracketLen)
        ..lineTo(windowRect.left, windowRect.top + cornerRadius)
        ..quadraticBezierTo(
          windowRect.left,
          windowRect.top,
          windowRect.left + cornerRadius,
          windowRect.top,
        )
        ..lineTo(windowRect.left + bracketLen, windowRect.top),
    );
    // Top-right
    drawBracket(
      Path()
        ..moveTo(windowRect.right - bracketLen, windowRect.top)
        ..lineTo(windowRect.right - cornerRadius, windowRect.top)
        ..quadraticBezierTo(
          windowRect.right,
          windowRect.top,
          windowRect.right,
          windowRect.top + cornerRadius,
        )
        ..lineTo(windowRect.right, windowRect.top + bracketLen),
    );
    // Bottom-left
    drawBracket(
      Path()
        ..moveTo(windowRect.left, windowRect.bottom - bracketLen)
        ..lineTo(windowRect.left, windowRect.bottom - cornerRadius)
        ..quadraticBezierTo(
          windowRect.left,
          windowRect.bottom,
          windowRect.left + cornerRadius,
          windowRect.bottom,
        )
        ..lineTo(windowRect.left + bracketLen, windowRect.bottom),
    );
    // Bottom-right
    drawBracket(
      Path()
        ..moveTo(windowRect.right - bracketLen, windowRect.bottom)
        ..lineTo(windowRect.right - cornerRadius, windowRect.bottom)
        ..quadraticBezierTo(
          windowRect.right,
          windowRect.bottom,
          windowRect.right,
          windowRect.bottom - cornerRadius,
        )
        ..lineTo(windowRect.right, windowRect.bottom - bracketLen),
    );

    // 5. Optional multi-angle progress segments above the scan window.
    final total = totalSteps;
    final done = completedSteps;
    if (total != null && total > 1 && done != null) {
      const gap = 6.0;
      final totalWidth = windowRect.width * 0.72;
      final segmentWidth = (totalWidth - gap * (total - 1)) / total;
      final startX = windowRect.center.dx - totalWidth / 2;
      final barY = math.max(12.0, windowRect.top - 18.0);

      for (var i = 0; i < total; i++) {
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            startX + i * (segmentWidth + gap),
            barY,
            segmentWidth,
            5,
          ),
          const Radius.circular(3),
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..color = i < done
                ? _matchGreen
                : Colors.white.withValues(alpha: 0.22),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ScanOverlayPainter oldDelegate) =>
      oldDelegate.windowRect != windowRect ||
      oldDelegate.scanProgress != scanProgress ||
      oldDelegate.isScanning != isScanning ||
      oldDelegate.verified != verified ||
      oldDelegate.matchProgress != matchProgress ||
      oldDelegate.completedSteps != completedSteps ||
      oldDelegate.totalSteps != totalSteps;
}
