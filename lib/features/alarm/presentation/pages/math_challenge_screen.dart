import 'dart:async';

import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/repositories/challenge_attempt_store.dart';
import 'package:ai_alarm/features/alarm/domain/math_problem.dart';
import 'package:ai_alarm/features/alarm/presentation/utils/challenge_pin_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadButton, ShadCard, ShadTheme;

/// Full-screen math challenge pushed while an alarm is ringing.
///
/// Shows a randomly generated arithmetic problem as multiple choice.
/// A wrong answer generates a new problem; a correct answer pops `true`.
class MathChallengeScreen extends StatefulWidget {
  const MathChallengeScreen({
    super.key,
    required this.challenge,
    this.blockDismiss = false,
    this.onCancel,
    this.alarmId,
    this.attemptStore,
  });

  final AlarmMathChallenge challenge;

  /// When true (alarm ringing flow), back navigation is blocked until the
  /// problem is solved — the user must not abandon an active alarm challenge.
  final bool blockDismiss;

  /// Called after the user verifies their safety PIN to cancel the alarm.
  /// When null, the emergency cancel button is hidden (e.g. test mode).
  final Future<void> Function()? onCancel;

  /// Alarm this challenge belongs to; together with [attemptStore] it gates
  /// the cancel button behind consecutive wrong answers. Both are null in
  /// test mode.
  final String? alarmId;
  final ChallengeAttemptStore? attemptStore;

  @override
  State<MathChallengeScreen> createState() => _MathChallengeScreenState();
}

class _MathChallengeScreenState extends State<MathChallengeScreen> {
  late final MathProblemGenerator _generator = MathProblemGenerator();
  late MathProblem _problem = _generator.generate();
  bool _wrongAnswer = false;
  bool _cancelled = false;
  int _consecutiveFailures = 0;

  bool get _showCancelButton =>
      widget.onCancel != null &&
      _consecutiveFailures >= ChallengeAttemptStore.requiredConsecutiveFailures;

  @override
  void initState() {
    super.initState();
    final store = widget.attemptStore;
    final alarmId = widget.alarmId;
    if (store != null && alarmId != null) {
      _consecutiveFailures = store.consecutiveFailures(alarmId);
    }
  }

  Future<void> _recordFailure() async {
    final store = widget.attemptStore;
    final alarmId = widget.alarmId;
    if (store == null || alarmId == null) return;
    final count = await store.recordMathFailure(alarmId);
    if (mounted) setState(() => _consecutiveFailures = count);
  }

  Future<void> _requestCancel() async {
    final verified = await showChallengePinEntryDialog(context);
    if (!verified || !mounted) return;
    setState(() => _cancelled = true);
    Navigator.of(context).pop(false);
    await widget.onCancel?.call();
  }

  void _answer(int value) {
    if (value == _problem.answer) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _problem = _generator.generate();
      _wrongAnswer = true;
    });
    unawaited(_recordFailure());
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return MaxWidth(
      child: PopScope(
        canPop: !widget.blockDismiss || _cancelled,
        child: ShadScaffold(
          appBar: ShadAppBar(title: localizations.challengeMathTitle),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          LucideIcons.calculator,
                          size: 48,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          localizations.mathChallengeInstruction,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.muted,
                        ),
                        const SizedBox(height: 24),
                        ShadCard(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 32,
                            ),
                            child: Text(
                              _problem.expression,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.h1,
                            ),
                          ),
                        ),
                        if (_wrongAnswer) ...[
                          const SizedBox(height: 12),
                          Text(
                            localizations.mathChallengeWrongAnswer,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.small.copyWith(
                              color: theme.colorScheme.destructive,
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        for (final option in _problem.options) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: ShadButton.outline(
                              expands: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              onPressed: () => _answer(option),
                              child: Text(
                                '$option',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.h3,
                              ),
                            ),
                          ),
                        ],
                        if (_showCancelButton) ...[
                          const SizedBox(height: 16),
                          ShadButton.outline(
                            onPressed: _requestCancel,
                            leading: const Icon(LucideIcons.lifeBuoy, size: 16),
                            child: Text(localizations.challengeCancelAlarm),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
