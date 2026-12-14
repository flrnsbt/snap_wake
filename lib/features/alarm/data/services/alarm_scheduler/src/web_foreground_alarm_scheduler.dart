import 'dart:async';
import 'dart:js_interop';

import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/repositories/alarm_preferences_repository.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/foreground_alarm_scheduler.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

class _WebAlarmAudio {
  _WebAlarmAudio(this._ringtones, this._preferences) {
    // Resume inside a browser gesture event, including while a challenge is open.
    final listener = ((web.Event _) => unawaited(_unlock())).toJS;
    web.document.addEventListener('click', listener, true.toJS);
    web.document.addEventListener('keydown', listener, true.toJS);
  }

  final RingtoneRepository _ringtones;
  final AlarmPreferencesRepository _preferences;
  web.AudioContext? _context;
  web.AudioBufferSourceNode? _source;
  web.GainNode? _gain;
  AlarmConfig? _alarm;
  int _playbackRevision = 0;

  Future<void> _unlock() async {
    try {
      final starting = _context == null;
      final context = _context ??= web.AudioContext();
      if (context.state != 'running') await context.resume().toDart;
      if (_alarm case final alarm? when starting) {
        await play(alarm);
      }
    } catch (error) {
      debugPrint('Could not enable web alarm audio: $error');
    }
  }

  Future<void> play(AlarmConfig alarm) async {
    stop();
    _alarm = alarm;
    final context = _context;
    if (context == null) return;
    final revision = _playbackRevision;
    try {
      final ringtones = await _ringtones.getRingtones();
      final defaultId = await _ringtones.getDefaultRingtoneID();
      final fallback = ringtones
          .where((ringtone) => ringtone.isBundled)
          .firstOrNull;
      final selected = ringtones
          .where((ringtone) => ringtone.id == (alarm.ringtoneId ?? defaultId))
          .firstOrNull;
      for (final ringtone in {?selected, ?fallback}) {
        if (revision != _playbackRevision) return;
        try {
          final buffer = await _decode(context, ringtone);
          if (revision != _playbackRevision || web.document.hidden) return;
          final gain = context.createGain();
          if (alarm.fadeIn || _preferences.fadeInEnabled) {
            gain.gain.setValueAtTime(0.1, context.currentTime);
            gain.gain.linearRampToValueAtTime(1, context.currentTime + 8);
          }
          gain.connect(context.destination);
          _gain = gain;

          final source = context.createBufferSource()
            ..buffer = buffer
            ..loop = true;
          if (ringtone.isCustom) {
            source.loopStart = (ringtone.trimStartMs ?? 0) / 1000;
            source.loopEnd = (ringtone.trimEndMs ?? 0) / 1000;
          }
          source.connect(gain);
          source.start(0, source.loopStart);
          _source = source;
          return;
        } catch (error) {
          debugPrint('Could not play web ringtone ${ringtone.id}: $error');
          _gain?.disconnect();
          _gain = null;
        }
      }
    } catch (error) {
      debugPrint('Could not load web alarm audio: $error');
    }
  }

  Future<web.AudioBuffer> _decode(
    web.AudioContext context,
    Ringtone ringtone,
  ) async {
    final bytes = await _ringtones.audioBytes(ringtone);
    // Decoding takes ownership of the JS buffer. Keep repository data intact.
    return context
        .decodeAudioData(Uint8List.fromList(bytes).buffer.toJS)
        .toDart;
  }

  void stop() {
    _playbackRevision++;
    _alarm = null;
    _source?.stop();
    _source?.disconnect();
    _source = null;
    _gain?.disconnect();
    _gain = null;
  }
}

WebForegroundAlarmScheduler createAlarmScheduler({
  RingtoneRepository? ringtones,
  AlarmPreferencesRepository? preferences,
  PermissionService? permissionService,
  VibrationRepository? vibrationRepository,
  Future<String?> Function(String? soundId)? customSoundPathResolver,
}) {
  final audio = _WebAlarmAudio(ringtones!, preferences!);
  final scheduler = WebForegroundAlarmScheduler(
    play: audio.play,
    stop: audio.stop,
    isVisible: () => !web.document.hidden,
  );
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) => scheduler.visibilityChanged()).toJS,
  );
  return scheduler;
}
