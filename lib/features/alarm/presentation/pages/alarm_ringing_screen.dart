import 'dart:async';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/utils/app_page_route.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_audio_service.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_coordinator.dart';
import 'package:ai_alarm/features/alarm/data/services/alarm_vibration_service.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:ai_alarm/features/alarm/presentation/bloc/alarm_overview_bloc.dart';
import 'package:ai_alarm/features/alarm/presentation/pages/scan_verification_screen.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/alarm_display.dart';
import 'package:ai_alarm/features/camera/data/services/camera_service.dart';
import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/vibration_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadCard, ShadTheme;

/// Full-screen alarm ringing and challenge gate launched when an alarm fires
/// or is restored via [AlarmCoordinator].
///
/// While any `scan` challenge remains incomplete, system/back dismissal is
/// blocked via [PopScope] until verification succeeds.
class AlarmRingingScreen extends StatefulWidget {
  const AlarmRingingScreen({
    super.key,
    required this.alarmId,
    required this.alarmRepository,
    required this.audioService,
    required this.coordinator,
    required this.cameraService,
    this.initialChallengeType,
    this.embeddingService,
    this.classifierService,
    this.vibrationService,
  });

  final String alarmId;
  final AlarmRepository alarmRepository;
  final AlarmAudioService audioService;
  final AlarmCoordinator coordinator;
  final CameraService cameraService;
  final String? initialChallengeType;
  final ObjectEmbeddingService? embeddingService;
  final ImageClassifierService? classifierService;
  final AlarmVibrationService? vibrationService;

  @override
  State<AlarmRingingScreen> createState() => _AlarmRingingScreenState();
}

class _AlarmRingingScreenState extends State<AlarmRingingScreen> {
  AlarmConfig? _alarm;
  late final AlarmVibrationService _vibrationService;
  bool _loading = true;
  bool _completing = false;
  int _completedScanCount = 0;
  bool _autoOpenedScanner = false;

  List<AlarmScanChallenge> get _scanChallenges =>
      _alarm?.challenges.whereType<AlarmScanChallenge>().toList() ?? const [];

  bool get _hasPendingScanChallenge {
    if (_loading &&
        widget.initialChallengeType == AlarmScanChallenge.typeValue) {
      return true;
    }
    return _completedScanCount < _scanChallenges.length;
  }

  @override
  void initState() {
    super.initState();
    _vibrationService = widget.vibrationService ?? AlarmVibrationService();
    unawaited(_loadAlarm());
  }

  @override
  void dispose() {
    unawaited(_vibrationService.stopRinging());
    super.dispose();
  }

  Future<void> _loadAlarm() async {
    final loaded = await widget.alarmRepository.getAlarm(widget.alarmId);
    if (!mounted) return;
    setState(() {
      _alarm = loaded;
      _loading = false;
    });
    await widget.audioService.startRingingAudio(
      alarmId: widget.alarmId,
      soundId: loaded?.ringtoneId,
    );

    if (mounted && loaded != null) {
      final globallyEnabled = context.read<VibrationCubit>().state;
      final pattern = context.read<VibrationRepository>().resolvePattern(
        loaded.vibrationPatternId,
      );
      await _vibrationService.startRinging(
        enabled: globallyEnabled && loaded.vibrate,
        pattern: pattern.toVibrationPattern(),
      );
    }

    if (mounted && _scanChallenges.isNotEmpty && !_autoOpenedScanner) {
      _autoOpenedScanner = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_runScanChallengeFlow());
        }
      });
    }
  }

  Future<void> _runScanChallengeFlow() async {
    final challenges = _scanChallenges;
    if (challenges.isEmpty || _completing) return;

    while (mounted && _completedScanCount < challenges.length) {
      final challenge = challenges[_completedScanCount];
      final verified = await Navigator.of(context).push<bool>(
        appPageRoute<bool>(
          (_) => ScanVerificationScreen(
            challenge: challenge,
            cameraService: widget.cameraService,
            embeddingService: widget.embeddingService,
            classifierService: widget.classifierService,
          ),
        ),
      );
      if (!mounted) return;
      if (verified == true) {
        setState(() => _completedScanCount += 1);
      } else {
        // User popped scanner without completing the object match; keep ringing.
        return;
      }
    }

    if (mounted && _completedScanCount >= challenges.length) {
      await _dismissAlarm();
    }
  }

  Future<void> _dismissAlarm() async {
    if (_completing || _hasPendingScanChallenge) return;
    setState(() => _completing = true);
    await _vibrationService.stopRinging();
    await widget.coordinator.completeAlarm(widget.alarmId);
    if (!mounted) return;
    try {
      context.read<AlarmOverviewBloc>().add(
        const AlarmOverviewRefreshRequested(),
      );
    } catch (_) {}
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/alarms');
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);
    final alarm = _alarm;
    final scanChallenges = _scanChallenges;
    final labelText = alarm?.label.trim().isNotEmpty == true
        ? alarm!.label
        : localizations.alarmRingingTitle;
    final timeText = alarm != null
        ? formatAlarmTime(context, alarm)
        : MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.now());

    return PopScope(
      canPop: !_hasPendingScanChallenge && !_completing,
      child: MaxWidth(
        child: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  Icon(
                    _hasPendingScanChallenge
                        ? LucideIcons.scanSearch
                        : LucideIcons.alarmClock,
                    size: 56,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    timeText,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.h1,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    labelText,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.h3,
                  ),
                  const SizedBox(height: 24),
                  if (scanChallenges.isNotEmpty)
                    ShadCard(
                      child: Column(
                        spacing: 8,
                        children: [
                          Text(
                            localizations.alarmRingingChallengeStep(
                              (_completedScanCount + 1).clamp(
                                1,
                                scanChallenges.length,
                              ),
                              scanChallenges.length,
                            ),
                            style: theme.textTheme.small,
                          ),
                          Text(
                            localizations.alarmRingingScanPrompt,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.muted,
                          ),
                        ],
                      ),
                    ),
                  const Spacer(),
                  if (_hasPendingScanChallenge)
                    ShadButton(
                      onPressed: _loading ? null : _runScanChallengeFlow,
                      leading: const Icon(LucideIcons.camera),
                      child: Text(localizations.alarmRingingStartScan),
                    )
                  else
                    ShadButton.destructive(
                      onPressed: _completing ? null : _dismissAlarm,
                      leading: const Icon(LucideIcons.bellOff),
                      child: Text(localizations.alarmRingingDismiss),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
