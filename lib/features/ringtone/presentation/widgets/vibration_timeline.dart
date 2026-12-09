import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/features/ringtone/data/models/vibration_pattern.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

/// Visual horizontal timeline of a vibration pattern's buzz and pause steps.
class VibrationTimeline extends StatelessWidget {
  const VibrationTimeline({
    super.key,
    required this.segments,
    this.height = 10,
    this.active = true,
  });

  final List<VibrationSegment> segments;
  final double height;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final valid = [
      for (final segment in segments)
        if (segment.durationMs > 0) segment,
    ];

    if (valid.isEmpty) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: theme.colorScheme.muted,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      );
    }

    final buzzColor = active
        ? theme.colorScheme.primary
        : theme.colorScheme.mutedForeground.withValues(alpha: 0.45);
    final pauseColor = theme.colorScheme.border;

    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 3,
        children: [
          for (final segment in valid)
            Expanded(
              flex: segment.durationMs.clamp(20, 10000),
              child: Container(
                height: segment.vibrate ? height : (height * 0.35).clamp(2, 4),
                decoration: BoxDecoration(
                  color: segment.vibrate ? buzzColor : pauseColor,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Formats a list of vibration segments into a concise localized summary.
String formatVibrationSegmentsSummary(
  BuildContext context,
  List<VibrationSegment> segments,
) {
  final l10n = context.tr;
  return [
    for (final segment in segments)
      if (segment.durationMs > 0)
        segment.vibrate
            ? l10n.vibrationBuzzShort(segment.durationMs)
            : l10n.vibrationPauseShort(segment.durationMs),
  ].join(' • ');
}
