import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, defaultTargetPlatform;

/// Wraps the `camera` plugin: camera enumeration, controller lifecycle,
/// live image streaming, and photo capture. UI-facing state lives in
/// `CameraCubit`.
class CameraService {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;

  CameraController? get controller => _controller;

  bool get isInitialized => _controller?.value.isInitialized ?? false;

  bool get hasMultipleCameras => _cameras.length > 1;

  bool get isStreamingImages => _controller?.value.isStreamingImages ?? false;

  bool get supportsImageStreaming {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return false;
    return controller.supportsImageStreaming();
  }

  int get sensorOrientation => _controller?.description.sensorOrientation ?? 0;

  /// Picks the back camera when available and initializes its controller.
  Future<void> initialize() async {
    await dispose();

    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw StateError('No cameras available');
    }
    _cameras = cameras;
    final backIndex = cameras.indexWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
    );
    _cameraIndex = backIndex >= 0 ? backIndex : 0;

    await _initController(cameras[_cameraIndex]);
  }

  Future<void> _initController(CameraDescription camera) async {
    final imageFormatGroup = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => ImageFormatGroup.bgra8888,
      TargetPlatform.android => ImageFormatGroup.yuv420,
      _ => null,
    };

    final controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: imageFormatGroup,
    );
    await controller.initialize();
    _controller = controller;
  }

  /// Cycles to the next available camera (e.g., back <-> front).
  Future<void> switchCamera() async {
    if (_cameras.length <= 1) return;
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    await _disposeController();
    await _initController(_cameras[_cameraIndex]);
  }

  /// Starts streaming live camera frames if supported by the current platform.
  Future<void> startImageStream(
    void Function(CameraImage image) onAvailable,
  ) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw StateError('Camera is not initialized');
    }
    if (!controller.supportsImageStreaming() ||
        controller.value.isStreamingImages) {
      return;
    }
    await controller.startImageStream(onAvailable);
  }

  /// Stops streaming live camera frames if currently active.
  Future<void> stopImageStream() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        !controller.value.isStreamingImages) {
      return;
    }
    await controller.stopImageStream();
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

  Future<void> _disposeController() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    if (controller.value.isInitialized && controller.value.isStreamingImages) {
      try {
        await controller.stopImageStream();
      } catch (_) {}
    }
    await controller.dispose();
  }

  Future<void> dispose() => _disposeController();
}
