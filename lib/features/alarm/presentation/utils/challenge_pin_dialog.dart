import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/utils/app_dialogs.dart';
import 'package:ai_alarm/features/alarm/data/services/challenge_pin_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadInput, ShadSonner, ShadTheme, ShadToast;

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
  final service = context.read<ChallengePinService?>();
  if (service == null) return ChallengePinSetupResult.cancelled;
  final bool hasPin;
  try {
    hasPin = await service.hasPin();
  } catch (_) {
    if (context.mounted) {
      ShadSonner.of(context)
          .show(ShadToast(title: Text(context.tr.challengePinStorageError)));
    }
    return ChallengePinSetupResult.cancelled;
  }
  if (!context.mounted) return ChallengePinSetupResult.cancelled;
  final l10n = context.tr;

  final result = await showAppAdaptiveDialog<Object>(
    context: context,
    title: Text(
      hasPin ? l10n.challengePinChangeTitle : l10n.challengePinSetupTitle,
    ),
    description: Text(
      hasPin
          ? l10n.challengePinChangeDescription
          : l10n.challengePinSetupDescription,
    ),
    contentBuilder: (_) => _PinEntryContent(
      verifyMode: false,
      requiresCurrentPin: hasPin,
      allowSkip: allowSkip && !hasPin,
    ),
  );
  return switch (result) {
    true => ChallengePinSetupResult.saved,
    'skip' => ChallengePinSetupResult.skipped,
    _ => ChallengePinSetupResult.cancelled,
  };
}

class _PinEntryContent extends StatefulWidget {
  const _PinEntryContent({
    required this.verifyMode,
    this.requiresCurrentPin = false,
    this.allowSkip = false,
  });

  /// True verifies the PIN to cancel a ringing alarm.
  final bool verifyMode;
  final bool requiresCurrentPin;
  final bool allowSkip;

  @override
  State<_PinEntryContent> createState() => _PinEntryContentState();
}

class _PinEntryContentState extends State<_PinEntryContent> {
  final TextEditingController _currentController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  final ValueNotifier<String?> _error = ValueNotifier(null);
  bool _busy = false;

  @override
  void dispose() {
    _currentController.dispose();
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
    if (widget.requiresCurrentPin && _currentController.text.isEmpty) {
      return l10n.challengeCurrentPinRequired;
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
    if (_busy) return;
    final service = context.read<ChallengePinService?>();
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
          : await service.setPin(
              _pinController.text,
              currentPin: widget.requiresCurrentPin
                  ? _currentController.text
                  : null,
            );
      if (!mounted) return;
      if (success) {
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          Navigator.of(context).pop(true);
        }
      } else {
        _error.value = widget.verifyMode || widget.requiresCurrentPin
            ? context.tr.challengePinIncorrect
            : context.tr.challengePinChanged;
      }
    } catch (_) {
      if (mounted) _error.value = context.tr.challengePinStorageError;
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
          if (widget.requiresCurrentPin)
            ShadInput(
              controller: _currentController,
              autofocus: true,
              obscureText: true,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              placeholder: Text(l10n.challengeCurrentPinHint),
              onChanged: (_) => _error.value = null,
            ),
          ShadInput(
            controller: _pinController,
            autofocus: !widget.requiresCurrentPin,
            obscureText: true,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            textInputAction: widget.verifyMode
                ? TextInputAction.done
                : TextInputAction.next,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            placeholder: Text(
              widget.requiresCurrentPin
                  ? l10n.challengeNewPinHint
                  : l10n.challengePinHint,
            ),
            onChanged: (_) => _error.value = null,
            onSubmitted: widget.verifyMode ? (_) => _submit() : null,
          ),
          if (!widget.verifyMode)
            ShadInput(
              controller: _confirmController,
              obscureText: true,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              placeholder: Text(l10n.challengePinConfirmHint),
              onChanged: (_) => _error.value = null,
              onSubmitted: (_) => _submit(),
            ),
          if (widget.requiresCurrentPin)
            Text(
              kIsWeb
                  ? l10n.challengePinForgottenWeb
                  : l10n.challengePinForgotten,
              style: theme.textTheme.muted,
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
