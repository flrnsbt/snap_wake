import 'package:camera/camera.dart' show CameraController, CameraPreview;
import 'package:material_ui/material_ui.dart';

/// Displays [controller]'s live camera feed scaled with `BoxFit.cover` and
/// corrected aspect ratio so the preview never stretches or distorts.
class CameraPreviewFrame extends StatelessWidget {
  const CameraPreviewFrame({super.key, required this.controller});

  final CameraController? controller;

  @override
  Widget build(BuildContext context) {
    final active = controller;
    if (active == null || !active.value.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final sensorRatio = active.value.aspectRatio;
        final isPortraitBox = constraints.maxHeight > constraints.maxWidth;
        final displayRatio =
            isPortraitBox && sensorRatio > 1 ? 1 / sensorRatio : sensorRatio;

        const previewHeight = 1000.0;
        final previewWidth = previewHeight * displayRatio;

        return FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: previewWidth,
            height: previewHeight,
            child: CameraPreview(active),
          ),
        );
      },
    );
  }
}
