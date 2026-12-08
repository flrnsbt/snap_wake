import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_preview_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons, ShadIconButton;

/// A ringtone row with an optional preview button, default badge and
/// trailing actions. Rebuilds itself when [preview] playback state changes.
class RingtoneTile extends StatelessWidget {
  const RingtoneTile({
    super.key,
    required this.ringtone,
    required this.isDefault,
    required this.preview,
    this.selected = false,
    this.onTap,
    this.onSetDefault,
    this.onDelete,
    this.showManageActions = false,
  });

  final Ringtone ringtone;
  final bool isDefault;
  final RingtonePreviewController preview;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onSetDefault;
  final VoidCallback? onDelete;
  final bool showManageActions;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: preview,
      builder: (context, _) {
        final theme = Theme.of(context);
        final l10n = context.tr;
        final playing = preview.playingId == ringtone.id;

        return ListTile(
          onTap: onTap,
          leading: Icon(
            playing ? LucideIcons.pause : LucideIcons.music,
            color: selected ? theme.colorScheme.primary : null,
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  ringtone.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isDefault) ...[
                const SizedBox(width: 8),
                _DefaultBadge(label: l10n.ringtoneDefault),
              ],
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: playing
                    ? l10n.ringtoneStopPreview
                    : l10n.ringtonePreview,
                icon: Icon(playing ? LucideIcons.square : LucideIcons.play),
                onPressed: () => preview.toggle(ringtone),
              ),
              if (showManageActions) ...[
                IconButton(
                  tooltip: l10n.ringtoneSetDefault,
                  icon: Icon(
                    isDefault ? LucideIcons.star : LucideIcons.starOff,
                    color: isDefault ? theme.colorScheme.primary : null,
                  ),
                  onPressed: onSetDefault,
                ),
                if (ringtone.isCustom && onDelete != null)
                  ShadIconButton.destructive(
                    icon: const Icon(LucideIcons.trash2, size: 18),
                    onPressed: onDelete,
                  ),
              ],
              if (selected && !showManageActions)
                Icon(LucideIcons.check, color: theme.colorScheme.primary),
            ],
          ),
        );
      },
    );
  }
}

class _DefaultBadge extends StatelessWidget {
  const _DefaultBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
