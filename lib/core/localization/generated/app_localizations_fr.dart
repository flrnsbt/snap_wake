// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'SnapWake';

  @override
  String get alarmsTitle => 'Alarmes';

  @override
  String get settingsTitle => 'Réglages';

  @override
  String get cameraTitle => 'Appareil photo';

  @override
  String get addAlarm => 'Ajouter une alarme';

  @override
  String get languageLabel => 'Langue';

  @override
  String get systemDefaultLanguage => 'Langue du système';

  @override
  String get alarmDetails => 'Détails de l\'alarme';

  @override
  String get alarmLabel => 'Libellé';

  @override
  String get alarmLabelHint => 'ex. Réveil';

  @override
  String get alarmTimeLabel => 'Heure';

  @override
  String get alarmTimeChangeHint => 'Touchez pour changer l\'heure';

  @override
  String get alarmRepeatLabel => 'Répétition';

  @override
  String get alarmEnabledLabel => 'Activée';

  @override
  String get alarmDoesNotRepeat => 'Ne se répète pas';

  @override
  String get alarmEveryDay => 'Tous les jours';

  @override
  String get alarmWeekdays => 'Semaine';

  @override
  String get saveAlarm => 'Enregistrer';

  @override
  String get deleteAlarm => 'Supprimer';

  @override
  String get deleteAlarmConfirmationDescription =>
      'Cette action supprimera définitivement l\'alarme.';

  @override
  String get cancel => 'Annuler';

  @override
  String get retry => 'Réessayer';

  @override
  String get deferredLoadFailed =>
      'Impossible de charger cette fonctionnalité.';

  @override
  String get newAlarm => 'Nouvelle alarme';

  @override
  String get editAlarm => 'Modifier l\'alarme';

  @override
  String get noAlarmsTitle => 'Aucune alarme';

  @override
  String get noAlarmsDescription =>
      'Créez votre première alarme pour commencer.';

  @override
  String get alarmLoadFailed => 'Impossible de charger les alarmes.';

  @override
  String get alarmSaveFailed => 'Impossible d\'enregistrer l\'alarme.';

  @override
  String get alarmDeleteFailed => 'Impossible de supprimer l\'alarme.';

  @override
  String get alarmChallengesLabel => 'Défis';

  @override
  String get alarmChallengesEmpty =>
      'Aucun défi. L\'alarme peut être reportée librement.';

  @override
  String get alarmAddChallenge => 'Ajouter un défi';

  @override
  String get challengeScanObject => 'Scanner un objet';

  @override
  String get challengeScanObjectHint =>
      'Montrez un objet précis à l\'appareil photo pour reporter';

  @override
  String get scanChallengeTitle => 'Scanner un objet';

  @override
  String get scanChallengeNameHint => 'Nommez cet objet';

  @override
  String get scanRetake => 'Reprendre';

  @override
  String get scanUsePhoto => 'Utiliser la photo';

  @override
  String get scanNoCamera => 'Aucun appareil photo trouvé.';

  @override
  String get scanCameraUnavailable =>
      'L\'appareil photo n\'est pas disponible.';

  @override
  String get scanClassifying => 'Identification de l\'objet…';

  @override
  String get scanDetectedAs => 'Ressemble à';

  @override
  String get scanCaptureFailed => 'Impossible de prendre la photo.';

  @override
  String get cameraUnavailable => 'L\'appareil photo n\'est pas disponible.';

  @override
  String get cameraCaptureFailed => 'Impossible de prendre la photo.';

  @override
  String get cameraClassifyFailed => 'Impossible d\'analyser la photo.';

  @override
  String get cameraRetake => 'Reprendre';

  @override
  String get settingsAppearance => 'Apparence';

  @override
  String get themeModeSystem => 'Système';

  @override
  String get themeModeLight => 'Clair';

  @override
  String get themeModeDark => 'Sombre';

  @override
  String get alarmWeekend => 'Week-end';

  @override
  String alarmCountdownIn(Object duration) {
    return 'dans $duration';
  }

  @override
  String get challengePickerTitle => 'Choisissez un défi';

  @override
  String get challengePickerDescription =>
      'Tous les défis doivent être réussis, dans l\'ordre, avant de pouvoir reporter l\'alarme.';

  @override
  String get challengeHowItWorks => 'Comment ça marche';

  @override
  String get challengeStepCapture =>
      'Prenez une photo de référence d\'un objet';

  @override
  String get challengeStepShow =>
      'Quand l\'alarme sonne, montrez l\'objet à l\'appareil photo';

  @override
  String get challengeStepOrder =>
      'Tous les défis doivent être réussis dans l\'ordre';

  @override
  String get challengeScanDescription =>
      'Prenez une photo d\'un objet. À l\'heure de l\'alarme, vous devrez montrer cet objet à l\'appareil photo.';

  @override
  String get challengeComingSoon => 'Bientôt disponible';

  @override
  String get challengeMathTitle => 'Résoudre un problème de maths';

  @override
  String get challengeMathDescription =>
      'Répondez à un calcul rapide pour prouver que vous êtes réveillé.';

  @override
  String get mathChallengeInstruction => 'Résolvez le problème pour continuer';

  @override
  String get mathChallengeWrongAnswer =>
      'Incorrect — voici un nouveau problème :';

  @override
  String get challengeShakeTitle => 'Secouer pour fermer';

  @override
  String get challengeShakeDescription =>
      'Secouez le téléphone pour reporter l\'alarme.';

  @override
  String get ringtonesTitle => 'Sonneries';

  @override
  String get ringtoneDefault => 'Par défaut';

  @override
  String get ringtoneSetDefault => 'Définir par défaut';

  @override
  String get ringtonePreview => 'Écouter';

  @override
  String get ringtoneStopPreview => 'Arrêter l\'aperçu';

  @override
  String get ringtoneAdd => 'Ajouter une sonnerie';

  @override
  String get ringtonePickerTitle => 'Sonnerie';

  @override
  String ringtonePickerDefault(Object name) {
    return 'Par défaut ($name)';
  }

  @override
  String get ringtonePickerSettings => 'Paramètres des sonneries';

  @override
  String get alarmRingtoneLabel => 'Sonnerie';

  @override
  String get alarmVibrateLabel => 'Vibrer';

  @override
  String get alarmVibrationDescription => 'Vibre pendant que l\'alarme sonne';

  @override
  String get alarmFadeInLabel => 'Volume progressif';

  @override
  String get settingsVibration => 'Vibration';

  @override
  String get settingsRingtones => 'Sonneries';

  @override
  String get settingsRingtonesDescription => 'Gérez et ajoutez des sonneries';

  @override
  String get settingsDeleteAllAlarms => 'Supprimer toutes les alarmes';

  @override
  String get deleteAllAlarmsConfirmationDescription =>
      'Cette action supprimera définitivement toutes les alarmes.';

  @override
  String get ringtoneLoadFailed => 'Impossible de charger les sonneries.';

  @override
  String get ringtoneAddFailed => 'Impossible d\'ajouter la sonnerie.';

  @override
  String get ringtoneSectionBuiltIn => 'Intégrées';

  @override
  String get ringtoneSectionCustom => 'Ajoutées par vous';

  @override
  String get ringtoneSectionEmpty => 'Rien ici pour le moment.';

  @override
  String get audioTrimPreview => 'Aperçu';

  @override
  String get audioTrimStop => 'Arrêter';

  @override
  String get audioTrimLoadFailed => 'Impossible de lire ce fichier audio.';

  @override
  String get audioTrimFormatNote =>
      'Ce format ne peut pas être coupé sans perte — la coupe est appliquée à la lecture.';

  @override
  String get alarmSoundLabel => 'Son';

  @override
  String get alarmVibrationPatternLabel => 'Modèle de vibration';

  @override
  String get vibrationPatternPickerTitle => 'Modèle de vibration';

  @override
  String get vibrationPatternPickerSettings => 'Paramètres des vibrations';

  @override
  String get vibrationPatternsTitle => 'Vibrations';

  @override
  String get vibrationPatternAdd => 'Ajouter un modèle';

  @override
  String get vibrationPatternNew => 'Nouveau modèle';

  @override
  String get vibrationPatternNameHint => 'Nom du modèle';

  @override
  String get vibrationPatternNameRequired => 'Entrez un nom.';

  @override
  String get vibrationPatternAddSegment => 'Ajouter une étape';

  @override
  String get vibrationSegmentBuzz => 'Vibration';

  @override
  String get vibrationSegmentPause => 'Pause';

  @override
  String get vibrationPatternTest => 'Tester';

  @override
  String get vibrationPatternSetDefault => 'Définir par défaut';

  @override
  String get vibrationPatternEmpty => 'Aucun modèle personnalisé.';

  @override
  String get settingsVibrations => 'Vibrations';

  @override
  String get settingsSoundAndVibration => 'Son et vibration';

  @override
  String get settingsSoundAndVibrationDescription =>
      'Son d\'alarme par défaut, retour haptique et modèles personnalisés';

  @override
  String get settingsAlarmFadeIn => 'Volume progressif des alarmes';

  @override
  String get settingsAlarmFadeInDescription =>
      'Les alarmes démarrent doucement et montent en volume';

  @override
  String settingsVibrationPatternsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modèles disponibles',
      one: '1 modèle disponible',
    );
    return '$_temp0';
  }

  @override
  String get settingsDangerZone => 'Données et réinitialisation';

  @override
  String get settingsDeleteAllAlarmsDescription =>
      'Supprime définitivement toutes les alarmes enregistrées sur cet appareil.';

  @override
  String get ringtoneDefaultSection => 'Par défaut actif';

  @override
  String get ringtoneCustomEmptyDescription =>
      'Importez des fichiers audio MP3, WAV, M4A ou OGG et coupez-les pour vos alarmes.';

  @override
  String get ringtoneImporting => 'Préparation de la sonnerie…';

  @override
  String get deleteRingtoneConfirmationDescription =>
      'Cette action supprimera définitivement cette sonnerie.';

  @override
  String get vibrationEnabledTitle => 'Vibration des alarmes';

  @override
  String get vibrationEnabledDescription =>
      'Fait vibrer l\'appareil quand les alarmes sonnent';

  @override
  String get vibrationDisabledHint =>
      'La vibration des alarmes est désactivée. Activez-la pour sentir les alarmes.';

  @override
  String get vibrationCustomEmptyDescription =>
      'Créez des rythmes de vibrations et de pauses pour vos alarmes.';

  @override
  String get vibrationPatternNameLabel => 'Nom du modèle';

  @override
  String get vibrationPatternPreviewLabel => 'Chronologie du modèle';

  @override
  String vibrationPatternTotalDuration(int ms) {
    return '$ms ms au total';
  }

  @override
  String vibrationPatternStepCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count étapes',
      one: '1 étape',
    );
    return '$_temp0';
  }

  @override
  String get vibrationPatternEdit => 'Modifier le modèle';

  @override
  String get vibrationPatternSegmentsLabel => 'Étapes';

  @override
  String get vibrationPatternNeedBuzz =>
      'Ajoutez au moins une étape de vibration d\'une durée supérieure à 0 ms.';

  @override
  String get vibrationPatternAddBuzz => 'Ajouter une vibration';

  @override
  String get vibrationPatternAddPause => 'Ajouter une pause';

  @override
  String get deleteVibrationConfirmationDescription =>
      'Cette action supprimera définitivement ce modèle de vibration.';

  @override
  String get vibrationStepDurationLabel => 'Durée (ms)';

  @override
  String vibrationDurationMs(int ms) {
    return '$ms ms';
  }

  @override
  String vibrationBuzzShort(int ms) {
    return 'Vibration ${ms}ms';
  }

  @override
  String vibrationPauseShort(int ms) {
    return 'Pause ${ms}ms';
  }

  @override
  String get close => 'Fermer';

  @override
  String get cameraLiveStatus => 'En direct';

  @override
  String get cameraPausedStatus => 'En pause';

  @override
  String get cameraStarting => 'Démarrage de l\'appareil photo…';

  @override
  String get cameraScanningHint => 'Pointez l\'appareil photo vers un objet';

  @override
  String get cameraTopMatch => 'Meilleure correspondance';

  @override
  String get cameraPredictionsLabel => 'Détections en direct';

  @override
  String get cameraPauseDetection => 'Mettre la détection en pause';

  @override
  String get cameraResumeDetection => 'Reprendre la détection';

  @override
  String get cameraSwitch => 'Changer d\'appareil photo';

  @override
  String get cameraModelUnavailable =>
      'La reconnaissance d\'objets n\'est pas disponible sur cet appareil.';

  @override
  String get scanMultiAngleStart => 'Démarrer le scan multi-angles';

  @override
  String scanMultiAngleProgress(int current, int total) {
    return 'Angle $current sur $total';
  }

  @override
  String get scanMultiAngleHintStart =>
      'Centrez l\'objet dans le cadre puis démarrez. Capturez un maximum d\'angles pour une reconnaissance parfaite.';

  @override
  String get scanMultiAngleHintMove =>
      'Tournez ou inclinez lentement l\'objet pour l\'angle suivant…';

  @override
  String get scanMultiAngleHintComplete =>
      'Vérifiez les angles et testez l\'éclairage virtuel avant d\'enregistrer.';

  @override
  String scanAngleCoverageMin(int count, int min) {
    return '$count/$min min';
  }

  @override
  String scanAngleCoverageGood(int count) {
    return 'Bien ($count)';
  }

  @override
  String scanAngleCoverageGreat(int count) {
    return 'Super ($count)';
  }

  @override
  String scanAngleCoverageMax(int count) {
    return 'Max ($count)';
  }

  @override
  String scanDoneAction(int count) {
    return 'Terminer ($count)';
  }

  @override
  String get scanAddMoreAngles => 'Ajouter';

  @override
  String get scanSaveObject => 'Enregistrer l\'objet';

  @override
  String get scanSavingEmbeddings => 'Génération des variantes virtuelles…';

  @override
  String get scanGuidanceMoveToNewAngle =>
      'Tournez ou déplacez vers un nouvel angle';

  @override
  String scanEncourageMoreAngles(int current, int max) {
    return 'Parfait ! Continuez sous d\'autres angles ($current/$max) ou validez.';
  }

  @override
  String get scanDefaultObjectName => 'Mon objet';

  @override
  String get scanVirtualLabTitle => 'Éclairage & environnement virtuels';

  @override
  String scanVirtualLabSubtitle(int count) {
    return '$count variations virtuelles d\'éclairage et de décor seront générées';
  }

  @override
  String get scanVirtualPresetOriginal => 'Original';

  @override
  String get scanVirtualPresetDim => 'Pièce sombre';

  @override
  String get scanVirtualPresetLowLight => 'Faible lumière';

  @override
  String get scanVirtualPresetBright => 'Lumineux';

  @override
  String get scanVirtualPresetWarm => 'Lampe chaude';

  @override
  String get scanVirtualPresetCool => 'Lumière froide';

  @override
  String get scanVirtualPresetShadow => 'Ombre latérale';

  @override
  String get scanVirtualPresetIsolated => 'Fond isolé';

  @override
  String get scanVirtualBrightness => 'Luminosité';

  @override
  String get scanVirtualColorTemp => 'Température';

  @override
  String get scanVirtualDirectional => 'Éclairage latéral';

  @override
  String get scanVirtualBgIsolation => 'Isolation du fond';

  @override
  String get scanVirtualZoom => 'Distance / zoom';

  @override
  String get scanVirtualReset => 'Réinitialiser';

  @override
  String get scanVerifyDarkHint => 'Trop sombre — éclairez légèrement l\'objet';

  @override
  String get scanAngleFront => 'Vue de face';

  @override
  String get scanAngleLeft => 'Tournez légèrement à gauche';

  @override
  String get scanAngleRight => 'Tournez légèrement à droite';

  @override
  String get scanAngleTop => 'Inclinez depuis légèrement au-dessus';

  @override
  String get scanCaptureManual => 'Capturer l\'angle';

  @override
  String get scanRetakeAll => 'Recommencer';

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
  String get scanVerifyTitle => 'Vérifier l\'objet';

  @override
  String scanVerifyLookingFor(String name) {
    return 'Montrez : $name';
  }

  @override
  String get scanVerifyPositionHint =>
      'Alignez l\'objet dans le cadre — vérification automatique';

  @override
  String get scanVerifyAlmostThere => 'Restez stable… comparaison en cours';

  @override
  String get scanVerifyMatched => 'Objet vérifié !';

  @override
  String get scanVerifyTestAction => 'Tester le scan';

  @override
  String get scanVerifySuccessMessage => 'Objet reconnu avec succès !';

  @override
  String get scanVerifyEmbeddingUnavailable =>
      'La reconnaissance d\'objets n\'est pas disponible sur cet appareil.';

  @override
  String get scanGuidanceHoldSteady => 'Restez stable dans le cadre…';

  @override
  String get scanGuidanceMoveHorizontally =>
      'Déplacez-vous horizontalement (gauche ou droite)';

  @override
  String get scanGuidanceMoveVertically =>
      'Inclinez ou surélevez légèrement l\'appareil';

  @override
  String get scanGuidanceAngleTooSimilar =>
      'L\'angle semble trop similaire — éloignez-vous un peu plus';

  @override
  String get scanGuidanceDarkFrame =>
      'L\'image est trop sombre — visez un objet éclairé';

  @override
  String get scanRecognitionUncertain =>
      'Impossible d\'identifier cet objet clairement — la reconnaissance risque d\'être peu fiable. Essayez un meilleur éclairage ou une vue plus nette.';

  @override
  String get scanTooManyObjectsTitle => 'Beaucoup d\'objets enregistrés';

  @override
  String get scanTooManyObjectsMessage =>
      'Vous avez déjà beaucoup d\'objets scannés enregistrés. La vérification peut ralentir et la liste devient encombrée — pensez à supprimer ceux qui ne servent plus dans les réglages.';

  @override
  String get scanTooManyObjectsContinue => 'Scanner quand même';

  @override
  String get challengePickObjectTitle => 'Choisissez un objet';

  @override
  String get challengePickObjectDescription =>
      'Réutilisez un objet enregistré ou scannez-en un nouveau avec l\'appareil photo.';

  @override
  String get challengeScanNewObject => 'Scanner un nouvel objet';

  @override
  String get challengeScanNewObjectHint =>
      'Capturez plusieurs angles avec l\'appareil photo';

  @override
  String get challengeRegisteredObjectsLabel => 'Objets enregistrés';

  @override
  String get alarmRingingTitle => 'Alarme en cours';

  @override
  String get alarmRingingScanPrompt =>
      'Scannez votre objet enregistré pour arrêter l\'alarme.';

  @override
  String get alarmRingingMathPrompt =>
      'Résolvez le problème de maths pour arrêter l\'alarme.';

  @override
  String get alarmRingingStartScan => 'Scanner pour arrêter';

  @override
  String get alarmRingingStartMath => 'Résoudre pour arrêter';

  @override
  String get alarmRingingDismiss => 'Fermer l\'alarme';

  @override
  String alarmRingingChallengeStep(int current, int total) {
    return 'Défi $current sur $total';
  }

  @override
  String get permissionsRequiredTitle => 'Autorisations d\'alarme requises';

  @override
  String permissionsRequiredDescription(String items) {
    return 'Ces autorisations sont désactivées, les alarmes risquent de ne pas sonner correctement : $items.';
  }

  @override
  String get permissionsFixAction => 'Réactiver';

  @override
  String get permissionsNotNowAction => 'Plus tard';

  @override
  String get permissionItemNotifications => 'notifications';

  @override
  String get permissionItemExactAlarms => 'alarmes exactes';

  @override
  String get permissionItemFullScreenIntent => 'alertes plein écran';

  @override
  String get permissionItemBatteryOptimization =>
      'exemption d\'optimisation de la batterie';

  @override
  String get permissionItemCamera => 'accès à l\'appareil photo';

  @override
  String get cameraPermissionRequired =>
      'L\'accès à l\'appareil photo est désactivé. Activez-le pour utiliser l\'appareil photo.';

  @override
  String get cameraGrantAccess => 'Autoriser l\'appareil photo';

  @override
  String get alarmRequiresPermissions =>
      'Activez les autorisations manquantes pour activer cette alarme.';
}
