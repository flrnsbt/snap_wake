/// Deferred entrypoint for the audio editing feature (ffmpeg compression,
/// WAV utilities, trim editor).
///
/// Import with `deferred as` so ffmpeg kit and audio playback code only
/// loads when a custom ringtone is imported:
///
/// ```dart
/// import 'package:ai_alarm/features/audio_editor/audio_editor_feature.dart'
///     deferred as audio_editor;
/// ```
library;

export 'data/models/audio_trim_result.dart';
export 'data/services/audio_compressor.dart';
export 'data/services/wav_audio.dart';
export 'presentation/pages/audio_trim_screen.dart';
