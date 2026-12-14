import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:ai_alarm/features/alarm/data/services/challenge_pin_service.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadInput, ShadTheme;

/// Outcome of the PIN setup dialog.
enum ChallengePinSetupResult { saved, skipped, cancelled }

/// Shows the PIN verification dialog used by challenge screens when the user
/// asks to cancel an alarm they cannot complete.
///
/// Returns true only when the entered PIN matches the stored one.
Future<bool> showChallengePinEntryDialog(BuildContext context) async {
  final verified = await showAppAdaptiveDialog<bool>(
    context: context,
    title: Text(context.tr.challengePinVerifyTitle),
    description: Text(context.tr.challengePinVerifyDescription),
    contentBuilder: (_) => const _PinEntryContent(verifyMode: true),
  );
  return verified ?? false;
}

/// Shows the PIN creation/change dialog, with a clear explanation of why the
/// PIN exists. When [allowSkip] is true an extra "not now" action lets the
/// caller continue without a PIN.
Future<ChallengePinSetupResult> showChallengePinSetupDialog(
  BuildContext context, {
  bool allowSkip = false,
}) async {
  final result = await showAppAdaptiveDialog<Object>(
    context: context,
    title: Text(context.tr.challengePinSetupTitle),
    description: Text(context.tr.challengePinSetupDescription),
    contentBuilder: (_) =>
        _PinEntryContent(verifyMode: false, allowSkip: allowSkip),
  );
  return switch (result) {
    true => ChallengePinSetupResult.saved,
    'skip' => ChallengePinSetupResult.skipped,
    _ => ChallengePinSetupResult.cancelled,
  };
}

class _PinEntryContent extends StatefulWidget {
  const _PinEntryContent({required this.verifyMode, this.allowSkip = false});

  /// True asks for the existing PIN; false asks to create a new one.
  final bool verifyMode;
  final bool allowSkip;

  @override
  State<_PinEntryContent> createState() => _PinEntryContentState();
}

class _PinEntryContentState extends State<_PinEntryContent> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  final ValueNotifier<String?> _error = ValueNotifier(null);
  bool _busy = false;

  ChallengePinService? get _pinService {
    try {
      return context.read<ChallengePinService>();
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    _error.dispose();
    super.dispose();
  }

  String? _validate() {
    final l10n = context.tr;
    final pin = _pinController.text;
    if (widget.verifyMode) {
      return pin.isEmpty ? l10n.challengePinRequired : null;
    }
    if (!ChallengePinService.isValidPin(pin)) {
      return l10n.challengePinInvalid;
    }
    if (_confirmController.text != pin) {
      return l10n.challengePinMismatch;
    }
    return null;
  }

  Future<void> _submit() async {
    final service = _pinService;
    if (service == null) return;
    final validationError = _validate();
    if (validationError != null) {
      _error.value = validationError;
      return;
    }
    setState(() => _busy = true);
    try {
      final success = widget.verifyMode
          ? await service.verifyPin(_pinController.text)
          : await service.setPin(_pinController.text);
      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _busy = false);
        _error.value = widget.verifyMode
            ? context.tr.challengePinIncorrect
            : null;
      }
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          ShadInput(
            controller: _pinController,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            placeholder: Text(l10n.challengePinHint),
            onChanged: (_) => _error.value = null,
            onSubmitted: (_) => _submit(),
          ),
          if (!widget.verifyMode)
            ShadInput(
              controller: _confirmController,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              placeholder: Text(l10n.challengePinConfirmHint),
              onChanged: (_) => _error.value = null,
              onSubmitted: (_) => _submit(),
            ),
          ValueListenableBuilder<String?>(
            valueListenable: _error,
            builder: (context, error, _) {
              if (error == null) return const SizedBox.shrink();
              return Text(
                error,
                style: theme.textTheme.small.copyWith(
                  color: theme.colorScheme.destructive,
                ),
              );
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              if (widget.allowSkip && !widget.verifyMode) ...[
                ShadButton.outline(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: Text(l10n.cancel),
                ),
                ShadButton.outline(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).pop('skip'),
                  child: Text(l10n.challengePinSkip),
                ),
              ] else
                ShadButton.outline(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).pop(null),
                  child: Text(l10n.cancel),
                ),
              ShadButton(
                onPressed: _busy ? null : _submit,
                leading: _busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        widget.verifyMode
                            ? LucideIcons.lockOpen
                            : LucideIcons.lock,
                        size: 15,
                      ),
                child: Text(
                  widget.verifyMode
                      ? l10n.challengePinVerify
                      : l10n.challengePinSave,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
