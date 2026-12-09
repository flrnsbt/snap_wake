import 'package:equatable/equatable.dart';

/// A selectable alarm sound.
///
/// Built-in ringtones ship as bundled assets ([assetPath]); custom ringtones
/// added by the user are stored as raw audio bytes by the repository and
/// have neither [assetPath] nor [isBundled] set.
class Ringtone extends Equatable {
  const Ringtone({
    required this.id,
    required this.name,
    this.assetPath,
    this.isCustom = false,
    this.trimStartMs,
    this.trimEndMs,
  });

  final String id;
  final String name;

  /// Bundled asset path (e.g. `assets/ringtones/loud_alarm.mp3`) for built-ins.
  final String? assetPath;

  /// True for user-added ringtones stored on device.
  final bool isCustom;

  /// Playback trim window in milliseconds for formats that can't be cut
  /// losslessly (e.g. mp3). Null means play the whole file. WAV ringtones
  /// are physically trimmed on import, so these stay null for them.
  final int? trimStartMs;
  final int? trimEndMs;

  bool get isBundled => assetPath != null;

  @override
  List<Object?> get props => [
    id,
    name,
    assetPath,
    isCustom,
    trimStartMs,
    trimEndMs,
  ];
}
