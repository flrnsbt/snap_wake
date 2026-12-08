import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_alarm/core/ml/image_classifier_service.dart';
import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

/// Captures a reference photo of the object a scan challenge should match.
///
/// Push this screen and await the result:
/// ```dart
/// final challenge = await Navigator.of(context).push<AlarmScanChallenge>(
///   MaterialPageRoute(builder: (_) => const ScanReferenceCaptureScreen()),
/// );
/// ```
class ScanReferenceCaptureScreen extends StatefulWidget {
  const ScanReferenceCaptureScreen({super.key});

  static const int _referenceMaxDimension = 640;
  static const int _jpegQuality = 80;

  @override
  State<ScanReferenceCaptureScreen> createState() =>
      _ScanReferenceCaptureScreenState();
}

class _ScanReferenceCaptureScreenState
    extends State<ScanReferenceCaptureScreen> {
  final ImageClassifierService _classifier = ImageClassifierService();
  final TextEditingController _nameController = TextEditingController();

  CameraController? _controller;
  Uint8List? _capturedBytes;
  String? _detectedLabel;
  bool _isClassifying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
    // Warm up the classifier in the background so the first capture can
    // suggest a label without a long delay. Failure is non-fatal.
    _classifier.initialize().catchError((_) {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _controller?.dispose();
    _classifier.dispose();
    super.dispose();
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _error = 'no_camera');
        return;
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() => _error = 'camera_init_failed');
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || _isClassifying) return;

    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _capturedBytes = bytes;
        _detectedLabel = null;
        _isClassifying = true;
      });
      _suggestLabel(bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                    context,
                  )?.scanCaptureFailed ??
                  'Could not take the photo.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _suggestLabel(Uint8List bytes) async {
    try {
      await _classifier.initialize();
      final results = await _classifier.classify(bytes, topK: 1);
      final label = results.isEmpty ? null : results.first.label;
      if (!mounted) return;
      setState(() {
        _detectedLabel = label;
        _isClassifying = false;
        if (_nameController.text.trim().isEmpty && label != null) {
          _nameController.text = label;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _isClassifying = false);
    }
  }

  void _confirm() {
    final bytes = _capturedBytes;
    if (bytes == null) return;

    final encoded = _encodeReference(bytes);
    if (encoded == null) return;

    final name = _nameController.text.trim();
    Navigator.of(context).pop(
      AlarmScanChallenge(
        id: AlarmChallenge.newId('scan'),
        name: name.isEmpty ? _detectedLabel ?? 'Scan object' : name,
        referenceImageBase64: encoded,
        detectedLabel: _detectedLabel,
      ),
    );
  }

  /// Downscales to [_referenceMaxDimension] and encodes as JPEG base64.
  String? _encodeReference(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    final longest = decoded.width > decoded.height
        ? decoded.width
        : decoded.height;
    final image = longest > ScanReferenceCaptureScreen._referenceMaxDimension
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height
                ? ScanReferenceCaptureScreen._referenceMaxDimension
                : null,
            height: decoded.height > decoded.width
                ? ScanReferenceCaptureScreen._referenceMaxDimension
                : null,
          )
        : decoded;

    return base64Encode(
      img.encodeJpg(image, quality: ScanReferenceCaptureScreen._jpegQuality),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);

    return MaxWidth(
      maxWidth: 720,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            localizations?.scanChallengeTitle ?? 'Scan object',
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(child: _buildPreview(localizations)),
              _buildControls(localizations),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(AppLocalizations? localizations) {
    final captured = _capturedBytes;
    if (captured != null) {
      return Center(child: Image.memory(captured, fit: BoxFit.contain));
    }

    final controller = _controller;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error == 'no_camera'
                ? localizations?.scanNoCamera ?? 'No camera found.'
                : localizations?.scanCameraUnavailable ??
                    'Camera is not available.',
            style: const TextStyle(color: Colors.white70),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return CameraPreview(controller);
  }

  Widget _buildControls(AppLocalizations? localizations) {
    final captured = _capturedBytes;
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          if (captured != null) ...[
            TextField(
              controller: _nameController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText:
                    localizations?.scanChallengeNameHint ??
                    'Name this object',
                hintStyle: const TextStyle(color: Colors.white54),
                enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white54),
                ),
                focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white),
                ),
              ),
            ),
            if (_isClassifying)
              Text(
                localizations?.scanClassifying ?? 'Identifying object…',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              )
            else if (_detectedLabel != null)
              Text(
                '${localizations?.scanDetectedAs ?? 'Looks like'}: $_detectedLabel',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton.icon(
                  onPressed: () => setState(() {
                    _capturedBytes = null;
                    _detectedLabel = null;
                  }),
                  icon: const Icon(Icons.replay, color: Colors.white),
                  label: Text(
                    localizations?.scanRetake ?? 'Retake',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _confirm,
                  icon: const Icon(Icons.check),
                  label: Text(
                    localizations?.scanUsePhoto ?? 'Use photo',
                  ),
                ),
              ],
            ),
          ] else
            IconButton.filled(
              iconSize: 36,
              onPressed: _controller?.value.isInitialized == true ? _capture : null,
              icon: const Icon(Icons.camera_alt),
            ),
        ],
      ),
    );
  }
}
