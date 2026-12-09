import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_preview_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadBadge,
        ShadIconButton,
        ShadItem,
        ShadTheme;

/// A ringtone row with preview controls, default badge, and optional
/// management actions. Rebuilds when [preview] playback state changes.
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
        final theme = ShadTheme.of(context);
        final l10n = context.tr;
        final playing = preview.playingId == ringtone.id;
        final highlighted = playing || selected;
        final trimLabel = _formatTrimRange(ringtone);

        return ShadItem(
          onPressed: onTap,
          backgroundColor: playing
              ? theme.colorScheme.primary.withValues(alpha: 0.06)
              : null,
          media: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: highlighted
                  ? theme.colorScheme.primary.withValues(alpha: 0.14)
                  : theme.colorScheme.muted,
              borderRadius: theme.radius,
              border: Border.all(
                color: highlighted
                    ? theme.colorScheme.primary.withValues(alpha: 0.35)
                    : theme.colorScheme.border,
              ),
            ),
            child: Icon(
              playing ? LucideIcons.audioLines : LucideIcons.music,
              size: 18,
              color: highlighted
                  ? theme.colorScheme.primary
                  : theme.colorScheme.foreground,
            ),
          ),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Flexible(
                child: Text(
                  ringtone.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isDefault)
                ShadBadge.secondary(child: Text(l10n.ringtoneDefault)),
            ],
          ),
          description: trimLabel != null ? Text(trimLabel) : null,
          actions: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Tooltip(
                message: playing
                    ? l10n.ringtoneStopPreview
                    : l10n.ringtonePreview,
                child: playing
                    ? ShadIconButton.secondary(
                        width: 34,
                        height: 34,
                        iconSize: 15,
                        icon: const Icon(LucideIcons.square),
                        onPressed: () => preview.toggle(ringtone),
                      )
                    : ShadIconButton.outline(
                        width: 34,
                        height: 34,
                        iconSize: 15,
                        icon: const Icon(LucideIcons.play),
                        onPressed: () => preview.toggle(ringtone),
                      ),
              ),
              if (showManageActions && onSetDefault != null)
                Tooltip(
                  message: l10n.ringtoneSetDefault,
                  child: isDefault
                      ? ShadIconButton.secondary(
                          width: 34,
                          height: 34,
                          iconSize: 16,
                          icon: Icon(
                            LucideIcons.star,
                            color: theme.colorScheme.primary,
                          ),
                          onPressed: onSetDefault,
                        )
                      : ShadIconButton.ghost(
                          width: 34,
                          height: 34,
                          iconSize: 16,
                          icon: Icon(
                            LucideIcons.star,
                            color: theme.colorScheme.mutedForeground,
                          ),
                          onPressed: onSetDefault,
                        ),
                ),
              if (showManageActions && ringtone.isCustom && onDelete != null)
                Tooltip(
                  message: l10n.deleteAlarm,
                  child: ShadIconButton.ghost(
                    width: 34,
                    height: 34,
                    iconSize: 16,
                    foregroundColor: theme.colorScheme.destructive,
                    icon: const Icon(LucideIcons.trash2),
                    onPressed: onDelete,
                  ),
                ),
              if (selected && !showManageActions)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(
                    LucideIcons.check,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String? _formatTrimRange(Ringtone ringtone) {
    final start = ringtone.trimStartMs;
    final end = ringtone.trimEndMs;
    if (start == null || end == null || end <= start) return null;
    return '${_formatMs(start)} – ${_formatMs(end)}';
  }

  String _formatMs(int ms) {
    final totalSeconds = ms ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
