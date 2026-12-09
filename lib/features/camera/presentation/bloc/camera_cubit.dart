import 'dart:async';

import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:camera/camera.dart' show CameraException, CameraImage;
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, defaultTargetPlatform;
import 'package:flutter_bloc/flutter_bloc.dart';

abstract final class CameraEvent extends Equatable {
  const CameraEvent();

  @override
  List<Object?> get props => [];
}

final class CameraStarted extends CameraEvent {
  const CameraStarted();
}

final class CameraLiveToggled extends CameraEvent {
  const CameraLiveToggled();
}

final class CameraSwitchRequested extends CameraEvent {
  const CameraSwitchRequested();
}

final class CameraCaptureRequested extends CameraEvent {
  const CameraCaptureRequested();
}

final class CameraCaptureCleared extends CameraEvent {
  const CameraCaptureCleared();
}

final class _CameraLiveResultReceived extends CameraEvent {
  const _CameraLiveResultReceived(this.predictions);

  final List<ClassificationResult> predictions;

  @override
  List<Object?> get props => [predictions];
}

final class _CameraLiveFailed extends CameraEvent {
  const _CameraLiveFailed(this.error);

  final String error;

  @override
  List<Object?> get props => [error];
}

abstract final class CameraState extends Equatable {
  const CameraState();

  @override
  List<Object?> get props => [];
}

final class CameraInitial extends CameraState {
  const CameraInitial();
}

final class CameraLoading extends CameraState {
  const CameraLoading();
}

final class CameraReady extends CameraState {
  const CameraReady({
    this.lastCapture,
    this.predictions = const [],
    this.isClassifying = false,
    this.isLive = true,
    this.isSwitching = false,
    this.hasMultipleCameras = false,
    this.classifierAvailable = true,
    this.error,
  });

  /// Bytes of the most recent manual capture, if frozen.
  final Uint8List? lastCapture;

  /// ImageNet predictions for the live feed or [lastCapture], sorted by confidence.
  final List<ClassificationResult> predictions;

  final bool isClassifying;

  /// Whether continuous live object detection is active.
  final bool isLive;

  final bool isSwitching;
  final bool hasMultipleCameras;
  final bool classifierAvailable;

  /// Transient error message (e.g. capture failed); camera stays usable.
  final String? error;

  CameraReady copyWith({
    Uint8List? lastCapture,
    List<ClassificationResult>? predictions,
    bool? isClassifying,
    bool? isLive,
    bool? isSwitching,
    bool? hasMultipleCameras,
    bool? classifierAvailable,
    String? error,
    bool clearCapture = false,
    bool clearError = false,
  }) {
    return CameraReady(
      lastCapture: clearCapture ? null : lastCapture ?? this.lastCapture,
      predictions: predictions ?? this.predictions,
      isClassifying: isClassifying ?? this.isClassifying,
      isLive: isLive ?? this.isLive,
      isSwitching: isSwitching ?? this.isSwitching,
      hasMultipleCameras: hasMultipleCameras ?? this.hasMultipleCameras,
      classifierAvailable: classifierAvailable ?? this.classifierAvailable,
      error: clearError ? null : error ?? this.error,
    );
  }

  @override
  List<Object?> get props => [
    lastCapture,
    predictions,
    isClassifying,
    isLive,
    isSwitching,
    hasMultipleCameras,
    classifierAvailable,
    error,
  ];
}

final class CameraFailure extends CameraState {
  const CameraFailure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

/// Drives the camera preview and live continuous object-detection pipeline.
///
/// Owns [cameraService] and [classifier]; both are disposed when the bloc
/// closes.
class CameraCubit extends Bloc<CameraEvent, CameraState> {
  CameraCubit({
    required CameraService service,
    required ImageClassifierService imageClassifier,
    this.predictionCount = 5,
    this.liveInterval = const Duration(milliseconds: 400),
    this.pollInterval = const Duration(milliseconds: 750),
  }) : _cameraService = service,
       _classifier = imageClassifier,
       super(const CameraInitial()) {
    on<CameraStarted>(_onStarted);
    on<CameraLiveToggled>(_onLiveToggled);
    on<CameraSwitchRequested>(_onSwitchRequested);
    on<CameraCaptureRequested>(_onCaptureRequested);
    on<CameraCaptureCleared>(_onCaptureCleared);
    on<_CameraLiveResultReceived>(_onLiveResultReceived);
    on<_CameraLiveFailed>(_onLiveFailed);
  }

