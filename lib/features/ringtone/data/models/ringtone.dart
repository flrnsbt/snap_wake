import 'package:equatable/equatable.dart';

/// A selectable alarm sound.
///
/// Built-in ringtones ship as bundled assets ([ringtoneURL]); custom ringtones
/// added by the user are stored as raw audio bytes by the repository and
/// have neither [ringtoneURL] nor [isBuiltin] set.
class Ringtone extends Equatable {
  const Ringtone({
    required this.id,
    required this.name,
    this._ringtonePath,
    this.isCustom = false,
    this.trimStartMs,
    this.trimEndMs,
  });

  final String id;
  final String name;

  static const _webAppOrigin = String.fromEnvironment('WEB_APP_ORIGIN');

  /// Bundled asset path (e.g. `assets/ringtones/loud_alarm`) for built-ins.
  final String? _ringtonePath;

  Uri? get ringtoneURL {
    if (_ringtonePath == null) return null;
    return Uri.parse(_webAppOrigin)
        .resolve('assets/assets/$_ringtonePath.$_fileExtension');
  }

  String? get ringtoneLocalPath {
    if (_ringtonePath == null) return null;

    return '$_ringtonePath.$_fileExtension';
  }

  static const _fileExtension = 'm4a';

  static const mimeType = 'audio/mp4';

  /// True for user-added ringtones stored on device.
  final bool isCustom;

  /// Playback trim window in milliseconds for formats that can't be cut
  /// losslessly (e.g. mp3). Null means play the whole file. WAV ringtones
  /// are physically trimmed on import, so these stay null for them.
  final int? trimStartMs;
  final int? trimEndMs;

  bool get isBuiltin => _ringtonePath != null;

  @override
  List<Object?> get props => [
    id,
    name,
    _ringtonePath,
    isCustom,
    trimStartMs,
    trimEndMs,
  ];
}
