import 'package:ai_alarm/features/alarm/data/services/alarm_scheduler/src/alarm_platform_bridge.dart';

/// Coordinates native alarm ringing audio (`STREAM_ALARM` foreground service on
/// Android, `AVAudioSession` `.playback` looping player on iOS).
class AlarmAudioService {
  AlarmAudioService(this._scheduler);

  final AlarmScheduler _scheduler;

  Future<bool> startRingingAudio({required String alarmId, String? soundId}) {
    return _scheduler.startRingingAudio(alarmId: alarmId, soundId: soundId);
  }

  Future<bool> stopRingingAudio({required String alarmId}) {
    return _scheduler.stopRingingAudio(alarmId: alarmId);
  }

  Future<bool> completeAlarmChallenge({required String alarmId}) {
    return _scheduler.completeAlarmChallenge(alarmId: alarmId);
  }
}
