/// A small, bounded arithmetic grammar. Nothing is evaluated as Dart/JS code.
/// Decimal inputs stay exact fractions; only the displayed division is rounded.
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
      final parser = _Parser(expression);
      final value = parser.expression();
      parser.space();
      if (parser.at != expression.length) {
        throw const FormatException('Check the expression.');
      }
      return Calculation._(result: value.display());
    } on FormatException catch (e) {
      return Calculation._(error: e.message);
    }
  }

  static final _arithmeticSuffix = RegExp(r'[0-9.()+\-−*/×÷ \t]+$');
  static final _binaryOperator = RegExp(r'[0-9.)][ \t]*[+\-−*/×÷]');
  static bool _asciiDigit(int code) => code >= 48 && code <= 57;
  static final _labelBoundary = RegExp(r'[\s:;,=\[({₹$€£]');

  /// Finish the arithmetic at the end of a line without replacing its label.
  /// The explicit {{...}} form can also be used between words.
  static ({int replaceLength, String text})? inlineCompletion(
    String line,
    String trigger,
  ) {
    final String expression;
    final int replaceLength;
    if (trigger == '}') {
      final start = line.lastIndexOf('{{');
      if (start < 0 || !line.endsWith('}')) return null;
      expression = line.substring(start + 2, line.length - 1).trim();
      replaceLength = line.length - start;
    } else {
      final suffix = _arithmeticSuffix.firstMatch(line);
      if (suffix == null) return null;
      final candidate = suffix[0]!;
      // A number attached to a word (for example, 'SKU3150') is part of
      // the word. Whitespace, punctuation, and currency signs can introduce
      // an expression.
      if (suffix.start > 0 &&
          candidate == candidate.trimLeft() &&
          !_labelBoundary.hasMatch(line[suffix.start - 1])) {
        return null;
      }
      // Do not calculate a partial operand after a numeric comma.
      if (suffix.start > 1 &&
          line[suffix.start - 1] == ',' &&
          _asciiDigit(line.codeUnitAt(suffix.start - 2))) {
        return null;
      }
      expression = candidate.trim();
      if (!_binaryOperator.hasMatch(expression)) return null;
      replaceLength = 0;
    }
    final result = evaluate(expression).result;
    if (result == null) return null;
    final spacing = line.endsWith(' ') ? '' : ' ';
    return (
      replaceLength: replaceLength,
      text: trigger == '}' ? '$expression = $result' : '$spacing= $result',
    );
  }

  /// Sum exact source expressions, rather than already-rounded display values.
  static Calculation aggregate(
    Iterable<String> expressions, {
    bool average = false,
  }) {
    try {
      var value = _Fraction(BigInt.zero, BigInt.one), count = 0;
      for (final expression in expressions) {
        if (++count > 50 || expression.length > 512) {
          throw const FormatException('Calculation is too large.');
        }
        final parser = _Parser(expression);
        value = value.add(parser.expression());
        parser.space();
        if (parser.at != expression.length) {
          throw const FormatException('Check the numbers.');
        }
      }
      if (average && count == 0) return const Calculation._();
      if (average) {
        value = value.divide(_Fraction(BigInt.from(count), BigInt.one));
      }
      return Calculation._(result: value.display());
    } on FormatException catch (e) {
      return Calculation._(error: e.message);
    }
  }
}

class _Parser {
  final String source;
  int at = 0, depth = 0, tokens = 0;
  _Parser(this.source);
  void space() {
    while (at < source.length && source[at].trim().isEmpty) {
      at++;
    }
  }

  bool take(String chars) {
    space();
    if (at == source.length || !chars.contains(source[at])) return false;
    if (++tokens > 256) throw const FormatException('Use fewer operations.');
    at++;
    return true;
  }

  _Fraction expression() {
    var value = term();
    while (true) {
      if (take('+')) {
        value = value.add(term());
      } else if (take('-−')) {
        value = value.add(term().negate());
      } else {
        return value;
      }
    }
  }

  _Fraction term() {
    var value = unary();
    while (true) {
      if (take('*×')) {
        value = value.multiply(unary());
      } else if (take('/÷')) {
        value = value.divide(unary());
      } else {
        return value;
      }
    }
  }

  _Fraction unary() {
    if (++depth > 32) {
      throw const FormatException('Too many nested operations.');
    }
    try {
      if (take('+')) return unary();
      if (take('-−')) return unary().negate();
      _Fraction value;
      if (take('(')) {
        value = expression();
        if (!take(')')) throw const FormatException('Close the bracket.');
      } else {
        space();
        final start = at;
        var dots = 0, digits = 0;
        while (at < source.length) {
          final c = source.codeUnitAt(at);
          if (c >= 48 && c <= 57) {
            digits++;
            at++;
          } else if (c == 46 && dots == 0) {
            dots++;
            at++;
          } else {
            break;
          }
        }
        if (digits == 0) throw const FormatException('Enter a number.');
        final number = source.substring(start, at);
        final dot = number.indexOf('.');
        value = _Fraction(
          BigInt.parse(number.replaceAll('.', '')),
          BigInt.from(10).pow(dot < 0 ? 0 : number.length - dot - 1),
        );
      }
      // Percentage always means ÷100: 200 × 10% = 20; 200 + 10% = 200.1.
      if (take('%')) {
        value = value.divide(_Fraction(BigInt.from(100), BigInt.one));
      }
      return value;
    } finally {
      depth--;
    }
  }
}

class _Fraction {
  final BigInt n, d;
  factory _Fraction(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) {
      throw const FormatException('Cannot divide by zero.');
    }
    if (numerator.bitLength > 4096 || denominator.bitLength > 4096) {
      throw const FormatException('Result is too large.');
    }
    final gcd = numerator.gcd(denominator);
    return _Fraction._(
      numerator ~/ gcd * BigInt.from(denominator.sign),
      denominator.abs() ~/ gcd,
    );
  }
  const _Fraction._(this.n, this.d);
  _Fraction negate() => _Fraction(-n, d);
  _Fraction add(_Fraction b) => _Fraction(n * b.d + b.n * d, d * b.d);
  _Fraction multiply(_Fraction b) => _Fraction(n * b.n, d * b.d);
  _Fraction divide(_Fraction b) => _Fraction(n * b.d, d * b.n);
  String display() {
    final scale = BigInt.from(10).pow(12);
    final scaled = n.abs() * scale;
    var rounded = scaled ~/ d;
    if ((scaled % d) * BigInt.two >= d) rounded += BigInt.one;
    final whole = rounded ~/ scale;
    if (whole.toString().length > 128) {
      throw const FormatException('Result is too large.');
    }
    final fraction = (rounded % scale)
        .toString()
        .padLeft(12, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '${n.isNegative && rounded != BigInt.zero ? '-' : ''}$whole${fraction.isEmpty ? '' : '.$fraction'}';
  }
}