  final CameraService _cameraService;
  final ImageClassifierService _classifier;
  final int predictionCount;
  final Duration liveInterval;
  final Duration pollInterval;

  bool _classifierReady = false;
  bool _isLiveActive = false;
  bool _isFrameBusy = false;
  DateTime _lastInferenceAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pollTimer;

  /// Exposed so the UI can attach a [CameraPreview] once ready.
  CameraService get cameraService => _cameraService;

  /// Distinguishes a revoked camera permission from a hardware/init failure so
  /// the UI can offer a permission recovery path.
  String _cameraFailureCode(Object error) {
    if (error is CameraException) {
      final code = error.code.toLowerCase();
      if (code.contains('denied') || code.contains('restricted')) {
        return 'camera_permission_denied';
      }
    }
    return 'camera_unavailable';
  }

  Future<void> _onStarted(
    CameraStarted event,
    Emitter<CameraState> emit,
  ) async {
    emit(const CameraLoading());
    try {
      await _cameraService.initialize();
    } catch (error) {
      if (isClosed) return;
      emit(CameraFailure(_cameraFailureCode(error)));
      return;
    }

    // Classification is optional: the camera stays usable even if the model
    // fails to load (e.g. missing onnxruntime-web on web).
    _classifierReady = false;
    try {
      await _classifier.initialize();
      _classifierReady = true;
    } catch (_) {}

    if (isClosed) return;
    _isLiveActive = _classifierReady;
    emit(
      CameraReady(
        isLive: _isLiveActive,
        hasMultipleCameras: _cameraService.hasMultipleCameras,
        classifierAvailable: _classifierReady,
      ),
    );

    if (_isLiveActive) {
      await _startLiveDetection();
    }
  }

  Future<void> _onLiveToggled(
    CameraLiveToggled event,
    Emitter<CameraState> emit,
  ) async {
    final currentState = state;
    if (currentState is! CameraReady || !_classifierReady) return;

    if (currentState.isLive) {
      _isLiveActive = false;
      await _stopLiveDetection();
      if (isClosed) return;
      emit(currentState.copyWith(isLive: false));
    } else {
      _isLiveActive = true;
      emit(
        currentState.copyWith(
          isLive: true,
          clearCapture: true,
          clearError: true,
        ),
      );
      await _startLiveDetection();
    }
  }

  Future<void> _onSwitchRequested(
    CameraSwitchRequested event,
    Emitter<CameraState> emit,
  ) async {
    final currentState = state;
    if (currentState is! CameraReady ||
        currentState.isSwitching ||
        !_cameraService.hasMultipleCameras) {
      return;
    }

    final shouldResumeLive = currentState.isLive && _classifierReady;
    _isLiveActive = false;
    await _stopLiveDetection();
    if (isClosed) return;

    emit(currentState.copyWith(isSwitching: true, clearError: true));
    try {
      await _cameraService.switchCamera();
    } catch (_) {
      if (isClosed) return;
      emit(currentState.copyWith(isSwitching: false, error: 'capture_failed'));
      return;
    }

    if (isClosed) return;
    _isLiveActive = shouldResumeLive;
    emit(
      currentState.copyWith(
        isSwitching: false,
        isLive: shouldResumeLive,
        hasMultipleCameras: _cameraService.hasMultipleCameras,
        clearCapture: true,
        clearError: true,
      ),
    );

    if (shouldResumeLive) {
      await _startLiveDetection();
    }
  }

  Future<void> _startLiveDetection() async {
    if (isClosed || !_isLiveActive || !_classifierReady) return;

    if (_cameraService.supportsImageStreaming) {
      try {
        await _cameraService.startImageStream(_handleStreamImage);
        return;
      } catch (_) {}
    }

    if (_cameraService.isInitialized) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(pollInterval, (_) => _pollSingleFrame());
    }
  }

