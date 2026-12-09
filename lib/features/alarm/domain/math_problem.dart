import 'dart:math';

/// A generated arithmetic problem with one correct answer and three
/// distractors, displayed as multiple-choice options.
class MathProblem {
  const MathProblem({
    required this.expression,
    required this.answer,
    required this.options,
  });

  /// Human-readable expression, e.g. `47 + 25 = ?`.
  final String expression;
  final int answer;

  /// All selectable answers including [answer], shuffled.
  final List<int> options;
}

/// Generates quick mental-math problems for [AlarmMathChallenge]s.
///
/// Operations are weighted toward addition/subtraction with two-digit
/// operands; multiplication uses small tables and division always produces
/// an exact integer result.
class MathProblemGenerator {
  MathProblemGenerator({Random? random}) : _random = random ?? Random();

  final Random _random;

  MathProblem generate() {
    final problem = switch (_random.nextInt(4)) {
      0 => _generateAddSubtract(),
      1 => _generateAddSubtract(),
      2 => _generateMultiply(),
      _ => _generateDivide(),
    };
    return problem;
  }

  MathProblem _build(String expression, int answer, int maxOption) {
    final options = <int>{answer};
    var guard = 0;
    while (options.length < 4 && guard < 50) {
      guard++;
      final offset = _random.nextInt(21) - 10;
      final candidate = answer + (offset == 0 ? 3 : offset);
      if (candidate >= 0 && candidate <= maxOption) options.add(candidate);
    }
    final shuffled = options.toList()..shuffle(_random);
    return MathProblem(
      expression: expression,
      answer: answer,
      options: shuffled,
    );
  }

  MathProblem _generateAddSubtract() {
    final a = _random.nextInt(90) + 10;
    final b = _random.nextInt(90) + 10;
    if (_random.nextBool()) {
      return _build('$a + $b = ?', a + b, 200);
    }
    final (x, y) = a >= b ? (a, b) : (b, a);
    return _build('$x − $y = ?', x - y, 200);
  }

  MathProblem _generateMultiply() {
    final a = _random.nextInt(10) + 3;
    final b = _random.nextInt(10) + 3;
    return _build('$a × $b = ?', a * b, 200);
  }

  MathProblem _generateDivide() {
    final divisor = _random.nextInt(9) + 2;
    final quotient = _random.nextInt(12) + 2;
    final dividend = divisor * quotient;
    return _build('$dividend ÷ $divisor = ?', quotient, 60);
  }
}
