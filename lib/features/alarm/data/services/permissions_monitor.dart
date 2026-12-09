import 'dart:async';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/permission_service.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadButton;

/// Alarm-related OS permissions the user can revoke in system settings.
enum PermissionRequirement {
  notifications,
  exactAlarms,
  fullScreenIntent,
  batteryOptimization,
  camera,
}

/// Re-checks alarm permissions on startup and whenever the app returns to the
/// foreground, prompting the user to re-enable anything that was revoked.
class PermissionsMonitor with WidgetsBindingObserver {
  PermissionsMonitor({
    required this._permissionService,
    required this._alarmRepository,
    this._navigatorKey,
    this._promptDelegate,
  });

  final PermissionService _permissionService;
  final AlarmRepository _alarmRepository;
  final GlobalKey<NavigatorState>? _navigatorKey;
  final Future<void> Function(
    BuildContext context,
    Set<PermissionRequirement> missing,
  )?
  _promptDelegate;

  Set<PermissionRequirement>? _promptedMissing;
  bool _promptInFlight = false;
  bool _initialized = false;

  /// Starts lifecycle observation and performs the initial check.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    await refresh();
  }

  Future<void> dispose() async {
    if (!_initialized) return;
    WidgetsBinding.instance.removeObserver(this);
    _initialized = false;
  }

  /// Re-evaluates capabilities and prompts when the missing set changed.
  Future<void> refresh() async {
    if (!_permissionService.isSupported) return;

    final SystemCapabilities capabilities;
    final List<AlarmConfig> alarms;
    try {
      capabilities = await _permissionService.getCapabilities();
      alarms = await _alarmRepository.getAlarms();
    } catch (_) {
      return;
    }

    final missing = missingRequirements(capabilities, alarms);
    if (missing.isEmpty) {
      _promptedMissing = null;
      return;
    }
    final prompted = _promptedMissing;
    if ((prompted != null && setEquals(missing, prompted)) || _promptInFlight) {
      return;
    }

    await _prompt(missing);
  }

  /// Computes which required permissions are missing for the enabled alarms.
  /// Returns an empty set when no enabled alarm depends on them.
  static Set<PermissionRequirement> missingRequirements(
    SystemCapabilities capabilities,
    List<AlarmConfig> alarms,
  ) {
    final hasEnabledAlarm = alarms.any((alarm) => alarm.isEnabled);
    final hasScanAlarm = alarms.any(
      (alarm) =>
          alarm.isEnabled &&
          alarm.challenges.any((c) => c is AlarmScanChallenge),
    );

    if (!hasEnabledAlarm) {
      return const {};
    }

    final missing = <PermissionRequirement>{};
    if (!capabilities.notificationsGranted) {
      missing.add(PermissionRequirement.notifications);
    }
    if (!capabilities.exactAlarmGranted) {
      missing.add(PermissionRequirement.exactAlarms);
    }
    if (!capabilities.fullScreenIntentGranted) {
      missing.add(PermissionRequirement.fullScreenIntent);
    }
    if (!capabilities.ignoreBatteryOptimizationsGranted) {
      missing.add(PermissionRequirement.batteryOptimization);
    }
    if (hasScanAlarm && !capabilities.cameraGranted) {
      missing.add(PermissionRequirement.camera);
    }
    return missing;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refresh());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // Allow re-prompting on the next return to the foreground.
      _promptedMissing = null;
    }
  }

  Future<void> _prompt(Set<PermissionRequirement> missing) async {
    final context = _navigatorKey?.currentContext;
    if (context == null || !context.mounted) return;

    _promptedMissing = missing;
    _promptInFlight = true;
    try {
      final delegate = _promptDelegate;
      if (delegate != null) {
        await delegate(context, missing);
      } else {
        await _showPromptDialog(context, missing);
      }
    } finally {
      _promptInFlight = false;
    }
  }

  Future<void> _showPromptDialog(
    BuildContext context,
    Set<PermissionRequirement> missing,
  ) async {
    final localizations = context.tr;
    final shouldFix = await showAppAdaptiveDialog<bool>(
      context: context,
      title: Text(localizations.permissionsRequiredTitle),
      description: Text(
        localizations.permissionsRequiredDescription(
          _missingLabels(localizations, missing),
        ),
      ),
      actions: [
        ShadButton.ghost(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(localizations.permissionsNotNowAction),
        ),
        ShadButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(localizations.permissionsFixAction),
        ),
      ],
      contentBuilder: (_) => const SizedBox.shrink(),
    );

    if (shouldFix == true) {
      await _fixPermissions(missing);
      unawaited(refresh());
    }
  }

  String _missingLabels(
    AppLocalizations localizations,
    Set<PermissionRequirement> missing,
  ) {
    return [
      for (final requirement in PermissionRequirement.values)
        if (missing.contains(requirement))
          _labelFor(localizations, requirement),
    ].join(', ');
  }

  String _labelFor(
    AppLocalizations localizations,
    PermissionRequirement requirement,
  ) {
    return switch (requirement) {
      PermissionRequirement.notifications =>
        localizations.permissionItemNotifications,
      PermissionRequirement.exactAlarms =>
        localizations.permissionItemExactAlarms,
      PermissionRequirement.fullScreenIntent =>
        localizations.permissionItemFullScreenIntent,
      PermissionRequirement.batteryOptimization =>
        localizations.permissionItemBatteryOptimization,
      PermissionRequirement.camera => localizations.permissionItemCamera,
    };
  }

  Future<void> _fixPermissions(Set<PermissionRequirement> missing) async {
    if (missing.contains(PermissionRequirement.notifications)) {
      await _permissionService.requestNotificationPermission();
    }
    if (missing.contains(PermissionRequirement.camera)) {
      await _permissionService.requestCameraPermission();
    }
    if (missing.contains(PermissionRequirement.exactAlarms)) {
      await _permissionService.requestExactAlarmPermission();
    }
    if (missing.contains(PermissionRequirement.batteryOptimization)) {
      await _permissionService.requestIgnoreBatteryOptimizations();
    }
    if (missing.contains(PermissionRequirement.fullScreenIntent)) {
      await _permissionService.openFullScreenIntentSettings();
    }
  }
}
