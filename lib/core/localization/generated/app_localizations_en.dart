// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SnapWake';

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
  String get alarmTimeChangeHint => 'Tap to change the time';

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
  String get deferredLoadFailed => 'Could not load this feature.';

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
  String get mathChallengeInstruction => 'Solve the problem to continue';

  @override
  String get mathChallengeWrongAnswer => 'Incorrect — here\'s a new problem:';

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
  String get ringtonePickerSettings => 'Ringtone Settings';

  @override
  String get alarmRingtoneLabel => 'Ringtone';

  @override
  String get alarmVibrateLabel => 'Vibrate';

  @override
  String get alarmVibrationDescription => 'Vibrate while the alarm rings';

  @override
  String get alarmFadeInLabel => 'Fade in volume';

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
  String get vibrationPatternPickerSettings => 'Vibration Settings';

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
  String get vibrationPatternSetDefault => 'Set as default';

  @override
  String get vibrationPatternEmpty => 'No custom patterns yet.';

  @override
  String get settingsVibrations => 'Vibrations';

  @override
  String get settingsSoundAndVibration => 'Sound & Vibration';

  @override
  String get settingsSoundAndVibrationDescription =>
      'Default alarm tone, haptics, and custom patterns';

  @override
  String get settingsAlarmFadeIn => 'Fade in alarm volume';

  @override
  String get settingsAlarmFadeInDescription =>
      'Alarms start quietly and ramp up to full volume';

  @override
  String settingsVibrationPatternsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count patterns available',
      one: '1 pattern available',
    );
    return '$_temp0';
  }

  @override
  String get settingsDangerZone => 'Data & Reset';

  @override
  String get settingsDeleteAllAlarmsDescription =>
      'Permanently remove all saved alarms from this device.';

  @override
  String get ringtoneDefaultSection => 'Active default';

  @override
  String get ringtoneCustomEmptyDescription =>
      'Import MP3, WAV, M4A, or OGG audio and trim it for your alarms.';

  @override
  String get ringtoneImporting => 'Preparing ringtone…';

  @override
  String get deleteRingtoneConfirmationDescription =>
      'This will permanently delete this custom ringtone.';

  @override
  String get vibrationEnabledTitle => 'Alarm vibration';

  @override
  String get vibrationEnabledDescription =>
      'Vibrate the device when alarms ring';

  @override
  String get vibrationDisabledHint =>
      'Alarm vibration is currently off. Turn it on to feel alarms when they ring.';

  @override
  String get vibrationCustomEmptyDescription =>
      'Create custom buzz and pause rhythms for your alarms.';

  @override
  String get vibrationPatternNameLabel => 'Pattern name';

  @override
  String get vibrationPatternPreviewLabel => 'Pattern timeline';

  @override
  String vibrationPatternTotalDuration(int ms) {
    return '$ms ms total';
  }

  @override
  String vibrationPatternStepCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count steps',
      one: '1 step',
    );
    return '$_temp0';
  }

  @override
  String get vibrationPatternEdit => 'Edit pattern';

  @override
  String get vibrationPatternSegmentsLabel => 'Steps';

  @override
  String get vibrationPatternNeedBuzz =>
      'Add at least one buzz step with duration above 0 ms.';

  @override
  String get vibrationPatternAddBuzz => 'Add buzz';

  @override
  String get vibrationPatternAddPause => 'Add pause';

  @override
  String get deleteVibrationConfirmationDescription =>
      'This will permanently delete this vibration pattern.';

  @override
  String get vibrationStepDurationLabel => 'Duration (ms)';

  @override
  String vibrationDurationMs(int ms) {
    return '$ms ms';
  }

  @override
  String vibrationBuzzShort(int ms) {
    return 'Buzz ${ms}ms';
  }

  @override
  String vibrationPauseShort(int ms) {
    return 'Pause ${ms}ms';
  }

  @override
  String get close => 'Close';

  @override
  String get cameraLiveStatus => 'Live';

  @override
  String get cameraPausedStatus => 'Paused';

  @override
  String get cameraStarting => 'Starting camera…';

  @override
  String get cameraScanningHint => 'Point the camera at an object';

  @override
  String get cameraTopMatch => 'Top match';

  @override
  String get cameraPredictionsLabel => 'Live detections';

  @override
  String get cameraPauseDetection => 'Pause detection';

  @override
  String get cameraResumeDetection => 'Resume detection';

  @override
  String get cameraSwitch => 'Switch camera';

  @override
  String get cameraModelUnavailable =>
      'Object recognition is unavailable on this device.';

  @override
  String get scanMultiAngleStart => 'Start multi-angle scan';

  @override
  String scanMultiAngleProgress(int current, int total) {
    return 'Angle $current of $total';
  }

  @override
  String get scanMultiAngleHintStart =>
      'Center your item inside the frame, then start. Capture as many angles as possible for best recognition.';

  @override
  String get scanMultiAngleHintMove =>
      'Slowly turn or tilt the object for the next angle…';

  @override
  String get scanMultiAngleHintComplete =>
      'Review angles & test virtual lighting before saving.';

  @override
  String scanAngleCoverageMin(int count, int min) {
    return '$count/$min min';
  }

  @override
  String scanAngleCoverageGood(int count) {
    return 'Good ($count)';
  }

  @override
  String scanAngleCoverageGreat(int count) {
    return 'Great ($count)';
  }

  @override
  String scanAngleCoverageMax(int count) {
    return 'Max ($count)';
  }

  @override
  String scanDoneAction(int count) {
    return 'Done ($count)';
  }

  @override
  String get scanAddMoreAngles => 'Add angles';

  @override
  String get scanSaveObject => 'Save object';

  @override
  String get scanSavingEmbeddings => 'Generating virtual lighting & angles…';

  @override
  String get scanGuidanceMoveToNewAngle =>
      'Rotate or move around to a new angle';

  @override
  String scanEncourageMoreAngles(int current, int max) {
    return 'Nice! Keep turning for more angles ($current/$max) or tap Done.';
  }

  @override
  String get scanDefaultObjectName => 'My object';

  @override
  String get scanVirtualLabTitle => 'Virtual light & environment';

  @override
  String scanVirtualLabSubtitle(int count) {
    return '$count virtual lighting & background variations will be trained';
  }

  @override
  String get scanVirtualPresetOriginal => 'Original';

  @override
  String get scanVirtualPresetDim => 'Dim room';

  @override
  String get scanVirtualPresetLowLight => 'Low light';

  @override
  String get scanVirtualPresetBright => 'Bright';

  @override
  String get scanVirtualPresetWarm => 'Warm lamp';

  @override
  String get scanVirtualPresetCool => 'Cool light';

  @override
  String get scanVirtualPresetShadow => 'Side shadow';

  @override
  String get scanVirtualPresetIsolated => 'New background';

  @override
  String get scanVirtualBrightness => 'Brightness';

  @override
  String get scanVirtualColorTemp => 'Color temp';

  @override
  String get scanVirtualDirectional => 'Side light';

  @override
  String get scanVirtualBgIsolation => 'Background isolation';

  @override
  String get scanVirtualZoom => 'Distance / zoom';

  @override
  String get scanVirtualReset => 'Reset';

  @override
  String get scanVerifyDarkHint =>
      'Too dark — point toward a little more light';

  @override
  String get scanAngleFront => 'Front view';

  @override
  String get scanAngleLeft => 'Turn slightly left';

  @override
  String get scanAngleRight => 'Turn slightly right';

  @override
  String get scanAngleTop => 'Tilt from slightly above';

  @override
  String get scanCaptureManual => 'Capture angle';

  @override
  String get scanRetakeAll => 'Rescan';

  @override
  String scanShotsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count angles',
      one: '1 angle',
    );
    return '$_temp0';
  }

  @override
  String get scanVerifyTitle => 'Verify object';

  @override
  String scanVerifyLookingFor(String name) {
    return 'Show: $name';
  }

  @override
  String get scanVerifyPositionHint =>
      'Align the object inside the frame — checking automatically';

  @override
  String get scanVerifyAlmostThere => 'Hold steady… matching';

  @override
  String get scanVerifyMatched => 'Object verified!';

  @override
  String get scanVerifyTestAction => 'Test scan';

  @override
  String get scanVerifySuccessMessage => 'Object matched successfully!';

  @override
  String get scanVerifyEmbeddingUnavailable =>
      'Object matching is unavailable on this device.';

  @override
  String get scanGuidanceHoldSteady => 'Hold steady inside the frame…';

  @override
  String get scanGuidanceMoveHorizontally =>
      'Move horizontally (left or right)';

  @override
  String get scanGuidanceMoveVertically =>
      'Tilt or raise camera slightly above';

  @override
  String get scanGuidanceAngleTooSimilar =>
      'Angle looks too similar — move a bit further';

  @override
  String get scanGuidanceDarkFrame => 'Frame is too dark — aim at a lit object';

  @override
  String get scanRecognitionUncertain =>
      'Couldn\'t identify this object clearly — recognition may be unreliable. Try better lighting or a clearer view.';

  @override
  String get scanTooManyObjectsTitle => 'Many objects registered';

  @override
  String get scanTooManyObjectsMessage =>
      'You already have a lot of registered scan objects. Verification can slow down and the picker gets crowded — consider deleting unused ones in settings.';

  @override
  String get scanTooManyObjectsContinue => 'Scan anyway';

  @override
  String get challengePickObjectTitle => 'Choose an object';

  @override
  String get challengePickObjectDescription =>
      'Reuse a registered item or scan a new one with the camera.';

  @override
  String get challengeScanNewObject => 'Scan new object';

  @override
  String get challengeScanNewObjectHint =>
      'Capture multiple angles with the camera';

  @override
  String get challengeRegisteredObjectsLabel => 'Registered objects';

  @override
  String get alarmRingingTitle => 'Alarm ringing';

  @override
  String get alarmRingingScanPrompt =>
      'Scan your registered object to stop the alarm.';

  @override
  String get alarmRingingMathPrompt =>
      'Solve the math problem to stop the alarm.';

  @override
  String get alarmRingingStartScan => 'Scan object to stop';

  @override
  String get alarmRingingStartMath => 'Solve to stop';

  @override
  String get alarmRingingDismiss => 'Dismiss alarm';

  @override
  String alarmRingingChallengeStep(int current, int total) {
    return 'Challenge $current of $total';
  }

  @override
  String get permissionsRequiredTitle => 'Alarm permissions needed';

  @override
  String permissionsRequiredDescription(String items) {
    return 'These permissions are turned off, so alarms may not ring properly: $items.';
  }

  @override
  String get permissionsFixAction => 'Fix permissions';

  @override
  String get permissionsNotNowAction => 'Not now';

  @override
  String get permissionItemNotifications => 'notifications';

  @override
  String get permissionItemExactAlarms => 'exact alarms';

  @override
  String get permissionItemFullScreenIntent => 'full-screen alerts';

  @override
  String get permissionItemBatteryOptimization =>
      'battery optimization exemption';

  @override
  String get permissionItemCamera => 'camera access';

  @override
  String get cameraPermissionRequired =>
      'Camera access is turned off. Enable it to use the camera.';

  @override
  String get cameraGrantAccess => 'Enable camera access';

  @override
  String get alarmRequiresPermissions =>
      'Enable the missing permissions to activate this alarm.';
}
