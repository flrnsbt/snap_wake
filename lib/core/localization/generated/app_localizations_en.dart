// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'AI Alarm';

  @override
  String get alarmsTitle => 'Alarms';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get cameraTitle => 'Camera';

  @override
  String get addAlarm => 'Add alarm';

  @override
  String get languageLabel => 'Language';

  @override
  String get systemDefaultLanguage => 'System default';

  @override
  String get alarmDetails => 'Alarm details';

  @override
  String get alarmLabel => 'Label';

  @override
  String get alarmLabelHint => 'e.g. Wake up';

  @override
  String get alarmTimeLabel => 'Time';

  @override
  String get alarmRepeatLabel => 'Repeat';

  @override
  String get alarmEnabledLabel => 'Enabled';

  @override
  String get alarmDoesNotRepeat => 'Does not repeat';

  @override
  String get alarmEveryDay => 'Every day';

  @override
  String get alarmWeekdays => 'Weekdays';

  @override
  String get saveAlarm => 'Save';

  @override
  String get deleteAlarm => 'Delete';

  @override
  String get deleteAlarmConfirmationDescription =>
      'This will permanently delete the alarm.';

  @override
  String get cancel => 'Cancel';

  @override
  String get retry => 'Retry';

  @override
  String get newAlarm => 'New alarm';

  @override
  String get editAlarm => 'Edit alarm';

  @override
  String get noAlarmsTitle => 'No alarms yet';

  @override
  String get noAlarmsDescription => 'Create your first alarm to get started.';

  @override
  String get alarmLoadFailed => 'Could not load alarms.';

  @override
  String get alarmSaveFailed => 'Could not save the alarm.';

  @override
  String get alarmDeleteFailed => 'Could not delete the alarm.';

  @override
  String get alarmChallengesLabel => 'Challenges';

  @override
  String get alarmChallengesEmpty =>
      'No challenges. The alarm can be snoozed freely.';

  @override
  String get alarmAddChallenge => 'Add challenge';

  @override
  String get challengeScanObject => 'Scan an object';

  @override
  String get challengeScanObjectHint =>
      'Show a specific item to the camera to snooze';

  @override
  String get scanChallengeTitle => 'Scan object';

  @override
  String get scanChallengeNameHint => 'Name this object';

  @override
  String get scanRetake => 'Retake';

  @override
  String get scanUsePhoto => 'Use photo';

  @override
  String get scanNoCamera => 'No camera found.';

  @override
  String get scanCameraUnavailable => 'Camera is not available.';

  @override
  String get scanClassifying => 'Identifying object…';

  @override
  String get scanDetectedAs => 'Looks like';

  @override
  String get scanCaptureFailed => 'Could not take the photo.';

  @override
  String get cameraUnavailable => 'Camera is not available.';

  @override
  String get cameraCaptureFailed => 'Could not take the photo.';

  @override
  String get cameraClassifyFailed => 'Could not analyze the photo.';

  @override
  String get cameraRetake => 'Retake';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get themeModeSystem => 'System';

  @override
  String get themeModeLight => 'Light';

  @override
  String get themeModeDark => 'Dark';

  @override
  String get alarmWeekend => 'Weekend';

  @override
  String alarmCountdownIn(Object duration) {
    return 'in $duration';
  }

  @override
  String get challengePickerTitle => 'Choose a challenge';

  @override
  String get challengePickerDescription =>
      'Challenges must all be completed, in order, before the alarm can be snoozed.';

  @override
  String get challengeHowItWorks => 'How it works';

  @override
  String get challengeStepCapture => 'Capture a reference photo of any object';

  @override
  String get challengeStepShow =>
      'When the alarm rings, show the object to the camera';

  @override
  String get challengeStepOrder => 'All challenges must be completed in order';

  @override
  String get challengeScanDescription =>
      'Capture a photo of an object. At alarm time you must show that object to the camera.';

  @override
  String get challengeComingSoon => 'Coming soon';

  @override
  String get challengeMathTitle => 'Solve a math problem';

  @override
  String get challengeMathDescription =>
      'Answer a quick calculation to prove you\'re awake.';

  @override
  String get challengeShakeTitle => 'Shake to dismiss';

  @override
  String get challengeShakeDescription =>
      'Shake the phone to snooze the alarm.';

  @override
  String get ringtonesTitle => 'Ringtones';

  @override
  String get ringtoneDefault => 'Default';

  @override
  String get ringtoneSetDefault => 'Set as default';

  @override
  String get ringtonePreview => 'Preview';

  @override
  String get ringtoneStopPreview => 'Stop preview';

  @override
  String get ringtoneAdd => 'Add ringtone';

  @override
  String get ringtonePickerTitle => 'Ringtone';

  @override
  String ringtonePickerDefault(Object name) {
    return 'Default ($name)';
  }

  @override
  String get alarmRingtoneLabel => 'Ringtone';

  @override
  String get alarmVibrateLabel => 'Vibrate';

  @override
  String get alarmVibrationDescription => 'Vibrate while the alarm rings';

  @override
  String get settingsVibration => 'Vibration';

  @override
  String get settingsRingtones => 'Ringtones';

  @override
  String get settingsRingtonesDescription => 'Manage and add ringtones';

  @override
  String get settingsDeleteAllAlarms => 'Delete all alarms';

  @override
  String get deleteAllAlarmsConfirmationDescription =>
      'This will permanently delete all alarms.';

  @override
  String get ringtoneLoadFailed => 'Could not load ringtones.';

  @override
  String get ringtoneAddFailed => 'Could not add the ringtone.';

  @override
  String get ringtoneSectionBuiltIn => 'Built-in';

  @override
  String get ringtoneSectionCustom => 'Added by you';

  @override
  String get ringtoneSectionEmpty => 'Nothing here yet.';

  @override
  String get audioTrimPreview => 'Preview';

  @override
  String get audioTrimStop => 'Stop';

  @override
  String get audioTrimLoadFailed => 'Could not read this audio file.';

  @override
  String get audioTrimFormatNote =>
      'This format can\'t be cut losslessly — the trim is applied when the ringtone plays.';

  @override
  String get alarmSoundLabel => 'Sound';

  @override
  String get alarmVibrationPatternLabel => 'Vibration pattern';

  @override
  String get vibrationPatternPickerTitle => 'Vibration pattern';

  @override
  String get vibrationPatternsTitle => 'Vibrations';

  @override
  String get vibrationPatternAdd => 'Add pattern';

  @override
  String get vibrationPatternNew => 'New pattern';

  @override
  String get vibrationPatternNameHint => 'Pattern name';

  @override
  String get vibrationPatternNameRequired => 'Enter a name.';

  @override
  String get vibrationPatternAddSegment => 'Add segment';

  @override
  String get vibrationSegmentBuzz => 'Buzz';

  @override
  String get vibrationSegmentPause => 'Pause';

  @override
  String get vibrationPatternTest => 'Test';

  @override
  String get vibrationPatternEmpty => 'No custom patterns yet.';

  @override
  String get settingsVibrations => 'Vibrations';
}
