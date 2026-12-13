import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SnapWake'**
  String get appTitle;

  /// No description provided for @alarmsTitle.
  ///
  /// In en, this message translates to:
  /// **'Alarms'**
  String get alarmsTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @cameraTitle.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get cameraTitle;

  /// No description provided for @addAlarm.
  ///
  /// In en, this message translates to:
  /// **'Add alarm'**
  String get addAlarm;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageLabel;

  /// No description provided for @systemDefaultLanguage.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get systemDefaultLanguage;

  /// No description provided for @alarmDetails.
  ///
  /// In en, this message translates to:
  /// **'Alarm details'**
  String get alarmDetails;

  /// No description provided for @alarmLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get alarmLabel;

  /// No description provided for @alarmLabelHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Wake up'**
  String get alarmLabelHint;

  /// No description provided for @alarmTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get alarmTimeLabel;

  /// No description provided for @alarmTimeChangeHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to change the time'**
  String get alarmTimeChangeHint;

  /// No description provided for @alarmRepeatLabel.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get alarmRepeatLabel;

  /// No description provided for @alarmEnabledLabel.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get alarmEnabledLabel;

  /// No description provided for @alarmDoesNotRepeat.
  ///
  /// In en, this message translates to:
  /// **'Does not repeat'**
  String get alarmDoesNotRepeat;

  /// No description provided for @alarmEveryDay.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get alarmEveryDay;

  /// No description provided for @alarmWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Weekdays'**
  String get alarmWeekdays;

  /// No description provided for @saveAlarm.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveAlarm;

  /// No description provided for @deleteAlarm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteAlarm;

  /// No description provided for @deleteAlarmConfirmationDescription.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete the alarm.'**
  String get deleteAlarmConfirmationDescription;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @deferredLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this feature.'**
  String get deferredLoadFailed;

  /// No description provided for @newAlarm.
  ///
  /// In en, this message translates to:
  /// **'New alarm'**
  String get newAlarm;

  /// No description provided for @editAlarm.
  ///
  /// In en, this message translates to:
  /// **'Edit alarm'**
  String get editAlarm;

  /// No description provided for @noAlarmsTitle.
  ///
  /// In en, this message translates to:
  /// **'No alarms yet'**
  String get noAlarmsTitle;

  /// No description provided for @noAlarmsDescription.
  ///
  /// In en, this message translates to:
  /// **'Create your first alarm to get started.'**
  String get noAlarmsDescription;

  /// No description provided for @alarmLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load alarms.'**
  String get alarmLoadFailed;

  /// No description provided for @alarmSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the alarm.'**
  String get alarmSaveFailed;

  /// No description provided for @alarmDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the alarm.'**
  String get alarmDeleteFailed;

  /// No description provided for @alarmChallengesLabel.
  ///
  /// In en, this message translates to:
  /// **'Challenges'**
  String get alarmChallengesLabel;

  /// No description provided for @alarmChallengesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No challenges. You can stop the alarm directly.'**
  String get alarmChallengesEmpty;

  /// No description provided for @alarmAddChallenge.
  ///
  /// In en, this message translates to:
  /// **'Add challenge'**
  String get alarmAddChallenge;

  /// No description provided for @challengeScanObject.
  ///
  /// In en, this message translates to:
  /// **'Scan an object'**
  String get challengeScanObject;

  /// No description provided for @challengeScanObjectHint.
  ///
  /// In en, this message translates to:
  /// **'Show a specific object to the camera to stop the alarm'**
  String get challengeScanObjectHint;

  /// No description provided for @scanChallengeTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan an object'**
  String get scanChallengeTitle;

  /// No description provided for @scanChallengeNameHint.
  ///
  /// In en, this message translates to:
  /// **'Object name'**
  String get scanChallengeNameHint;

  /// No description provided for @scanRetake.
  ///
  /// In en, this message translates to:
  /// **'Retake photo'**
  String get scanRetake;

  /// No description provided for @scanUsePhoto.
  ///
  /// In en, this message translates to:
  /// **'Use photo'**
  String get scanUsePhoto;

  /// No description provided for @scanNoCamera.
  ///
  /// In en, this message translates to:
  /// **'No camera found.'**
  String get scanNoCamera;

  /// No description provided for @scanCameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Camera is not available.'**
  String get scanCameraUnavailable;

  /// No description provided for @scanClassifying.
  ///
  /// In en, this message translates to:
  /// **'Identifying object…'**
  String get scanClassifying;

  /// No description provided for @scanDetectedAs.
  ///
  /// In en, this message translates to:
  /// **'Detected object'**
  String get scanDetectedAs;

  /// No description provided for @scanCaptureFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not take the photo.'**
  String get scanCaptureFailed;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Camera is not available.'**
  String get cameraUnavailable;

  /// No description provided for @cameraCaptureFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not take the photo.'**
  String get cameraCaptureFailed;

  /// No description provided for @cameraClassifyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not analyze the photo.'**
  String get cameraClassifyFailed;

  /// No description provided for @cameraRetake.
  ///
  /// In en, this message translates to:
  /// **'Retake photo'**
  String get cameraRetake;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @themeModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeModeSystem;

  /// No description provided for @themeModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeModeLight;

  /// No description provided for @themeModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeModeDark;

  /// No description provided for @alarmWeekend.
  ///
  /// In en, this message translates to:
  /// **'Weekend'**
  String get alarmWeekend;

  /// No description provided for @alarmCountdownIn.
  ///
  /// In en, this message translates to:
  /// **'in {duration}'**
  String alarmCountdownIn(Object duration);

  /// No description provided for @challengePickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a challenge'**
  String get challengePickerTitle;

  /// No description provided for @challengePickerDescription.
  ///
  /// In en, this message translates to:
  /// **'Complete each challenge in the specified order to stop the alarm.'**
  String get challengePickerDescription;

  /// No description provided for @challengeHowItWorks.
  ///
  /// In en, this message translates to:
  /// **'How it works'**
  String get challengeHowItWorks;

  /// No description provided for @challengeStepCapture.
  ///
  /// In en, this message translates to:
  /// **'Take a reference photo of an object'**
  String get challengeStepCapture;

  /// No description provided for @challengeStepShow.
  ///
  /// In en, this message translates to:
  /// **'When the alarm rings, show the object to the camera'**
  String get challengeStepShow;

  /// No description provided for @challengeStepOrder.
  ///
  /// In en, this message translates to:
  /// **'All challenges must be completed in order'**
  String get challengeStepOrder;

  /// No description provided for @challengeScanDescription.
  ///
  /// In en, this message translates to:
  /// **'Take a photo of an object, then show it to the camera when the alarm rings.'**
  String get challengeScanDescription;

  /// No description provided for @challengeComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get challengeComingSoon;

  /// No description provided for @challengeMathTitle.
  ///
  /// In en, this message translates to:
  /// **'Solve a math problem'**
  String get challengeMathTitle;

  /// No description provided for @challengeMathDescription.
  ///
  /// In en, this message translates to:
  /// **'Solve a quick math problem to make sure you’re awake.'**
  String get challengeMathDescription;

  /// No description provided for @mathChallengeInstruction.
  ///
  /// In en, this message translates to:
  /// **'Solve the problem to continue'**
  String get mathChallengeInstruction;

  /// No description provided for @mathChallengeWrongAnswer.
  ///
  /// In en, this message translates to:
  /// **'Incorrect answer. Try this new problem:'**
  String get mathChallengeWrongAnswer;

  /// No description provided for @challengeShakeTitle.
  ///
  /// In en, this message translates to:
  /// **'Shake your phone'**
  String get challengeShakeTitle;

  /// No description provided for @challengeShakeDescription.
  ///
  /// In en, this message translates to:
  /// **'Shake your phone to stop the alarm.'**
  String get challengeShakeDescription;

  /// No description provided for @ringtonesTitle.
  ///
  /// In en, this message translates to:
  /// **'Ringtones'**
  String get ringtonesTitle;

  /// No description provided for @ringtoneDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get ringtoneDefault;

  /// No description provided for @ringtoneSetDefault.
  ///
  /// In en, this message translates to:
  /// **'Set as default'**
  String get ringtoneSetDefault;

  /// No description provided for @ringtonePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get ringtonePreview;

  /// No description provided for @ringtoneStopPreview.
  ///
  /// In en, this message translates to:
  /// **'Stop playback'**
  String get ringtoneStopPreview;

  /// No description provided for @ringtoneAdd.
  ///
  /// In en, this message translates to:
  /// **'Add ringtone'**
  String get ringtoneAdd;

  /// No description provided for @ringtonePickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Ringtone'**
  String get ringtonePickerTitle;

  /// No description provided for @ringtonePickerDefault.
  ///
  /// In en, this message translates to:
  /// **'Default ({name})'**
  String ringtonePickerDefault(Object name);

  /// No description provided for @ringtonePickerSettings.
  ///
  /// In en, this message translates to:
  /// **'Ringtone settings'**
  String get ringtonePickerSettings;

  /// No description provided for @alarmRingtoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Ringtone'**
  String get alarmRingtoneLabel;

  /// No description provided for @alarmVibrateLabel.
  ///
  /// In en, this message translates to:
  /// **'Vibration'**
  String get alarmVibrateLabel;

  /// No description provided for @alarmVibrationDescription.
  ///
  /// In en, this message translates to:
  /// **'Vibrate when the alarm rings'**
  String get alarmVibrationDescription;

  /// No description provided for @alarmFadeInLabel.
  ///
  /// In en, this message translates to:
  /// **'Gradually increase volume'**
  String get alarmFadeInLabel;

  /// No description provided for @settingsVibration.
  ///
  /// In en, this message translates to:
  /// **'Vibration'**
  String get settingsVibration;

  /// No description provided for @settingsRingtones.
  ///
  /// In en, this message translates to:
  /// **'Ringtones'**
  String get settingsRingtones;

  /// No description provided for @settingsRingtonesDescription.
  ///
  /// In en, this message translates to:
  /// **'Add and manage ringtones'**
  String get settingsRingtonesDescription;

  /// No description provided for @settingsDeleteAllAlarms.
  ///
  /// In en, this message translates to:
  /// **'Delete all alarms'**
  String get settingsDeleteAllAlarms;

  /// No description provided for @deleteAllAlarmsConfirmationDescription.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete all alarms.'**
  String get deleteAllAlarmsConfirmationDescription;

  /// No description provided for @ringtoneLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load ringtones.'**
  String get ringtoneLoadFailed;

  /// No description provided for @ringtoneAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add the ringtone.'**
  String get ringtoneAddFailed;

  /// No description provided for @ringtoneSectionBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'Built-in'**
  String get ringtoneSectionBuiltIn;

  /// No description provided for @ringtoneSectionCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get ringtoneSectionCustom;

  /// No description provided for @ringtoneSectionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No ringtones yet.'**
  String get ringtoneSectionEmpty;

  /// No description provided for @audioTrimPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get audioTrimPreview;

  /// No description provided for @audioTrimStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get audioTrimStop;

  /// No description provided for @audioTrimLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read this audio file.'**
  String get audioTrimLoadFailed;

  /// No description provided for @audioTrimFormatNote.
  ///
  /// In en, this message translates to:
  /// **'This format cannot be trimmed without quality loss. The selected portion will be used during playback.'**
  String get audioTrimFormatNote;

  /// No description provided for @alarmSoundLabel.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get alarmSoundLabel;

  /// No description provided for @alarmVibrationPatternLabel.
  ///
  /// In en, this message translates to:
  /// **'Vibration pattern'**
  String get alarmVibrationPatternLabel;

  /// No description provided for @vibrationPatternPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Vibration pattern'**
  String get vibrationPatternPickerTitle;

  /// No description provided for @vibrationPatternPickerSettings.
  ///
  /// In en, this message translates to:
  /// **'Vibration settings'**
  String get vibrationPatternPickerSettings;

  /// No description provided for @vibrationPatternsTitle.
  ///
  /// In en, this message translates to:
  /// **'Vibrations'**
  String get vibrationPatternsTitle;

  /// No description provided for @vibrationPatternAdd.
  ///
  /// In en, this message translates to:
  /// **'Add pattern'**
  String get vibrationPatternAdd;

  /// No description provided for @vibrationPatternNew.
  ///
  /// In en, this message translates to:
  /// **'New pattern'**
  String get vibrationPatternNew;

  /// No description provided for @vibrationPatternNameHint.
  ///
  /// In en, this message translates to:
  /// **'Pattern name'**
  String get vibrationPatternNameHint;

  /// No description provided for @vibrationPatternNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get vibrationPatternNameRequired;

  /// No description provided for @vibrationPatternAddSegment.
  ///
  /// In en, this message translates to:
  /// **'Add segment'**
  String get vibrationPatternAddSegment;

  /// No description provided for @vibrationSegmentBuzz.
  ///
  /// In en, this message translates to:
  /// **'Vibration'**
  String get vibrationSegmentBuzz;

  /// No description provided for @vibrationSegmentPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get vibrationSegmentPause;

  /// No description provided for @vibrationPatternTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get vibrationPatternTest;

  /// No description provided for @vibrationPatternSetDefault.
  ///
  /// In en, this message translates to:
  /// **'Set as default'**
  String get vibrationPatternSetDefault;

  /// No description provided for @vibrationPatternEmpty.
  ///
  /// In en, this message translates to:
  /// **'No custom patterns yet.'**
  String get vibrationPatternEmpty;

  /// No description provided for @settingsVibrations.
  ///
  /// In en, this message translates to:
  /// **'Vibrations'**
  String get settingsVibrations;

  /// No description provided for @settingsSoundAndVibration.
  ///
  /// In en, this message translates to:
  /// **'Sound & vibration'**
  String get settingsSoundAndVibration;

  /// No description provided for @settingsSoundAndVibrationDescription.
  ///
  /// In en, this message translates to:
  /// **'Default ringtone, vibration and custom patterns'**
  String get settingsSoundAndVibrationDescription;

  /// No description provided for @settingsAlarmFadeIn.
  ///
  /// In en, this message translates to:
  /// **'Gradually increase alarm volume'**
  String get settingsAlarmFadeIn;

  /// No description provided for @settingsAlarmFadeInDescription.
  ///
  /// In en, this message translates to:
  /// **'Alarms start at a low volume and gradually reach full volume'**
  String get settingsAlarmFadeInDescription;

  /// No description provided for @settingsVibrationPatternsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 pattern available} other{{count} patterns available}}'**
  String settingsVibrationPatternsCount(int count);

  /// No description provided for @settingsDangerZone.
  ///
  /// In en, this message translates to:
  /// **'Data & reset'**
  String get settingsDangerZone;

  /// No description provided for @settingsDeleteAllAlarmsDescription.
  ///
  /// In en, this message translates to:
  /// **'Permanently remove all saved alarms from this device.'**
  String get settingsDeleteAllAlarmsDescription;

  /// No description provided for @ringtoneDefaultSection.
  ///
  /// In en, this message translates to:
  /// **'Default ringtone'**
  String get ringtoneDefaultSection;

  /// No description provided for @ringtoneCustomEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Import MP3, WAV, M4A or OGG files and trim them for your alarms.'**
  String get ringtoneCustomEmptyDescription;

  /// No description provided for @ringtoneImporting.
  ///
  /// In en, this message translates to:
  /// **'Preparing ringtone…'**
  String get ringtoneImporting;

  /// No description provided for @deleteRingtoneConfirmationDescription.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete this custom ringtone.'**
  String get deleteRingtoneConfirmationDescription;

  /// No description provided for @vibrationEnabledTitle.
  ///
  /// In en, this message translates to:
  /// **'Alarm vibration'**
  String get vibrationEnabledTitle;

  /// No description provided for @vibrationEnabledDescription.
  ///
  /// In en, this message translates to:
  /// **'Vibrate the device when alarms ring'**
  String get vibrationEnabledDescription;

  /// No description provided for @vibrationDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Alarm vibration is off. Enable it to make your device vibrate when alarms ring.'**
  String get vibrationDisabledHint;

  /// No description provided for @vibrationCustomEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Create custom vibration patterns by combining vibrations and pauses.'**
  String get vibrationCustomEmptyDescription;

  /// No description provided for @vibrationPatternNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Pattern name'**
  String get vibrationPatternNameLabel;

  /// No description provided for @vibrationPatternPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Pattern timeline'**
  String get vibrationPatternPreviewLabel;

  /// No description provided for @vibrationPatternTotalDuration.
  ///
  /// In en, this message translates to:
  /// **'{ms} ms total'**
  String vibrationPatternTotalDuration(int ms);

  /// No description provided for @vibrationPatternStepCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 step} other{{count} steps}}'**
  String vibrationPatternStepCount(int count);

  /// No description provided for @vibrationPatternEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit pattern'**
  String get vibrationPatternEdit;

  /// No description provided for @vibrationPatternSegmentsLabel.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get vibrationPatternSegmentsLabel;

  /// No description provided for @vibrationPatternNeedBuzz.
  ///
  /// In en, this message translates to:
  /// **'Add at least one vibration lasting more than 0 ms.'**
  String get vibrationPatternNeedBuzz;

  /// No description provided for @vibrationPatternAddBuzz.
  ///
  /// In en, this message translates to:
  /// **'Add vibration'**
  String get vibrationPatternAddBuzz;

  /// No description provided for @vibrationPatternAddPause.
  ///
  /// In en, this message translates to:
  /// **'Add pause'**
  String get vibrationPatternAddPause;

  /// No description provided for @deleteVibrationConfirmationDescription.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete this vibration pattern.'**
  String get deleteVibrationConfirmationDescription;

  /// No description provided for @vibrationStepDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration (ms)'**
  String get vibrationStepDurationLabel;

  /// No description provided for @vibrationDurationMs.
  ///
  /// In en, this message translates to:
  /// **'{ms} ms'**
  String vibrationDurationMs(int ms);

  /// No description provided for @vibrationBuzzShort.
  ///
  /// In en, this message translates to:
  /// **'Vibrate for {ms} ms'**
  String vibrationBuzzShort(int ms);

  /// No description provided for @vibrationPauseShort.
  ///
  /// In en, this message translates to:
  /// **'Pause for {ms} ms'**
  String vibrationPauseShort(int ms);

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @cameraLiveStatus.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get cameraLiveStatus;

  /// No description provided for @cameraPausedStatus.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get cameraPausedStatus;

  /// No description provided for @cameraStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting camera…'**
  String get cameraStarting;

  /// No description provided for @cameraScanningHint.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at an object'**
  String get cameraScanningHint;

  /// No description provided for @cameraTopMatch.
  ///
  /// In en, this message translates to:
  /// **'Best match'**
  String get cameraTopMatch;

  /// No description provided for @cameraPredictionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Live detections'**
  String get cameraPredictionsLabel;

  /// No description provided for @cameraPauseDetection.
  ///
  /// In en, this message translates to:
  /// **'Pause detection'**
  String get cameraPauseDetection;

  /// No description provided for @cameraResumeDetection.
  ///
  /// In en, this message translates to:
  /// **'Resume detection'**
  String get cameraResumeDetection;

  /// No description provided for @cameraSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch camera'**
  String get cameraSwitch;

  /// No description provided for @cameraModelUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Object recognition is unavailable on this device.'**
  String get cameraModelUnavailable;

  /// No description provided for @scanMultiAngleStart.
  ///
  /// In en, this message translates to:
  /// **'Scan from multiple angles'**
  String get scanMultiAngleStart;

  /// No description provided for @scanMultiAngleProgress.
  ///
  /// In en, this message translates to:
  /// **'Angle {current} of {total}'**
  String scanMultiAngleProgress(int current, int total);

  /// No description provided for @scanMultiAngleHintStart.
  ///
  /// In en, this message translates to:
  /// **'Center the object in the frame and start scanning. Capture as many different angles as possible for better recognition.'**
  String get scanMultiAngleHintStart;

  /// No description provided for @scanMultiAngleHintMove.
  ///
  /// In en, this message translates to:
  /// **'Slowly rotate or tilt the object to capture another angle…'**
  String get scanMultiAngleHintMove;

  /// No description provided for @scanMultiAngleHintComplete.
  ///
  /// In en, this message translates to:
  /// **'Review the captured angles and test virtual lighting before saving.'**
  String get scanMultiAngleHintComplete;

  /// No description provided for @scanAngleCoverageMin.
  ///
  /// In en, this message translates to:
  /// **'{count}/{min} minimum'**
  String scanAngleCoverageMin(int count, int min);

  /// No description provided for @scanAngleCoverageGood.
  ///
  /// In en, this message translates to:
  /// **'Good ({count})'**
  String scanAngleCoverageGood(int count);

  /// No description provided for @scanAngleCoverageGreat.
  ///
  /// In en, this message translates to:
  /// **'Great ({count})'**
  String scanAngleCoverageGreat(int count);

  /// No description provided for @scanAngleCoverageMax.
  ///
  /// In en, this message translates to:
  /// **'Max ({count})'**
  String scanAngleCoverageMax(int count);

  /// No description provided for @scanDoneAction.
  ///
  /// In en, this message translates to:
  /// **'Done ({count})'**
  String scanDoneAction(int count);

  /// No description provided for @scanAddMoreAngles.
  ///
  /// In en, this message translates to:
  /// **'Add more angles'**
  String get scanAddMoreAngles;

  /// No description provided for @scanSaveObject.
  ///
  /// In en, this message translates to:
  /// **'Save object'**
  String get scanSaveObject;

  /// No description provided for @scanSavingEmbeddings.
  ///
  /// In en, this message translates to:
  /// **'Generating virtual lighting and angle variations…'**
  String get scanSavingEmbeddings;

  /// No description provided for @scanGuidanceMoveToNewAngle.
  ///
  /// In en, this message translates to:
  /// **'Rotate the object or move the camera to a new angle'**
  String get scanGuidanceMoveToNewAngle;

  /// No description provided for @scanEncourageMoreAngles.
  ///
  /// In en, this message translates to:
  /// **'Keep rotating to capture more angles ({current}/{max}), or tap Done.'**
  String scanEncourageMoreAngles(int current, int max);

  /// No description provided for @scanDefaultObjectName.
  ///
  /// In en, this message translates to:
  /// **'My object'**
  String get scanDefaultObjectName;

  /// No description provided for @scanVirtualLabTitle.
  ///
  /// In en, this message translates to:
  /// **'Virtual lighting & environment'**
  String get scanVirtualLabTitle;

  /// No description provided for @scanVirtualLabSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count} virtual lighting and background variations will be generated'**
  String scanVirtualLabSubtitle(int count);

  /// No description provided for @scanVirtualPresetOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get scanVirtualPresetOriginal;

  /// No description provided for @scanVirtualPresetDim.
  ///
  /// In en, this message translates to:
  /// **'Dim room'**
  String get scanVirtualPresetDim;

  /// No description provided for @scanVirtualPresetLowLight.
  ///
  /// In en, this message translates to:
  /// **'Low light'**
  String get scanVirtualPresetLowLight;

  /// No description provided for @scanVirtualPresetBright.
  ///
  /// In en, this message translates to:
  /// **'Bright'**
  String get scanVirtualPresetBright;

  /// No description provided for @scanVirtualPresetWarm.
  ///
  /// In en, this message translates to:
  /// **'Warm light'**
  String get scanVirtualPresetWarm;

  /// No description provided for @scanVirtualPresetCool.
  ///
  /// In en, this message translates to:
  /// **'Cool light'**
  String get scanVirtualPresetCool;

  /// No description provided for @scanVirtualPresetShadow.
  ///
  /// In en, this message translates to:
  /// **'Side shadow'**
  String get scanVirtualPresetShadow;

  /// No description provided for @scanVirtualPresetIsolated.
  ///
  /// In en, this message translates to:
  /// **'New background'**
  String get scanVirtualPresetIsolated;

  /// No description provided for @scanVirtualBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get scanVirtualBrightness;

  /// No description provided for @scanVirtualColorTemp.
  ///
  /// In en, this message translates to:
  /// **'Color temperature'**
  String get scanVirtualColorTemp;

  /// No description provided for @scanVirtualDirectional.
  ///
  /// In en, this message translates to:
  /// **'Side light'**
  String get scanVirtualDirectional;

  /// No description provided for @scanVirtualBgIsolation.
  ///
  /// In en, this message translates to:
  /// **'Background isolation'**
  String get scanVirtualBgIsolation;

  /// No description provided for @scanVirtualZoom.
  ///
  /// In en, this message translates to:
  /// **'Distance / zoom'**
  String get scanVirtualZoom;

  /// No description provided for @scanVirtualReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get scanVirtualReset;

  /// No description provided for @scanVerifyDarkHint.
  ///
  /// In en, this message translates to:
  /// **'Too dark — point toward a little more light'**
  String get scanVerifyDarkHint;

  /// No description provided for @scanAngleFront.
  ///
  /// In en, this message translates to:
  /// **'Front view'**
  String get scanAngleFront;

  /// No description provided for @scanAngleLeft.
  ///
  /// In en, this message translates to:
  /// **'Turn slightly left'**
  String get scanAngleLeft;

  /// No description provided for @scanAngleRight.
  ///
  /// In en, this message translates to:
  /// **'Turn slightly right'**
  String get scanAngleRight;

  /// No description provided for @scanAngleTop.
  ///
  /// In en, this message translates to:
  /// **'View from slightly above'**
  String get scanAngleTop;

  /// No description provided for @scanCaptureManual.
  ///
  /// In en, this message translates to:
  /// **'Capture angle'**
  String get scanCaptureManual;

  /// No description provided for @scanRetakeAll.
  ///
  /// In en, this message translates to:
  /// **'Scan again'**
  String get scanRetakeAll;

  /// No description provided for @scanShotsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 angle} other{{count} angles}}'**
  String scanShotsCount(int count);

  /// No description provided for @scanVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify object'**
  String get scanVerifyTitle;

  /// No description provided for @scanVerifyLookingFor.
  ///
  /// In en, this message translates to:
  /// **'Show: {name}'**
  String scanVerifyLookingFor(String name);

  /// No description provided for @scanVerifyPositionHint.
  ///
  /// In en, this message translates to:
  /// **'Align the object within the frame. Verification is automatic.'**
  String get scanVerifyPositionHint;

  /// No description provided for @scanVerifyAlmostThere.
  ///
  /// In en, this message translates to:
  /// **'Hold still… verifying object'**
  String get scanVerifyAlmostThere;

  /// No description provided for @scanVerifyMatched.
  ///
  /// In en, this message translates to:
  /// **'Object verified!'**
  String get scanVerifyMatched;

  /// No description provided for @scanVerifyTestAction.
  ///
  /// In en, this message translates to:
  /// **'Test scan'**
  String get scanVerifyTestAction;

  /// No description provided for @scanVerifySuccessMessage.
  ///
  /// In en, this message translates to:
  /// **'Object recognized!'**
  String get scanVerifySuccessMessage;

  /// No description provided for @scanVerifyEmbeddingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Object matching is unavailable on this device.'**
  String get scanVerifyEmbeddingUnavailable;

  /// No description provided for @scanGuidanceHoldSteady.
  ///
  /// In en, this message translates to:
  /// **'Hold the object steady within the frame…'**
  String get scanGuidanceHoldSteady;

  /// No description provided for @scanGuidanceMoveHorizontally.
  ///
  /// In en, this message translates to:
  /// **'Move the camera left or right'**
  String get scanGuidanceMoveHorizontally;

  /// No description provided for @scanGuidanceMoveVertically.
  ///
  /// In en, this message translates to:
  /// **'Tilt or raise the camera slightly'**
  String get scanGuidanceMoveVertically;

  /// No description provided for @scanGuidanceAngleTooSimilar.
  ///
  /// In en, this message translates to:
  /// **'Angle too similar — change the viewing angle a little more'**
  String get scanGuidanceAngleTooSimilar;

  /// No description provided for @scanGuidanceDarkFrame.
  ///
  /// In en, this message translates to:
  /// **'Frame is too dark — aim at a lit object'**
  String get scanGuidanceDarkFrame;

  /// No description provided for @scanRecognitionUncertain.
  ///
  /// In en, this message translates to:
  /// **'Object recognition may be unreliable. Try better lighting or a clearer view.'**
  String get scanRecognitionUncertain;

  /// No description provided for @scanTooManyObjectsTitle.
  ///
  /// In en, this message translates to:
  /// **'Too many saved objects'**
  String get scanTooManyObjectsTitle;

  /// No description provided for @scanTooManyObjectsMessage.
  ///
  /// In en, this message translates to:
  /// **'You have many registered objects. This may slow down verification and make objects harder to find. Consider removing unused objects in settings.'**
  String get scanTooManyObjectsMessage;

  /// No description provided for @scanTooManyObjectsContinue.
  ///
  /// In en, this message translates to:
  /// **'Scan anyway'**
  String get scanTooManyObjectsContinue;

  /// No description provided for @challengePickObjectTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose an object'**
  String get challengePickObjectTitle;

  /// No description provided for @challengePickObjectDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose a saved object or scan a new one.'**
  String get challengePickObjectDescription;

  /// No description provided for @challengeScanNewObject.
  ///
  /// In en, this message translates to:
  /// **'Scan new object'**
  String get challengeScanNewObject;

  /// No description provided for @challengeScanNewObjectHint.
  ///
  /// In en, this message translates to:
  /// **'Capture multiple angles with the camera'**
  String get challengeScanNewObjectHint;

  /// No description provided for @challengeRegisteredObjectsLabel.
  ///
  /// In en, this message translates to:
  /// **'Registered objects'**
  String get challengeRegisteredObjectsLabel;

  /// No description provided for @alarmRingingTitle.
  ///
  /// In en, this message translates to:
  /// **'Alarm ringing'**
  String get alarmRingingTitle;

  /// No description provided for @alarmRingingScanPrompt.
  ///
  /// In en, this message translates to:
  /// **'Scan your registered object to stop the alarm.'**
  String get alarmRingingScanPrompt;

  /// No description provided for @alarmRingingMathPrompt.
  ///
  /// In en, this message translates to:
  /// **'Solve the math problem to stop the alarm.'**
  String get alarmRingingMathPrompt;

  /// No description provided for @alarmRingingStartScan.
  ///
  /// In en, this message translates to:
  /// **'Scan object'**
  String get alarmRingingStartScan;

  /// No description provided for @alarmRingingStartMath.
  ///
  /// In en, this message translates to:
  /// **'Solve math problem'**
  String get alarmRingingStartMath;

  /// No description provided for @alarmRingingDismiss.
  ///
  /// In en, this message translates to:
  /// **'Stop alarm'**
  String get alarmRingingDismiss;

  /// No description provided for @alarmRingingChallengeStep.
  ///
  /// In en, this message translates to:
  /// **'Challenge {current} of {total}'**
  String alarmRingingChallengeStep(int current, int total);

  /// No description provided for @permissionsRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Alarm permissions required'**
  String get permissionsRequiredTitle;

  /// No description provided for @permissionsRequiredDescription.
  ///
  /// In en, this message translates to:
  /// **'Alarms may not work properly without the following permissions: {items}.'**
  String permissionsRequiredDescription(String items);

  /// No description provided for @permissionsFixAction.
  ///
  /// In en, this message translates to:
  /// **'Manage permissions'**
  String get permissionsFixAction;

  /// No description provided for @permissionsNotNowAction.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get permissionsNotNowAction;

  /// No description provided for @permissionItemNotifications.
  ///
  /// In en, this message translates to:
  /// **'notifications'**
  String get permissionItemNotifications;

  /// No description provided for @permissionItemExactAlarms.
  ///
  /// In en, this message translates to:
  /// **'exact alarm scheduling'**
  String get permissionItemExactAlarms;

  /// No description provided for @permissionItemFullScreenIntent.
  ///
  /// In en, this message translates to:
  /// **'full-screen alerts'**
  String get permissionItemFullScreenIntent;

  /// No description provided for @permissionItemBatteryOptimization.
  ///
  /// In en, this message translates to:
  /// **'unrestricted battery usage'**
  String get permissionItemBatteryOptimization;

  /// No description provided for @permissionItemCamera.
  ///
  /// In en, this message translates to:
  /// **'camera access'**
  String get permissionItemCamera;

  /// No description provided for @cameraPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Allow camera access to scan objects.'**
  String get cameraPermissionRequired;

  /// No description provided for @cameraGrantAccess.
  ///
  /// In en, this message translates to:
  /// **'Allow camera access'**
  String get cameraGrantAccess;

  /// No description provided for @alarmRequiresPermissions.
  ///
  /// In en, this message translates to:
  /// **'Enable the missing permissions to activate this alarm.'**
  String get alarmRequiresPermissions;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
