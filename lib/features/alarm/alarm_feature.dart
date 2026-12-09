/// Deferred entrypoint for the alarm edit/ringing screens.
///
/// Import with `deferred as` so the scan-challenge stack (camera, ONNX
/// Runtime, image processing) only loads when these screens are opened:
///
/// ```dart
/// import 'package:ai_alarm/features/alarm/alarm_feature.dart'
///     deferred as alarm_feature;
/// ```
library;

export 'presentation/pages/alarm_config_screen.dart';
export 'presentation/pages/alarm_ringing_screen.dart';
