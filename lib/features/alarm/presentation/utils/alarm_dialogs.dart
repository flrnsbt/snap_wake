import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, Navigator, Text;
import 'package:shadcn_ui/shadcn_ui.dart'
    show ShadButton, ShadDialog, showShadDialog;

Future<bool> confirmAlarmDeletion(BuildContext context) async {
  final localizations = context.tr;
  final confirmed = await showShadDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return ShadDialog.alert(
        title: Text(localizations.deleteAlarm),
        description: Text(
          localizations.deleteAlarmConfirmationDescription,
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.deleteAlarm),
          ),
        ],
      );
    },
  );

  return confirmed ?? false;
}

Future<bool> confirmDeleteAllAlarms(BuildContext context) async {
  final localizations = context.tr;
  final confirmed = await showShadDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return ShadDialog.alert(
        title: Text(
          localizations.settingsDeleteAllAlarms,
        ),
        description: Text(
          localizations.deleteAllAlarmsConfirmationDescription,
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.deleteAlarm),
          ),
        ],
      );
    },
  );

  return confirmed ?? false;
}
