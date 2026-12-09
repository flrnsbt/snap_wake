import 'package:camera/camera.dart' show CameraController, CameraPreview;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';

/// Displays [controller]'s live camera feed scaled cleanly with corrected
/// aspect ratio so the preview never stretches or over-zooms.
///
/// Listens to the controller's [ValueNotifier] itself: `CameraPreview` only
/// reads `value.isInitialized`/`textureId` once at build time, so a controller
/// that finishes initializing (or is swapped after dispose/re-init) would
/// leave a stale or blank preview without this rebuild.
class CameraPreviewFrame extends StatelessWidget {
  const CameraPreviewFrame({
    super.key,
    required this.controller,
    this.fit = BoxFit.cover,
  });

  final CameraController? controller;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final active = controller;
    if (active == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    return AnimatedBuilder(
      animation: active,
      builder: (context, _) {
        if (!active.value.isInitialized) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }

        final isMobile =
            !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS);
        final isDevicePortrait =
            MediaQuery.orientationOf(context) == Orientation.portrait;
        final sensorRatio = active.value.aspectRatio;
        final displayRatio = isMobile && isDevicePortrait && sensorRatio > 1
            ? 1 / sensorRatio
            : sensorRatio;

        const previewHeight = 1000.0;
        final previewWidth = previewHeight * displayRatio;

        return SizedBox.expand(
          child: FittedBox(
            fit: fit,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: previewWidth,
              height: previewHeight,
              // Keyed by controller so a swapped/re-initialized controller
              // forces the platform view to rebind instead of keeping the
              // disposed texture alive.
              child: CameraPreview(active, key: ValueKey(active)),
            ),
          ),
        );
      },
    );
  }
}
