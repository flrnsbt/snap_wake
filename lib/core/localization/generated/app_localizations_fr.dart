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
  String get cameraTitle => 'Caméra';

  @override
  String get addAlarm => 'Ajouter une alarme';

  @override
  String get languageLabel => 'Langue';

  @override
  String get systemDefaultLanguage => 'Langue du système';

  @override
  String get alarmDetails => 'Détails de l’alarme';

  @override
  String get alarmLabel => 'Nom';

  @override
  String get alarmLabelHint => 'Ex. : Réveil';

  @override
  String get alarmTimeLabel => 'Heure';

  @override
  String get alarmTimeChangeHint => 'Touchez pour changer l’heure';

  @override
  String get alarmRepeatLabel => 'Répétition';

  @override
  String get alarmEnabledLabel => 'Activée';

  @override
  String get alarmDoesNotRepeat => 'Sans répétition';

  @override
  String get alarmEveryDay => 'Tous les jours';

  @override
  String get alarmWeekdays => 'Du lundi au vendredi';

  @override
  String get saveAlarm => 'Enregistrer';

  @override
  String get deleteAlarm => 'Supprimer';

  @override
  String get deleteAlarmConfirmationDescription =>
      'Cette action supprimera définitivement l’alarme.';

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
  String get editAlarm => 'Modifier l’alarme';

  @override
  String get noAlarmsTitle => 'Aucune alarme';

  @override
  String get noAlarmsDescription => 'Ajoutez votre première alarme.';

  @override
  String get alarmLoadFailed => 'Impossible de charger les alarmes.';

  @override
  String get alarmSaveFailed => 'Impossible d’enregistrer l’alarme.';

  @override
  String get alarmDeleteFailed => 'Impossible de supprimer l’alarme.';

  @override
  String get alarmChallengesLabel => 'Défis';

  @override
  String get alarmChallengesEmpty =>
      'Aucun défi à relever. Vous pouvez arrêter l’alarme sans défi.';

  @override
  String get alarmAddChallenge => 'Ajouter un défi';

  @override
  String get challengeScanObject => 'Scanner un objet';

  @override
  String get challengeScanObjectHint =>
      'Montrez un objet précis à la caméra pour arrêter l’alarme';

  @override
  String get scanChallengeTitle => 'Scanner un objet';

  @override
  String get scanChallengeNameHint => 'Nom de l’objet';

  @override
  String get scanRetake => 'Reprendre la photo';

  @override
  String get scanUsePhoto => 'Utiliser la photo';

  @override
  String get scanNoCamera => 'Aucune caméra détectée.';

  @override
  String get scanCameraUnavailable => 'La caméra n’est pas disponible.';

  @override
  String get scanClassifying => 'Identification de l’objet…';

  @override
  String get scanDetectedAs => 'Objet détecté';

  @override
  String get scanCaptureFailed => 'Impossible de prendre la photo.';

  @override
  String get cameraUnavailable => 'La caméra n’est pas disponible.';

  @override
  String get cameraCaptureFailed => 'Impossible de prendre la photo.';

  @override
  String get cameraClassifyFailed => 'Impossible d’analyser la photo.';

  @override
  String get cameraRetake => 'Reprendre la photo';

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
  String get challengePickerTitle => 'Choisir un défi';

  @override
  String get challengePickerDescription =>
      'Réussissez tous les défis dans l’ordre pour arrêter l’alarme.';

  @override
  String get challengeHowItWorks => 'Comment ça marche';

  @override
  String get challengeStepCapture => 'Prenez une photo de référence d’un objet';

  @override
  String get challengeStepShow =>
      'Lorsque l’alarme sonne, montrez l’objet à la caméra';

  @override
  String get challengeStepOrder =>
      'Tous les défis doivent être réussis dans l’ordre';

  @override
  String get challengeScanDescription =>
      'Prenez un objet en photo, puis montrez-le à la caméra lorsque l’alarme sonne.';

  @override
  String get challengeComingSoon => 'Bientôt disponible';

  @override
  String get challengeMathTitle => 'Faire un calcul';

  @override
  String get challengeMathDescription =>
      'Faites un calcul rapide pour vous assurer d’être bien réveillé.';

  @override
  String get mathChallengeInstruction => 'Résolvez le calcul pour continuer';

  @override
  String get mathChallengeWrongAnswer =>
      'Réponse incorrecte. Essayez ce nouveau calcul :';

  @override
  String get challengeShakeTitle => 'Secouer le téléphone';

  @override
  String get challengeShakeDescription =>
      'Secouez votre téléphone pour arrêter l’alarme.';

  @override
  String get ringtonesTitle => 'Sonneries';

  @override
  String get ringtoneDefault => 'Par défaut';

  @override
  String get ringtoneSetDefault => 'Définir par défaut';

  @override
  String get ringtonePreview => 'Écouter';

  @override
  String get ringtoneStopPreview => 'Arrêter la lecture';

  @override
  String get ringtoneAdd => 'Ajouter une sonnerie';

  @override
  String get ringtonePickerTitle => 'Sonnerie';

  @override
  String ringtonePickerDefault(Object name) {
    return 'Par défaut ($name)';
  }

  @override
  String get ringtonePickerSettings => 'Réglages des sonneries';

  @override
  String get alarmRingtoneLabel => 'Sonnerie';

  @override
  String get alarmVibrateLabel => 'Vibration';

  @override
  String get alarmVibrationDescription =>
      'Faire vibrer l’appareil lorsque l’alarme sonne';

  @override
  String get alarmFadeInLabel => 'Augmentation progressive du volume';

  @override
  String get settingsVibration => 'Vibration';

  @override
  String get settingsRingtones => 'Sonneries';

  @override
  String get settingsRingtonesDescription => 'Ajoutez et gérez vos sonneries';

  @override
  String get settingsDeleteAllAlarms => 'Supprimer toutes les alarmes';

  @override
  String get deleteAllAlarmsConfirmationDescription =>
      'Cette action supprimera définitivement toutes les alarmes.';

  @override
  String get ringtoneLoadFailed => 'Impossible de charger les sonneries.';

  @override
  String get ringtoneAddFailed => 'Impossible d’ajouter la sonnerie.';

  @override
  String get ringtoneSectionBuiltIn => 'Intégrées';

  @override
  String get ringtoneSectionCustom => 'Personnalisées';

  @override
  String get ringtoneSectionEmpty => 'Aucune sonnerie pour le moment.';

  @override
  String get audioTrimPreview => 'Écouter';

  @override
  String get audioTrimStop => 'Arrêter';

  @override
  String get audioTrimLoadFailed => 'Impossible de lire ce fichier audio.';

  @override
  String get audioTrimFormatNote =>
      'Ce format ne peut pas être découpé sans perte de qualité. Seul le passage sélectionné sera lu.';

  @override
  String get alarmSoundLabel => 'Son';

  @override
  String get alarmVibrationPatternLabel => 'Rythme de vibration';

  @override
  String get vibrationPatternPickerTitle => 'Rythme de vibration';

  @override
  String get vibrationPatternPickerSettings => 'Réglages des vibrations';

  @override
  String get vibrationPatternsTitle => 'Vibrations';

  @override
  String get vibrationPatternAdd => 'Ajouter un rythme';

  @override
  String get vibrationPatternNew => 'Nouveau rythme';

  @override
  String get vibrationPatternNameHint => 'Nom du rythme';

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
  String get vibrationPatternEmpty => 'Aucun rythme personnalisé.';

  @override
  String get settingsVibrations => 'Vibrations';

  @override
  String get settingsSoundAndVibration => 'Son et vibrations';

  @override
  String get settingsSoundAndVibrationDescription =>
      'Sonnerie par défaut, vibrations et rythmes personnalisés';

  @override
  String get settingsAlarmFadeIn => 'Augmentation progressive du volume';

  @override
  String get settingsAlarmFadeInDescription =>
      'Les alarmes commencent à faible volume, puis atteignent progressivement le volume maximal';

  @override
  String settingsVibrationPatternsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rythmes disponibles',
      one: '1 rythme disponible',
    );
    return '$_temp0';
  }

  @override
  String get settingsDangerZone => 'Données et réinitialisation';

  @override
  String get settingsDeleteAllAlarmsDescription =>
      'Supprime définitivement toutes les alarmes enregistrées sur cet appareil.';

  @override
  String get ringtoneDefaultSection => 'Sonnerie par défaut';

  @override
  String get ringtoneCustomEmptyDescription =>
      'Importez des fichiers MP3, WAV, M4A ou OGG et sélectionnez le passage à utiliser comme sonnerie.';

  @override
  String get ringtoneImporting => 'Préparation de la sonnerie…';

  @override
  String get deleteRingtoneConfirmationDescription =>
      'Cette action supprimera définitivement cette sonnerie.';

  @override
  String get vibrationEnabledTitle => 'Vibration des alarmes';

  @override
  String get vibrationEnabledDescription =>
      'Fait vibrer l’appareil quand les alarmes sonnent';

  @override
  String get vibrationDisabledHint =>
      'Les vibrations sont désactivées. Activez-les pour faire vibrer votre appareil lorsque les alarmes sonnent.';

  @override
  String get vibrationCustomEmptyDescription =>
      'Créez des rythmes personnalisés en alternant vibrations et pauses.';

  @override
  String get vibrationPatternNameLabel => 'Nom du rythme';

  @override
  String get vibrationPatternPreviewLabel => 'Séquence de vibrations';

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
  String get vibrationPatternEdit => 'Modifier le rythme';

  @override
  String get vibrationPatternSegmentsLabel => 'Étapes';

  @override
  String get vibrationPatternNeedBuzz =>
      'Ajoutez au moins une vibration d’une durée supérieure à 0 ms.';

  @override
  String get vibrationPatternAddBuzz => 'Ajouter une vibration';

  @override
  String get vibrationPatternAddPause => 'Ajouter une pause';

  @override
  String get deleteVibrationConfirmationDescription =>
      'Cette action supprimera définitivement ce rythme de vibration.';

  @override
  String get vibrationStepDurationLabel => 'Durée (ms)';

  @override
  String vibrationDurationMs(int ms) {
    return '$ms ms';
  }

  @override
  String vibrationBuzzShort(int ms) {
    return 'Vibration de $ms ms';
  }

  @override
  String vibrationPauseShort(int ms) {
    return 'Pause de $ms ms';
  }

  @override
  String get close => 'Fermer';

  @override
  String get cameraLiveStatus => 'En direct';

  @override
  String get cameraPausedStatus => 'En pause';

  @override
  String get cameraStarting => 'Démarrage de la caméra…';

  @override
  String get cameraScanningHint => 'Pointez la caméra vers un objet';

  @override
  String get cameraTopMatch => 'Résultat le plus probable';

  @override
  String get cameraPredictionsLabel => 'Détections en direct';

  @override
  String get cameraPauseDetection => 'Mettre la détection en pause';

  @override
  String get cameraResumeDetection => 'Reprendre la détection';

  @override
  String get cameraSwitch => 'Changer de caméra';

  @override
  String get cameraModelUnavailable =>
      'La reconnaissance d’objets n’est pas disponible sur cet appareil.';

  @override
  String get scanMultiAngleStart => 'Scanner sous plusieurs angles';

  @override
  String scanMultiAngleProgress(int current, int total) {
    return 'Angle $current sur $total';
  }

  @override
  String get scanMultiAngleHintStart =>
      'Centrez l’objet dans le cadre, puis lancez le scan. Variez les angles de prise de vue pour améliorer la reconnaissance.';

  @override
  String get scanMultiAngleHintMove =>
      'Tournez ou inclinez lentement l’objet pour le photographier sous un autre angle…';

  @override
  String get scanMultiAngleHintComplete =>
      'Vérifiez les prises de vue et testez les variations d’éclairage avant d’enregistrer.';

  @override
  String scanAngleCoverageMin(int count, int min) {
    return '$count/$min minimum';
  }

  @override
  String scanAngleCoverageGood(int count) {
    return 'Bien ($count)';
  }

  @override
  String scanAngleCoverageGreat(int count) {
    return 'Très bien ($count)';
  }

  @override
  String scanAngleCoverageMax(int count) {
    return 'Maximum ($count)';
  }

  @override
  String scanDoneAction(int count) {
    return 'Terminer ($count)';
  }

  @override
  String get scanAddMoreAngles => 'Ajouter des angles';

  @override
  String get scanSaveObject => 'Enregistrer l’objet';

  @override
  String get scanSavingEmbeddings =>
      'Génération de variantes d’éclairage et d’angles…';

  @override
  String get scanGuidanceMoveToNewAngle =>
      'Tournez l’objet ou changez l’angle de la caméra';

  @override
  String scanEncourageMoreAngles(int current, int max) {
    return 'Continuez à tourner l’objet pour capturer d’autres angles ($current/$max), ou touchez Terminer.';
  }

  @override
  String get scanDefaultObjectName => 'Mon objet';

  @override
  String get scanVirtualLabTitle => 'Éclairage et environnement virtuels';

  @override
  String scanVirtualLabSubtitle(int count) {
    return '$count variantes virtuelles d’éclairage et d’arrière-plan seront générées';
  }

  @override
  String get scanVirtualPresetOriginal => 'Original';

  @override
  String get scanVirtualPresetDim => 'Pièce peu éclairée';

  @override
  String get scanVirtualPresetLowLight => 'Faible éclairage';

  @override
  String get scanVirtualPresetBright => 'Forte luminosité';

  @override
  String get scanVirtualPresetWarm => 'Lumière chaude';

  @override
  String get scanVirtualPresetCool => 'Lumière froide';

  @override
  String get scanVirtualPresetShadow => 'Ombre latérale';

  @override
  String get scanVirtualPresetIsolated => 'Arrière-plan isolé';

  @override
  String get scanVirtualBrightness => 'Luminosité';

  @override
  String get scanVirtualColorTemp => 'Température de couleur';

  @override
  String get scanVirtualDirectional => 'Éclairage latéral';

  @override
  String get scanVirtualBgIsolation => 'Isolation de l’arrière-plan';

  @override
  String get scanVirtualZoom => 'Distance / zoom';

  @override
  String get scanVirtualReset => 'Réinitialiser';

  @override
  String get scanVerifyDarkHint =>
      'L’image est trop sombre. Éclairez davantage l’objet.';

  @override
  String get scanAngleFront => 'Vue de face';

  @override
  String get scanAngleLeft => 'Tournez légèrement à gauche';

  @override
  String get scanAngleRight => 'Tournez légèrement à droite';

  @override
  String get scanAngleTop => 'Vue légèrement de dessus';

  @override
  String get scanCaptureManual => 'Prendre une photo';

  @override
  String get scanRetakeAll => 'Recommencer le scan';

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
  String get scanVerifyTitle => 'Vérifier l’objet';

  @override
  String scanVerifyLookingFor(String name) {
    return 'Objet à montrer : $name';
  }

  @override
  String get scanVerifyPositionHint =>
      'Placez l’objet dans le cadre. La vérification est automatique.';

  @override
  String get scanVerifyAlmostThere => 'Ne bougez plus… Vérification en cours';

  @override
  String get scanVerifyMatched => 'Objet vérifié !';

  @override
  String get scanVerifyTestAction => 'Tester le scan';

  @override
  String get scanVerifySuccessMessage => 'Objet reconnu !';

  @override
  String get scanVerifyEmbeddingUnavailable =>
      'La reconnaissance d’objets n’est pas disponible sur cet appareil.';

  @override
  String get scanGuidanceHoldSteady =>
      'Maintenez l’objet immobile dans le cadre…';

  @override
  String get scanGuidanceMoveHorizontally =>
      'Déplacez la caméra vers la gauche ou la droite';

  @override
  String get scanGuidanceMoveVertically =>
      'Inclinez ou relevez légèrement la caméra';

  @override
  String get scanGuidanceAngleTooSimilar =>
      'Angle trop proche du précédent : changez davantage de point de vue.';

  @override
  String get scanGuidanceDarkFrame =>
      'L’image est trop sombre. Orientez la caméra vers un objet mieux éclairé.';

  @override
  String get scanRecognitionUncertain =>
      'L’objet risque d’être difficile à reconnaître. Essayez de mieux l’éclairer ou de le photographier plus nettement.';

  @override
  String get scanTooManyObjectsTitle => 'Nombre élevé d’objets enregistrés';

  @override
  String get scanTooManyObjectsMessage =>
      'Vous avez enregistré de nombreux objets. Cela peut ralentir la vérification et compliquer la sélection. Pensez à supprimer les objets inutilisés dans les réglages.';

  @override
  String get scanTooManyObjectsContinue => 'Scanner quand même';

  @override
  String get challengePickObjectTitle => 'Choisir un objet';

  @override
  String get challengePickObjectDescription =>
      'Choisissez un objet déjà enregistré ou scannez-en un nouveau.';

  @override
  String get challengeScanNewObject => 'Scanner un nouvel objet';

  @override
  String get challengeScanNewObjectHint =>
      'Photographiez l’objet sous plusieurs angles';

  @override
  String get challengeRegisteredObjectsLabel => 'Objets enregistrés';

  @override
  String get alarmRingingTitle => 'Alarme en cours';

  @override
  String get alarmRingingScanPrompt =>
      'Scannez votre objet enregistré pour arrêter l’alarme.';

  @override
  String get alarmRingingMathPrompt =>
      'Résolvez le calcul pour arrêter l’alarme.';

  @override
  String get alarmRingingStartScan => 'Scanner l’objet';

  @override
  String get alarmRingingStartMath => 'Faire le calcul';

  @override
  String get alarmRingingDismiss => 'Arrêter l’alarme';

  @override
  String alarmRingingChallengeStep(int current, int total) {
    return 'Défi $current sur $total';
  }

  @override
  String get permissionsRequiredTitle =>
      'Autorisations requises pour les alarmes';

  @override
  String permissionsRequiredDescription(String items) {
    return 'Les alarmes risquent de ne pas fonctionner correctement sans les autorisations suivantes : $items.';
  }

  @override
  String get permissionsFixAction => 'Gérer les autorisations';

  @override
  String get permissionsNotNowAction => 'Plus tard';

  @override
  String get permissionItemNotifications => 'notifications';

  @override
  String get permissionItemExactAlarms =>
      'programmation des alarmes à une heure précise';

  @override
  String get permissionItemFullScreenIntent => 'alertes plein écran';

  @override
  String get permissionItemBatteryOptimization =>
      'utilisation de la batterie sans restriction';

  @override
  String get permissionItemCamera => 'accès à la caméra';

  @override
  String get cameraPermissionRequired =>
      'Autorisez l’accès à la caméra pour scanner des objets.';

  @override
  String get cameraGrantAccess => 'Autoriser l’accès à la caméra';

  @override
  String get alarmRequiresPermissions =>
      'Activez les autorisations manquantes pour activer cette alarme.';
}
