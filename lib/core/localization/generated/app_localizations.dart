import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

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
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Alarm'**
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
  /// **'Label'**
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
  /// **'No challenges. The alarm can be snoozed freely.'**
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
  /// **'Show a specific item to the camera to snooze'**
  String get challengeScanObjectHint;

  /// No description provided for @scanChallengeTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan object'**
  String get scanChallengeTitle;

  /// No description provided for @scanChallengeNameHint.
  ///
  /// In en, this message translates to:
  /// **'Name this object'**
  String get scanChallengeNameHint;

  /// No description provided for @scanRetake.
  ///
  /// In en, this message translates to:
  /// **'Retake'**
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
  /// **'Looks like'**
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
  /// **'Retake'**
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
  /// **'Challenges must all be completed, in order, before the alarm can be snoozed.'**
  String get challengePickerDescription;

  /// No description provided for @challengeHowItWorks.
  ///
  /// In en, this message translates to:
  /// **'How it works'**
  String get challengeHowItWorks;

  /// No description provided for @challengeStepCapture.
  ///
  /// In en, this message translates to:
  /// **'Capture a reference photo of any object'**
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
  /// **'Capture a photo of an object. At alarm time you must show that object to the camera.'**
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
  /// **'Answer a quick calculation to prove you\'re awake.'**
  String get challengeMathDescription;

  /// No description provided for @challengeShakeTitle.
  ///
  /// In en, this message translates to:
  /// **'Shake to dismiss'**
  String get challengeShakeTitle;

  /// No description provided for @challengeShakeDescription.
  ///
  /// In en, this message translates to:
  /// **'Shake the phone to snooze the alarm.'**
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
  /// **'Stop preview'**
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

  /// No description provided for @alarmRingtoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Ringtone'**
  String get alarmRingtoneLabel;

  /// No description provided for @alarmVibrateLabel.
  ///
  /// In en, this message translates to:
  /// **'Vibrate'**
  String get alarmVibrateLabel;

  /// No description provided for @alarmVibrationDescription.
  ///
  /// In en, this message translates to:
  /// **'Vibrate while the alarm rings'**
  String get alarmVibrationDescription;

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
  /// **'Manage and add ringtones'**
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
  /// **'Added by you'**
  String get ringtoneSectionCustom;

  /// No description provided for @ringtoneSectionEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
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
  /// **'This format can\'t be cut losslessly — the trim is applied when the ringtone plays.'**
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
  /// **'Buzz'**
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
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
