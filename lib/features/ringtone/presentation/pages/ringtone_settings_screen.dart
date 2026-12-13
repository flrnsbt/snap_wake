import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:ai_alarm/core/utils/app_page_route.dart';
import 'package:ai_alarm/core/widgets/deferred_widget.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/audio_editor/audio_editor_feature.dart'
    deferred as audio_editor;
import 'package:ai_alarm/features/audio_editor/data/models/audio_trim_result.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_preview_controller.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_tile.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        LucideIcons,
        ShadAlert,
        ShadBadge,
        ShadButton,
        ShadButtonSize,
        ShadCard,
        ShadItemGroup,
        ShadItemSeparator,
        ShadSonner,
        ShadTheme,
        ShadToast;

class RingtoneSettingsScreen extends StatefulWidget {
  const RingtoneSettingsScreen({super.key});

  @override
  State<RingtoneSettingsScreen> createState() => _RingtoneSettingsScreenState();
}

class _RingtoneSettingsScreenState extends State<RingtoneSettingsScreen> {
  late final RingtonePreviewController _preview;
  bool _isImporting = false;

  @override
  void initState() {
    super.initState();
    _preview = RingtonePreviewController(context.read<RingtoneRepository>());
  }

  @override
  void dispose() {
    _preview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;

    return MaxWidth(
      child: ShadScaffold(
        appBar: ShadAppBar(title: l10n.ringtonesTitle),
        floatingActionButton: BlocBuilder<RingtoneBloc, RingtoneState>(
          builder: (context, state) {
            // The empty state already offers an add button — only show the
            // FAB once at least one custom ringtone exists.
            final hasCustom =
                state is RingtoneLoaded &&
                state.ringtones.any((r) => r.isCustom);
            if (!hasCustom) return const SizedBox.shrink();
            return ShadButton(
              enabled: !_isImporting,
              onPressed: _pickRingtone,
              leading: const Icon(LucideIcons.plus),
              child: Text(l10n.ringtoneAdd),
            );
          },
        ),
        body: SafeArea(
          child: BlocConsumer<RingtoneBloc, RingtoneState>(
            listener: (context, state) {
              if (state is RingtoneLoaded && state.error != null) {
                ShadSonner.of(context).show(
                  ShadToast.destructive(title: Text(l10n.ringtoneAddFailed)),
                );
              }
              if (state is RingtoneFailure) {
                ShadSonner.of(context).show(
                  ShadToast.destructive(title: Text(l10n.ringtoneLoadFailed)),
                );
              }
            },
            builder: (context, state) {
              return switch (state) {
                RingtoneLoading() => const Center(
                  child: CircularProgressIndicator(),
                ),
                RingtoneFailure() => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: ShadAlert.destructive(
                        icon: const Icon(LucideIcons.circleAlert),
                        title: Text(l10n.ringtoneLoadFailed),
                        description: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: ShadButton.outline(
                            size: ShadButtonSize.sm,
                            onPressed: () => context.read<RingtoneBloc>().add(
                              const RingtoneRefreshed(),
                            ),
                            child: Text(l10n.retry),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                RingtoneLoaded(
                  :final ringtones,
                  :final defaultRingtoneId,
                  :final defaultRingtone,
                  :final isMutating,
                ) =>
                  _RingtoneBody(
                    ringtones: ringtones,
                    defaultRingtoneId: defaultRingtoneId,
                    defaultRingtone: defaultRingtone,
                    isBusy: _isImporting || isMutating,
                    preview: _preview,
                    onAddCustom: _pickRingtone,
                    onSetDefault: (id) => context.read<RingtoneBloc>().add(
                      RingtoneDefaultChanged(id),
                    ),
                    onDelete: _confirmDelete,
                  ),
                _ => const SizedBox.shrink(),
              };
            },
          ),
        ),
      ),
    );
  }

  Future<void> _pickRingtone() async {
    final l10n = context.tr;
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'wav', 'ogg', 'm4a', 'aac', 'flac'],
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || !mounted) return;

    final rawName = file.name;
    final dotIndex = rawName.lastIndexOf('.');
    final name = dotIndex > 0 ? rawName.substring(0, dotIndex) : rawName;

    await _preview.stop();
    if (!mounted) return;

    // Always run the trim editor so the user can cut the audio.
    final result = await Navigator.of(context).push<AudioTrimResult>(
      appPageRoute(
        (_) => DeferredWidget(
          loader: audio_editor.loadLibrary,
          builder: (context) =>
              audio_editor.AudioTrimScreen(name: name, bytes: bytes),
        ),
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _isImporting = true);
    try {
      // Store compressed AAC/M4A to keep custom ringtones small. Trim
      // offsets are time-based, so they stay valid after transcoding; on
      // web or failure we keep the original bytes.
      await audio_editor.loadLibrary();
      if (!mounted) return;
      final sourceExt = dotIndex > 0
          ? rawName.substring(dotIndex + 1).toLowerCase()
          : 'bin';
      final compressed = await audio_editor.AudioCompressor().compressToAac(
        result.bytes,
        sourceExtension: sourceExt,
      );
      if (!mounted) return;

      context.read<RingtoneBloc>().add(
        RingtoneCustomAdded(
          name: name.isEmpty ? l10n.ringtoneAdd : name,
          bytes: compressed ?? result.bytes,
          trimStartMs: result.trimStartMs,
          trimEndMs: result.trimEndMs,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isImporting = false);
      }
    }
  }

  Future<void> _confirmDelete(Ringtone ringtone) async {
    final l10n = context.tr;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: ringtone.name,
      description: l10n.deleteRingtoneConfirmationDescription,
      confirmLabel: l10n.deleteAlarm,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    if (_preview.isPlaying(ringtone.id)) {
      await _preview.stop();
      if (!mounted) return;
    }
    context.read<RingtoneBloc>().add(RingtoneDeleted(ringtone.id));
  }
}

class _RingtoneBody extends StatelessWidget {
  const _RingtoneBody({
    required this.ringtones,
    required this.defaultRingtoneId,
    required this.defaultRingtone,
    required this.isBusy,
    required this.preview,
    required this.onAddCustom,
    required this.onSetDefault,
    required this.onDelete,
  });

