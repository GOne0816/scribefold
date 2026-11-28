import 'calculation.dart';

enum ColumnSummary { total, average }

/// Stable column identities are created only on opting into calculations.
/// Missing references remain explicit errors after a source column is deleted.
class TableCalculations {
  final List<String> columns;
  final Map<String, ColumnSummary> summaries;
  final Map<String, List<String>> products;
  TableCalculations({
    required List<String> columns,
    Map<String, ColumnSummary> summaries = const {},
    Map<String, List<String>> products = const {},
  }) : columns = List.unmodifiable(columns),
       summaries = Map.unmodifiable(summaries),
       products = Map.unmodifiable(
         products.map((k, v) => MapEntry(k, List<String>.unmodifiable(v))),
       ) {
    if (columns.isEmpty ||
        columns.length > 12 ||
        columns.toSet().length != columns.length ||
        columns.any((c) => c.isEmpty || c.length > 80) ||
        summaries.keys.any((c) => !columns.contains(c)) ||
        products.entries.any(
          (e) =>
              !columns.contains(e.key) ||
              e.value.length != 2 ||
              e.value.any(
                (c) =>
                    c.isEmpty ||
                    c.length > 80 ||
                    c == e.key ||
                    products.containsKey(c),
              ),
        )) {
      throw const FormatException('Invalid table calculations.');
    }
  }
  TableCalculations copyWith({
    List<String>? columns,
    Map<String, ColumnSummary>? summaries,
    Map<String, List<String>>? products,
  }) => TableCalculations(
    columns: columns ?? this.columns,
    summaries: summaries ?? this.summaries,
    products: products ?? this.products,
  );
  Map<String, dynamic> toJson() => {
    'columns': columns,
    'summaries': summaries.map((k, v) => MapEntry(k, v.name)),
    'products': products,
  };
  factory TableCalculations.fromJson(Map<String, dynamic> j) =>
      TableCalculations(
        columns: List<String>.from(j['columns'] as List),
        summaries: (j['summaries'] as Map).map(
          (k, v) =>
              MapEntry(k as String, ColumnSummary.values.byName(v as String)),
        ),
        products: (j['products'] as Map).map(
          (k, v) => MapEntry(k as String, List<String>.from(v as List)),
        ),
      );
}

class TableNumber {
  final String? expression, result, error;
  bool get blank => expression == null && error == null;
  const TableNumber({this.expression, this.result, this.error});
  static TableNumber parse(String text) {
    final value = text.trim();
    if (value.isEmpty) return const TableNumber();
    if (value.length > 128) return const TableNumber(error: 'Number too large');
    // Grouped commas accept western and Indian grouping; arbitrary commas,
    // currencies, identifiers and expressions never silently become numbers.
    if (!RegExp(
      r'^[+\-−]?(?:(?:\d+(?:\.\d*)?|\.\d+)|(?:\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})(?:\.\d*)?)$',
    ).hasMatch(value)) {
      return const TableNumber(error: 'Not a number');
    }
    final expression = value.replaceAll(',', '');
    final computed = Calculation.evaluate(expression);
    return TableNumber(
      expression: expression,
      result: computed.result,
      error: computed.error,
    );
  }
}

class TableSummaryValue {
  final String? result, error;
  final int numbers, ignored;
  const TableSummaryValue({
    this.result,
    this.error,
    this.numbers = 0,
    this.ignored = 0,
  });
}
