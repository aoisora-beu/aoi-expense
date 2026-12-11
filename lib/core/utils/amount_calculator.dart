/// Lightweight arithmetic expression evaluator for `+`, `-`, `*` (`×`), `/` (`÷`)
/// used by the transaction amount calculator.
class AmountCalculator {
  /// Evaluates [expression] and returns the finite non-negative result,
  /// or `null` if the expression is incomplete/invalid.
  static double? evaluate(String expression) {
    final normalized = expression
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll(' ', '')
        .trim();
    if (normalized.isEmpty) return null;

    final tokens = _tokenize(normalized);
    if (tokens == null || tokens.isEmpty) return null;

    try {
      final parser = _Parser(tokens);
      final result = parser.parseExpression();
      if (!parser.isAtEnd || result.isNaN || result.isInfinite) {
        return null;
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  static List<String>? _tokenize(String input) {
    final tokens = <String>[];
    final buffer = StringBuffer();

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if ((ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) || ch == '.') {
        buffer.write(ch);
      } else if (ch == '+' || ch == '-' || ch == '*' || ch == '/') {
        if (buffer.isNotEmpty) {
          tokens.add(buffer.toString());
          buffer.clear();
        } else if (ch == '-' &&
            (tokens.isEmpty ||
                tokens.last == '+' ||
                tokens.last == '-' ||
                tokens.last == '*' ||
                tokens.last == '/')) {
          buffer.write(ch);
          continue;
        } else {
          return null;
        }
        tokens.add(ch);
      } else {
        return null;
      }
    }

    if (buffer.isNotEmpty) {
      tokens.add(buffer.toString());
    }
    return tokens;
  }
}

class _Parser {
  _Parser(this.tokens);

  final List<String> tokens;
  int pos = 0;

  bool get isAtEnd => pos >= tokens.length;

  double parseExpression() {
    var value = parseTerm();
    while (!isAtEnd && (tokens[pos] == '+' || tokens[pos] == '-')) {
      final op = tokens[pos++];
      final right = parseTerm();
      value = op == '+' ? value + right : value - right;
    }
    return value;
  }

  double parseTerm() {
    var value = parseFactor();
    while (!isAtEnd && (tokens[pos] == '*' || tokens[pos] == '/')) {
      final op = tokens[pos++];
      final right = parseFactor();
      if (op == '/') {
        if (right == 0) throw StateError('Division by zero');
        value /= right;
      } else {
        value *= right;
      }
    }
    return value;
  }

  double parseFactor() {
    if (isAtEnd) throw StateError('Unexpected end');
    final token = tokens[pos++];
    return double.parse(token);
  }
}