  Future<void> _stopLiveDetection() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    try {
      await _cameraService.stopImageStream();
    } catch (_) {}
  }

  void _handleStreamImage(CameraImage image) {
    if (isClosed || !_isLiveActive || _isFrameBusy) return;
    final now = DateTime.now();
    if (now.difference(_lastInferenceAt) < liveInterval) return;

    _isFrameBusy = true;
    _lastInferenceAt = now;

    final rotation =
        defaultTargetPlatform == TargetPlatform.android &&
            image.width > image.height
        ? _cameraService.sensorOrientation
        : 0;

    _classifier
        .classifyCameraImage(
          image,
          topK: predictionCount,
          rotationDegrees: rotation,
        )
        .then((predictions) {
          if (!isClosed && _isLiveActive) {
            add(_CameraLiveResultReceived(predictions));
          }
        })
        .catchError((_) {
          if (!isClosed && _isLiveActive) {
            add(const _CameraLiveFailed('classification_failed'));
          }
        })
        .whenComplete(() {
          _isFrameBusy = false;
        });
  }

  Future<void> _pollSingleFrame() async {
    if (isClosed ||
        !_isLiveActive ||
        _isFrameBusy ||
        !_cameraService.isInitialized) {
      return;
    }

    _isFrameBusy = true;
    try {
      final bytes = await _cameraService.capturePhoto();
      if (isClosed || !_isLiveActive) return;
      final predictions = await _classifier.classify(
        bytes,
        topK: predictionCount,
      );
      if (!isClosed && _isLiveActive) {
        add(_CameraLiveResultReceived(predictions));
      }
    } catch (_) {
      if (!isClosed && _isLiveActive) {
        add(const _CameraLiveFailed('classification_failed'));
      }
    } finally {
      _isFrameBusy = false;
    }
  }

  void _onLiveResultReceived(
    _CameraLiveResultReceived event,
    Emitter<CameraState> emit,
  ) {
    final currentState = state;
    if (currentState is! CameraReady || !currentState.isLive) return;
    emit(
      currentState.copyWith(predictions: event.predictions, clearError: true),
    );
  }

  void _onLiveFailed(_CameraLiveFailed event, Emitter<CameraState> emit) {
    final currentState = state;
    if (currentState is! CameraReady || !currentState.isLive) return;
    emit(currentState.copyWith(error: event.error));
  }

  Future<void> _onCaptureRequested(
    CameraCaptureRequested event,
    Emitter<CameraState> emit,
  ) async {
    final currentState = state;
    if (currentState is! CameraReady || currentState.isClassifying) return;

    _isLiveActive = false;
    await _stopLiveDetection();
    if (isClosed) return;

    emit(
      currentState.copyWith(
        isClassifying: true,
        isLive: false,
        predictions: const [],
        clearCapture: true,
        clearError: true,
      ),
    );

    Uint8List bytes;
    try {
      bytes = await _cameraService.capturePhoto();
    } catch (_) {
      if (isClosed) return;
      final latest = state;
      if (latest is CameraReady) {
        emit(latest.copyWith(isClassifying: false, error: 'capture_failed'));
      }
      return;
    }

    if (isClosed) return;
    emit(
      (state as CameraReady).copyWith(lastCapture: bytes, isClassifying: true),
    );

    try {
      final predictions = await _classifier.classify(
        bytes,
        topK: predictionCount,
      );
      if (isClosed) return;
      emit(
        (state as CameraReady).copyWith(
          predictions: predictions,
          isClassifying: false,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      final latest = state;
      if (latest is CameraReady) {
        emit(
          latest.copyWith(isClassifying: false, error: 'classification_failed'),
        );
      }
    }
  }

  Future<void> _onCaptureCleared(
    CameraCaptureCleared event,
    Emitter<CameraState> emit,
  ) async {
    final currentState = state;
    if (currentState is! CameraReady) return;
    _isLiveActive = _classifierReady;
    emit(
      currentState.copyWith(
        clearCapture: true,
        predictions: const [],
        isLive: _isLiveActive,
        clearError: true,
      ),
    );
    if (_isLiveActive) {
      await _startLiveDetection();
    }
  }

  @override
  Future<void> close() async {
    _isLiveActive = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    await _cameraService.dispose();
    await _classifier.dispose();
    return super.close();
  }
}
