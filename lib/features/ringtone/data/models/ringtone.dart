import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// A selectable alarm sound.
///
/// Built-in ringtones ship as bundled assets ([assetPath]); custom ringtones
/// added by the user are stored as raw audio bytes by the repository and
/// have neither [assetPath] nor [isBundled] set.
class Ringtone extends Equatable {
  const Ringtone({
    required this.id,
    required this.name,
    this._assetPath,
    this.isCustom = false,
    this.trimStartMs,
    this.trimEndMs,
  });

  final String id;
  final String name;

  /// Bundled asset path (e.g. `assets/ringtones/loud_alarm`) for built-ins.
  final String? _assetPath;

  String? get assetPath {
    if (_assetPath == null) return null;
    return '$_assetPath.$_fileExtension';
  }

  static const _fileExtension = 'audio';

  static final mimeType = kIsWeb
      ? 'audio/mp4'
      : switch (defaultTargetPlatform) {
          TargetPlatform.android => 'audio/ogg',
          TargetPlatform.iOS => 'audio/mp4',
          _ => throw UnimplementedError(),
        };

  /// True for user-added ringtones stored on device.
  final bool isCustom;

  /// Playback trim window in milliseconds for formats that can't be cut
  /// losslessly (e.g. mp3). Null means play the whole file. WAV ringtones
  /// are physically trimmed on import, so these stay null for them.
  final int? trimStartMs;
  final int? trimEndMs;

  bool get isBundled => _assetPath != null;

  @override
  List<Object?> get props => [
    id,
    name,
    _assetPath,
    isCustom,
    trimStartMs,
    trimEndMs,
  ];
}
