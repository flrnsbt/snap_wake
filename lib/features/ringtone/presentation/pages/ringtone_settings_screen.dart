import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/audio_editor/data/services/audio_compressor.dart';
import 'package:ai_alarm/features/audio_editor/presentation/pages/audio_trim_screen.dart';
import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:ai_alarm/features/ringtone/presentation/bloc/ringtone_bloc.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_preview_controller.dart';
import 'package:ai_alarm/features/ringtone/presentation/widgets/ringtone_tile.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons, ShadTheme;

class RingtoneSettingsScreen extends StatefulWidget {
  const RingtoneSettingsScreen({super.key});

  @override
  State<RingtoneSettingsScreen> createState() =>
      _RingtoneSettingsScreenState();
}

class _RingtoneSettingsScreenState extends State<RingtoneSettingsScreen> {
  late final RingtonePreviewController _preview;
  final AudioCompressor _compressor = AudioCompressor();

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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.ringtonesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _pickRingtone,
        icon: const Icon(LucideIcons.plus),
        label: Text(l10n.ringtoneAdd),
      ),
      body: BlocConsumer<RingtoneBloc, RingtoneState>(
        listener: (context, state) {
          if (state is RingtoneLoaded && state.error != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.ringtoneAddFailed)),
            );
          }
          if (state is RingtoneFailure) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(l10n.ringtoneLoadFailed)));
          }
        },
        builder: (context, state) {
          return MaxWidth(
            child: switch (state) {
              RingtoneLoading() => const Center(
                child: CircularProgressIndicator(),
              ),
              RingtoneFailure() => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.ringtoneLoadFailed),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: () => context.read<RingtoneBloc>().add(
                        const RingtoneRefreshed(),
                      ),
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
              RingtoneLoaded(:final ringtones, :final defaultRingtoneId) =>
                _RingtoneList(
                  ringtones: ringtones,
                  defaultRingtoneId: defaultRingtoneId,
                  preview: _preview,
                  onSetDefault: (id) => context.read<RingtoneBloc>().add(
                    RingtoneDefaultChanged(id),
                  ),
                  onDelete: _confirmDelete,
                ),
              _ => const SizedBox.shrink(),
            },
          );
        },
      ),
    );
  }

  Future<void> _pickRingtone() async {
    final l10n = context.tr;
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const [
        'mp3',
        'wav',
        'ogg',
        'm4a',
        'aac',
        'flac',
      ],
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || !mounted) return;

    final rawName = file.name;
    final dotIndex = rawName.lastIndexOf('.');
    final name = dotIndex > 0 ? rawName.substring(0, dotIndex) : rawName;

    // Always run the trim editor so the user can cut the audio.
    final result = await Navigator.of(context).push<AudioTrimResult>(
      MaterialPageRoute(
        builder: (_) =>
            AudioTrimScreen(name: name, bytes: bytes),
      ),
    );
    if (result == null || !mounted) return;

    // Store compressed AAC/M4A to keep custom ringtones small. Trim
    // offsets are time-based, so they stay valid after transcoding; on
    // web or failure we keep the original bytes.
    final sourceExt = dotIndex > 0
        ? rawName.substring(dotIndex + 1).toLowerCase()
        : 'bin';
    final compressed = await _compressor.compressToAac(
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
  }

  Future<void> _confirmDelete(Ringtone ringtone) async {
    final l10n = context.tr;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(ringtone.name),
        content: Text(l10n.deleteAlarmConfirmationDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.deleteAlarm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_preview.isPlaying(ringtone.id)) {
      await _preview.stop();
      if (!mounted) return;
    }
    context.read<RingtoneBloc>().add(RingtoneDeleted(ringtone.id));
  }
}

class _RingtoneList extends StatelessWidget {
  const _RingtoneList({
    required this.ringtones,
    required this.defaultRingtoneId,
    required this.preview,
    required this.onSetDefault,
    required this.onDelete,
  });

  final List<Ringtone> ringtones;
  final String defaultRingtoneId;
  final RingtonePreviewController preview;
  final void Function(String id) onSetDefault;
  final void Function(Ringtone ringtone) onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);
    final builtIn = ringtones.where((r) => !r.isCustom).toList();
    final custom = ringtones.where((r) => r.isCustom).toList();

    Widget section(String title, List<Ringtone> items, {bool manage = false}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(title, style: theme.textTheme.muted),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                l10n.ringtoneSectionEmpty,
                style: theme.textTheme.muted,
              ),
            )
          else
            for (final ringtone in items)
              RingtoneTile(
                ringtone: ringtone,
                isDefault: ringtone.id == defaultRingtoneId,
                preview: preview,
                showManageActions: manage,
                onSetDefault: () => onSetDefault(ringtone.id),
                onDelete: ringtone.isCustom
                    ? () => onDelete(ringtone)
                    : null,
              ),
        ],
      );
    }

    return ListView(
      children: [
        section(l10n.ringtoneSectionBuiltIn, builtIn),
        section(l10n.ringtoneSectionCustom, custom, manage: true),
      ],
    );
  }
}
