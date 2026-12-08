import 'dart:typed_data';

import 'package:camera/camera.dart';

/// Wraps the `camera` plugin: camera enumeration, controller lifecycle and
/// photo capture. UI-facing state lives in `CameraCubit`.
class CameraService {
  CameraController? _controller;

  CameraController? get controller => _controller;

  bool get isInitialized => _controller?.value.isInitialized ?? false;

  /// Picks the back camera when available and initializes its controller.
  Future<void> initialize() async {
    await dispose();

    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw StateError('No cameras available');
    }
    final camera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );

    final controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
    );
    await controller.initialize();
    _controller = controller;
  }

  /// Captures a photo and returns its encoded bytes (JPEG/PNG depending on
  /// the platform camera stack).
  Future<Uint8List> capturePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw StateError('Camera is not initialized');
    }
    final file = await controller.takePicture();
    return file.readAsBytes();
  }

  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
  }
}
