import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/ml/classification_result.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/camera/presentation/bloc/camera_cubit.dart';
import 'package:camera/camera.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadButton;

class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CameraCubit(
        service: CameraService(),
        imageClassifier: ImageClassifierService(),
      )..add(const CameraStarted()),
      child: const _CameraView(),
    );
  }
}

class _CameraView extends StatelessWidget {
  const _CameraView();

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);

    return MaxWidth(
      child: Scaffold(
        appBar: AppBar(title: Text(localizations?.cameraTitle ?? 'Camera')),
        body: SafeArea(child: BlocBuilder<CameraCubit, CameraState>(
        builder: (context, state) {
          return switch (state) {
            CameraInitial() || CameraLoading() => const Center(
              child: CircularProgressIndicator(),
            ),
            CameraFailure(:final message) => _CameraError(
              message: _errorMessage(localizations, message),
              onRetry: () => context.read<CameraCubit>().add(
                const CameraStarted(),
              ),
            ),
            CameraReady() => _CameraReadyView(state: state),
            _ => const SizedBox.shrink(),
          };
        },
        )),
      ),
    );
  }

  String _errorMessage(AppLocalizations? localizations, String code) {
    return switch (code) {
      'camera_unavailable' =>
        localizations?.cameraUnavailable ?? 'Camera is not available.',
      _ => localizations?.cameraCaptureFailed ?? 'Something went wrong.',
    };
  }
}

class _CameraReadyView extends StatelessWidget {
  const _CameraReadyView({required this.state});

  final CameraReady state;

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final cubit = context.read<CameraCubit>();
    final controller = cubit.cameraService.controller;
    final capture = state.lastCapture;

    return Column(
      children: [
        Expanded(
          child: capture != null
              ? Center(child: Image.memory(capture, fit: BoxFit.contain))
              : controller != null && controller.value.isInitialized
              ? CameraPreview(controller)
              : const Center(child: CircularProgressIndicator()),
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              state.error == 'classification_failed'
                  ? localizations?.cameraClassifyFailed ??
                      'Could not analyze the photo.'
                  : localizations?.cameraCaptureFailed ??
                      'Could not take the photo.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        if (state.predictions.isNotEmpty)
          _PredictionsList(predictions: state.predictions),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (capture != null)
                ShadButton.outline(
                  onPressed: state.isClassifying
                      ? null
                      : () => cubit.add(const CameraCaptureCleared()),
                  child: Text(localizations?.cameraRetake ?? 'Retake'),
                ),
              IconButton.filled(
                iconSize: 32,
                onPressed: state.isClassifying
                    ? null
                    : () => cubit.add(const CameraCaptureRequested()),
                icon: state.isClassifying
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.camera_alt),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PredictionsList extends StatelessWidget {
  const _PredictionsList({required this.predictions});

  final List<ClassificationResult> predictions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 180),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: predictions.length,
        itemBuilder: (context, index) {
          final prediction = predictions[index];
          return ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 14,
              child: Text('${index + 1}'),
            ),
            title: Text(
              prediction.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(
              '${(prediction.confidence * 100).toStringAsFixed(1)}%',
              style: theme.textTheme.bodySmall,
            ),
          );
        },
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(message, textAlign: TextAlign.center),
            ShadButton.outline(
              onPressed: onRetry,
              child: Text(localizations?.retry ?? 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
