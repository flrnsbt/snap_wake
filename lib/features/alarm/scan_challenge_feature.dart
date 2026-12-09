/// Deferred entrypoint for the scan-challenge capture/verification flow.
///
/// Import with `deferred as` so camera + ML code only loads when a scan
/// challenge screen is actually opened:
///
/// ```dart
/// import 'package:ai_alarm/features/alarm/scan_challenge_feature.dart'
///     deferred as scan_challenge;
/// ```
library;

export 'data/services/multi_angle_tracker.dart';
export 'presentation/pages/scan_reference_capture_screen.dart';
export 'presentation/pages/scan_verification_screen.dart';
export 'presentation/widgets/scan_overlay_frame.dart';
