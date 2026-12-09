/// Deferred entrypoint for the camera + on-device ML feature.
///
/// Import with `deferred as` so the camera plugin, ONNX Runtime and image
/// processing code only load when the camera screen is opened:
///
/// ```dart
/// import 'package:ai_alarm/features/camera/camera_feature.dart'
///     deferred as camera_feature;
/// ```
library;

export 'package:ai_alarm/core/ml/classification_result.dart';
export 'package:ai_alarm/core/ml/image_classifier_service.dart';
export 'package:ai_alarm/core/ml/image_tensor.dart';
export 'package:ai_alarm/core/ml/object_embedding_service.dart';

export 'data/services/camera_service.dart';
export 'presentation/bloc/camera_cubit.dart';
export 'presentation/pages/camera_screen.dart';
export 'presentation/widgets/camera_preview_frame.dart';