  final List<Ringtone> ringtones;
  final String defaultRingtoneId;
  final Ringtone? defaultRingtone;
  final bool isBusy;
  final RingtonePreviewController preview;
  final VoidCallback onAddCustom;
  final void Function(String id) onSetDefault;
  final void Function(Ringtone ringtone) onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final builtIn = ringtones.where((r) => !r.isCustom).toList();
    final custom = ringtones.where((r) => r.isCustom).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 20,
              children: [
                if (isBusy) _ImportingCard(label: l10n.ringtoneImporting),
                if (defaultRingtone != null)
                  _ActiveDefaultCard(
                    ringtone: defaultRingtone!,
                    preview: preview,
                  ),
                _RingtoneSection(
                  title: l10n.ringtoneSectionBuiltIn,
                  items: builtIn,
                  defaultRingtoneId: defaultRingtoneId,
                  preview: preview,
                  onSetDefault: onSetDefault,
                ),
                _RingtoneSection(
                  title: l10n.ringtoneSectionCustom,
                  items: custom,
                  defaultRingtoneId: defaultRingtoneId,
                  preview: preview,
                  onSetDefault: onSetDefault,
                  onDelete: onDelete,
                  emptyState: _CustomEmptyState(onAddCustom: onAddCustom),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ImportingCard extends StatelessWidget {
  const _ImportingCard({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        spacing: 12,
        children: [
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          Expanded(child: Text(label, style: theme.textTheme.small)),
        ],
      ),
    );
  }
}

class _ActiveDefaultCard extends StatelessWidget {
  const _ActiveDefaultCard({required this.ringtone, required this.preview});

  final Ringtone ringtone;
  final RingtonePreviewController preview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return AnimatedBuilder(
      animation: preview,
      builder: (context, _) {
        final playing = preview.playingId == ringtone.id;

        return ShadCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            spacing: 14,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: theme.radius,
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Icon(
                  playing ? LucideIcons.audioLines : LucideIcons.bellRing,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      l10n.ringtoneDefaultSection,
                      style: theme.textTheme.muted,
                    ),
                    Text(
                      ringtone.name,
                      style: theme.textTheme.large,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: Icon(
                  playing ? LucideIcons.square : LucideIcons.play,
                  size: 14,
                ),
                onPressed: () => preview.toggle(ringtone),
                child: Text(
                  playing ? l10n.audioTrimStop : l10n.ringtonePreview,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RingtoneSection extends StatelessWidget {
  const _RingtoneSection({
    required this.title,
    required this.items,
    required this.defaultRingtoneId,
    required this.preview,
    required this.onSetDefault,
    this.onDelete,
    this.emptyState,
  });

  final String title;
  final List<Ringtone> items;
  final String defaultRingtoneId;
  final RingtonePreviewController preview;
  final void Function(String id) onSetDefault;
  final void Function(Ringtone ringtone)? onDelete;
  final Widget? emptyState;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 8,
          children: [
            Text(title, style: theme.textTheme.large),
            ShadBadge.secondary(child: Text('${items.length}')),
          ],
        ),
        if (items.isEmpty)
          emptyState ?? const SizedBox.shrink()
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              border: Border.all(color: theme.colorScheme.border),
              borderRadius: theme.radius,
            ),
            child: ShadItemGroup(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const ShadItemSeparator(),
                  RingtoneTile(
                    ringtone: items[i],
                    isDefault: items[i].id == defaultRingtoneId,
                    preview: preview,
                    showManageActions: true,
                    onTap: items[i].id == defaultRingtoneId
                        ? null
                        : () => onSetDefault(items[i].id),
                    onSetDefault: () => onSetDefault(items[i].id),
                    onDelete: items[i].isCustom && onDelete != null
                        ? () => onDelete!(items[i])
                        : null,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _CustomEmptyState extends StatelessWidget {
  const _CustomEmptyState({required this.onAddCustom});

  final VoidCallback onAddCustom;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return ShadCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      columnCrossAxisAlignment: CrossAxisAlignment.stretch,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: theme.colorScheme.muted,
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.audioLines,
              size: 22,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.ringtoneSectionEmpty,
            style: theme.textTheme.p.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.ringtoneCustomEmptyDescription,
            style: theme.textTheme.muted,
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 16),
          ShadButton.outline(
            size: ShadButtonSize.sm,
            leading: const Icon(LucideIcons.plus, size: 15),
            onPressed: onAddCustom,
            child: Text(l10n.ringtoneAdd),
          ),
        ],
      ),
    );
  }
}
