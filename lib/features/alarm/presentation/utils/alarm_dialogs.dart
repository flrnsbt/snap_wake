import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, Navigator, Text;
import 'package:shadcn_ui/shadcn_ui.dart'
    show ShadButton, ShadDialog, showShadDialog;

Future<bool> confirmAlarmDeletion(BuildContext context) async {
  final localizations = AppLocalizations.of(context);
  final confirmed = await showShadDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return ShadDialog.alert(
        title: Text(localizations?.deleteAlarm ?? 'Delete alarm'),
        description: Text(
          localizations?.deleteAlarmConfirmationDescription ??
              'This will permanently delete the alarm.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations?.cancel ?? 'Cancel'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations?.deleteAlarm ?? 'Delete'),
          ),
        ],
      );
    },
  );

  return confirmed ?? false;
}
