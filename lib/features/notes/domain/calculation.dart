import 'package:inline_math_engine/inline_math_engine.dart';

/// Adapts the package's results to note previews, Quill edits and table cells.
class Calculation {
  final String? result, error;
  const Calculation._({this.result, this.error});
  static String preview(String expression) {
    var end = expression.length.clamp(0, 512);
    if (end < expression.length &&
        end > 0 &&
        expression.codeUnitAt(end - 1) >= 0xd800 &&
        expression.codeUnitAt(end - 1) <= 0xdbff) {
      end--;
    }
    final result = evaluate(expression).result;
    return '${expression.substring(0, end)}${end < expression.length ? '…' : ''}${result == null ? '' : '\n= $result'}';
  }

  static Calculation evaluate(String expression) {
    if (expression.trim().isEmpty) return const Calculation._();
    if (expression.length > 512) {
      return const Calculation._(
        error: 'Use a shorter expression (512 characters).',
      );
    }
    try {
      return Calculation._(result: InlineMath.evaluate(expression));
    } on FormatException catch (e) {
      return Calculation._(error: e.message);
    }
  }

  /// Return just the edit needed so Quill can preserve the surrounding styles.
  static ({int replaceLength, String text})? inlineCompletion(
    String line,
    String trigger,
  ) {
    if (trigger == '}') {
      final start = line.lastIndexOf('{{');
      if (start < 0 || !line.endsWith('}')) return null;
      final source = '${line.substring(start)}}';
      final completed = InlineMath.complete(source);
      if (completed == source) return null;
      return (replaceLength: line.length - start, text: completed);
    }
    if (trigger != '=') return null;
    final match = InlineMath.calculate(line);
    if (match == null) return null;
    final spacing = line.endsWith(' ') ? '' : ' ';
    return (replaceLength: 0, text: '$spacing= ${match.value}');
  }

  static Calculation aggregate(
    Iterable<String> expressions, {
    bool average = false,
  }) {
    // An empty average is displayed as a dash in Scribefold.
    if (average && expressions.isEmpty) return const Calculation._();
    try {
      return Calculation._(
        result: InlineMath.aggregate(expressions, average: average),
      );
    } on FormatException catch (e) {
      return Calculation._(error: e.message);
    }
  }
}
