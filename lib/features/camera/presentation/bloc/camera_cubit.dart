import 'dart:typed_data';

import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

abstract final class CameraEvent extends Equatable {
  const CameraEvent();

  @override
  List<Object?> get props => [];
}

final class CameraStarted extends CameraEvent {
  const CameraStarted();
}

final class CameraCaptureRequested extends CameraEvent {
  const CameraCaptureRequested();
}

final class CameraCaptureCleared extends CameraEvent {
  const CameraCaptureCleared();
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
    this.error,
  });

  /// Bytes of the most recent capture, for preview/display.
  final Uint8List? lastCapture;

  /// ImageNet predictions for [lastCapture], sorted by confidence.
  final List<ClassificationResult> predictions;

  final bool isClassifying;

  /// Transient error message (e.g. capture failed); camera stays usable.
  final String? error;

  CameraReady copyWith({
    Uint8List? lastCapture,
    List<ClassificationResult>? predictions,
    bool? isClassifying,
    String? error,
    bool clearCapture = false,
    bool clearError = false,
  }) {
    return CameraReady(
      lastCapture: clearCapture ? null : lastCapture ?? this.lastCapture,
      predictions: predictions ?? this.predictions,
      isClassifying: isClassifying ?? this.isClassifying,
      error: clearError ? null : error ?? this.error,
    );
  }

  @override
  List<Object?> get props => [
    lastCapture,
    predictions,
    isClassifying,
    error,
  ];
}

final class CameraFailure extends CameraState {
  const CameraFailure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

/// Drives the camera preview and capture -> classify pipeline.
///
/// Owns [cameraService] and [classifier]; both are disposed when the cubit
/// closes.
class CameraCubit extends Bloc<CameraEvent, CameraState> {
  CameraCubit({
    required CameraService service,
    required ImageClassifierService imageClassifier,
    this.predictionCount = 5,
  }) : _cameraService = service,
       _classifier = imageClassifier,
       super(const CameraInitial()) {
    on<CameraStarted>(_onStarted);
    on<CameraCaptureRequested>(_onCaptureRequested);
    on<CameraCaptureCleared>(_onCaptureCleared);
  }

  final CameraService _cameraService;
  final ImageClassifierService _classifier;
  final int predictionCount;

  /// Exposed so the UI can attach a [CameraPreview] once ready.
  CameraService get cameraService => _cameraService;

  Future<void> _onStarted(
    CameraStarted event,
    Emitter<CameraState> emit,
  ) async {
    emit(const CameraLoading());
    try {
      await _cameraService.initialize();
    } catch (_) {
      if (isClosed) return;
      emit(const CameraFailure('camera_unavailable'));
      return;
    }

    // Classification is optional: the camera stays usable even if the model
    // fails to load (e.g. missing onnxruntime-web on web).
    try {
      await _classifier.initialize();
    } catch (_) {}

    if (isClosed) return;
    emit(const CameraReady());
  }

  Future<void> _onCaptureRequested(
    CameraCaptureRequested event,
    Emitter<CameraState> emit,
  ) async {
    final currentState = state;
    if (currentState is! CameraReady || currentState.isClassifying) return;

    emit(
      currentState.copyWith(
        isClassifying: true,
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
      (state as CameraReady).copyWith(
        lastCapture: bytes,
        isClassifying: true,
      ),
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
          latest.copyWith(
            isClassifying: false,
            error: 'classification_failed',
          ),
        );
      }
    }
  }

  void _onCaptureCleared(
    CameraCaptureCleared event,
    Emitter<CameraState> emit,
  ) {
    final currentState = state;
    if (currentState is! CameraReady) return;
    emit(currentState.copyWith(clearCapture: true, predictions: const []));
  }

  @override
  Future<void> close() async {
    await _cameraService.dispose();
    await _classifier.dispose();
    return super.close();
  }
}
