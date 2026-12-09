import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:material_ui/material_ui.dart' show BuildContext;

Future<bool> confirmAlarmDeletion(BuildContext context) {
  final localizations = context.tr;
  return showAppConfirmDialog(
    context: context,
    title: localizations.deleteAlarm,
    description: localizations.deleteAlarmConfirmationDescription,
    confirmLabel: localizations.deleteAlarm,
    destructive: true,
  );
}

Future<bool> confirmDeleteAllAlarms(BuildContext context) {
  final localizations = context.tr;
  return showAppConfirmDialog(
    context: context,
    title: localizations.settingsDeleteAllAlarms,
    description: localizations.deleteAllAlarmsConfirmationDescription,
    confirmLabel: localizations.deleteAlarm,
    destructive: true,
  );
}
