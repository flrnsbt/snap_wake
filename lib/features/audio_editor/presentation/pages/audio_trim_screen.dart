import 'dart:async';
import 'dart:typed_data';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/utils/audio_mime.dart';
import 'package:ai_alarm/features/audio_editor/data/services/wav_audio.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

/// Outcome of the trim editor. For WAV files [bytes] is the physically
/// trimmed audio; for other formats it is the original bytes and the trim
/// window is carried as playback offsets instead.
class AudioTrimResult {
  const AudioTrimResult({
    required this.bytes,
    this.trimStartMs,
    this.trimEndMs,
  });

  final Uint8List bytes;
  final int? trimStartMs;
  final int? trimEndMs;
}

/// Trim editor for an imported audio file. WAV files are cut losslessly;
/// other formats keep the original bytes and store trim offsets that are
/// honored at playback time.
class AudioTrimScreen extends StatefulWidget {
  const AudioTrimScreen({super.key, required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;

  @override
  State<AudioTrimScreen> createState() => _AudioTrimScreenState();
}

class _AudioTrimScreenState extends State<AudioTrimScreen> {
  static const double _minSelectionMs = 100;

  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _positionSubscription;

  WavInfo? _wavInfo;
  List<double> _peaks = const [];
  double _durationMs = 0;
  double _startMs = 0;
  double _endMs = 0;
  bool _loading = true;
  bool _playing = false;
  bool _loadFailed = false;

  bool get _isWav => _wavInfo?.isSupported ?? false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = WavAudio.parse(widget.bytes);
    if (info != null && info.isSupported) {
      setState(() {
        _wavInfo = info;
        _durationMs = info.durationSeconds * 1000;
        _endMs = _durationMs;
        _peaks = WavAudio.waveformPeaks(widget.bytes, info);
        _loading = false;
      });
      return;
    }

    // Non-WAV (or exotic WAV): get the duration from the player.
    try {
      await _player.setSource(
        BytesSource(widget.bytes, mimeType: audioMimeTypeFor(widget.bytes)),
      );
      final duration = await _player.getDuration();
      if (!mounted) return;
      final ms = (duration?.inMilliseconds ?? 0).toDouble();
      setState(() {
        _durationMs = ms;
        _endMs = ms;
        _loading = false;
        _loadFailed = ms <= 0;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePreview() async {
    if (_playing) {
      await _player.stop();
      setState(() => _playing = false);
      return;
    }

    await _player.stop();
    try {
      await _player.play(
        BytesSource(widget.bytes, mimeType: audioMimeTypeFor(widget.bytes)),
      );
      await _player.seek(Duration(milliseconds: _startMs.round()));
    } catch (_) {
      if (mounted) setState(() => _playing = false);
      return;
    }

    _positionSubscription?.cancel();
    _positionSubscription = _player.onPositionChanged.listen((position) {
      if (position.inMilliseconds >= _endMs && _playing) {
        _player.stop();
        setState(() => _playing = false);
      }
    });
    _player.onPlayerComplete.first.then((_) {
      if (mounted) setState(() => _playing = false);
    });
    setState(() => _playing = true);
  }

  void _onSelectionChanged(double start, double end) {
    setState(() {
      _startMs = start.clamp(0, _endMs - _minSelectionMs);
      _endMs = end.clamp(_startMs + _minSelectionMs, _durationMs);
    });
  }

  void _save() {
    final trimmed = _isWav && _startMs > 0 || _isWav && _endMs < _durationMs;
    if (_isWav && trimmed) {
      final result = WavAudio.trim(
        widget.bytes,
        _wavInfo!,
        startSeconds: _startMs / 1000,
        endSeconds: _endMs / 1000,
      );
      Navigator.of(context).pop(AudioTrimResult(bytes: result.bytes));
      return;
    }

    final hasOffsetTrim = _startMs > 0 || _endMs < _durationMs;
    Navigator.of(context).pop(
      AudioTrimResult(
        bytes: widget.bytes,
        trimStartMs: hasOffsetTrim ? _startMs.round() : null,
        trimEndMs: hasOffsetTrim ? _endMs.round() : null,
      ),
    );
  }

  String _formatMs(double ms) {
    final totalSeconds = (ms / 1000).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadFailed || _durationMs <= 0
            ? Center(
                child: Text(
                  context.tr.audioTrimLoadFailed,
                  style: theme.textTheme.bodyMedium,
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_peaks.isNotEmpty)
                    _Waveform(
                      peaks: _peaks,
                      startFraction: _startMs / _durationMs,
                      endFraction: _endMs / _durationMs,
                    )
                  else
                    Container(
                      height: 120,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.audioWaveform,
                          size: 40,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  RangeSlider(
                    values: RangeValues(_startMs, _endMs),
                    min: 0,
                    max: _durationMs,
                    onChanged: (values) =>
                        _onSelectionChanged(values.start, values.end),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_formatMs(_startMs)),
                      Text(
                        _formatMs(_endMs - _startMs),
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(_formatMs(_durationMs)),
                    ],
                  ),
                  if (!_isWav)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        context.tr.audioTrimFormatNote,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: 12,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _togglePreview,
                        icon: Icon(
                          _playing ? LucideIcons.square : LucideIcons.play,
                        ),
                        label: Text(
                          _playing
                              ? context.tr.audioTrimStop
                              : context.tr.audioTrimPreview,
                        ),
                      ),
                      FilledButton(
                        onPressed: _save,
                        child: Text(context.tr.saveAlarm),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform({
    required this.peaks,
    required this.startFraction,
    required this.endFraction,
  });

  final List<double> peaks;
  final double startFraction;
  final double endFraction;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 120,
      child: CustomPaint(
        painter: _WaveformPainter(
          peaks: peaks,
          startFraction: startFraction,
          endFraction: endFraction,
          barColor: Theme.of(context).colorScheme.primary,
          dimColor: Theme.of(context).colorScheme.onSurface
              .withValues(alpha: 0.15),
          trackColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.peaks,
    required this.startFraction,
    required this.endFraction,
    required this.barColor,
    required this.dimColor,
    required this.trackColor,
  });

  final List<double> peaks;
  final double startFraction;
  final double endFraction;
  final Color barColor;
  final Color dimColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = trackColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      bg,
    );

    final barWidth = size.width / peaks.length;
    final gap = barWidth * 0.3;

    for (var i = 0; i < peaks.length; i++) {
      final fraction = i / peaks.length;
      final selected = fraction >= startFraction && fraction <= endFraction;
      final height = (peaks[i] * size.height * 0.9).clamp(2.0, size.height);
      final rect = Rect.fromLTWH(
        i * barWidth,
        (size.height - height) / 2,
        barWidth - gap,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1)),
        Paint()..color = selected ? barColor : dimColor,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) {
    return oldDelegate.peaks != peaks ||
        oldDelegate.startFraction != startFraction ||
        oldDelegate.endFraction != endFraction;
  }
}
