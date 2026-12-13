import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/max_width.dart';
import 'package:ai_alarm/core/widgets/shad_app_bar.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/domain/math_problem.dart';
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
  });

  final AlarmMathChallenge challenge;

  /// When true (alarm ringing flow), back navigation is blocked until the
  /// problem is solved — the user must not abandon an active alarm challenge.
  final bool blockDismiss;

  @override
  State<MathChallengeScreen> createState() => _MathChallengeScreenState();
}

class _MathChallengeScreenState extends State<MathChallengeScreen> {
  late final MathProblemGenerator _generator = MathProblemGenerator();
  late MathProblem _problem = _generator.generate();
  bool _wrongAnswer = false;

  void _answer(int value) {
    if (value == _problem.answer) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _problem = _generator.generate();
      _wrongAnswer = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.tr;
    final theme = ShadTheme.of(context);

    return MaxWidth(
      child: PopScope(
        canPop: !widget.blockDismiss,
        child: ShadScaffold(
          appBar: ShadAppBar(title: localizations.challengeMathTitle),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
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
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        onPressed: () => _answer(option),
                        child: Text(
                          '$option',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.h3,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
