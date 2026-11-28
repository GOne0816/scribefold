import 'package:uuid/uuid.dart';

import 'calculation.dart';
import 'table_calculations.dart';

/// Portable rich-text cells. Stable IDs keep edits attached to their cell when
/// rows/columns are inserted; there are no editor controllers in stored JSON.
class NoteTableCell {
  final String id;
  final List<dynamic> delta;
  NoteTableCell({String? id, List<dynamic>? delta})
    : id = id ?? const Uuid().v4(),
      delta = List.unmodifiable(
        delta ??
            const [
              {'insert': '\n'},
            ],
      );
  String get text {
    final raw = delta.map((op) => op['insert'] as String).join();
    return raw.endsWith('\n') ? raw.substring(0, raw.length - 1) : raw;
  }

  String get alignment =>
      delta.reversed
          .map((op) => (op['attributes'] as Map?)?['align'])
          .whereType<String>()
          .firstOrNull ??
      'left';
  NoteTableCell copyWith({List<dynamic>? delta}) =>
      NoteTableCell(id: id, delta: delta ?? this.delta);
  Map<String, dynamic> toJson() => {'id': id, 'delta': delta};
  factory NoteTableCell.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final delta = json['delta'];
    if (id is! String || id.isEmpty || delta is! List || delta.isEmpty) {
      throw const FormatException('Invalid table cell.');
    }
    for (final raw in delta) {
      if (raw is! Map ||
          raw['insert'] is! String ||
          (raw['attributes'] != null && raw['attributes'] is! Map)) {
        throw const FormatException('Table cells require text-only deltas.');
      }
    }
    if (!(delta.last['insert'] as String).endsWith('\n')) {
      throw const FormatException('Table cells require a terminal newline.');
    }
    return NoteTableCell(id: id, delta: delta);
  }
}

class NoteTable {
  static const maxRows = 50, maxColumns = 12;
  final List<List<NoteTableCell>> rows;
  final bool hasHeader;
  final TableCalculations? calculations;
  NoteTable({
    List<List<NoteTableCell>>? rows,
    this.hasHeader = true,
    this.calculations,
  }) : rows = List.unmodifiable(
         (rows ??
                 List.generate(
                   2,
                   (_) => List.generate(2, (_) => NoteTableCell()),
                 ))
             .map((row) => List<NoteTableCell>.unmodifiable(row)),
       ) {
    if (this.rows.isEmpty ||
        this.rows.length > maxRows ||
        columnCount == 0 ||
        columnCount > maxColumns ||
        (calculations != null && calculations!.columns.length != columnCount) ||
        this.rows.any((r) => r.length != columnCount) ||
        this.rows.expand((r) => r).map((c) => c.id).toSet().length !=
            rowCount * columnCount) {
      throw const FormatException('Invalid table dimensions or cell IDs.');
    }
  }
  int get rowCount => rows.length;
  int get columnCount => rows.first.length;
  bool get isEmpty =>
      !hasCalculations &&
      rows.every((r) => r.every((c) => c.text.trim().isEmpty));
  late final String text = [
    for (var r = 0; r < rowCount; r++)
      [for (var c = 0; c < columnCount; c++) displayTextAt(r, c)].join('\t'),
    if (calculations?.summaries.isNotEmpty == true)
      [for (var c = 0; c < columnCount; c++) summaryText(c)].join('\t'),
  ].join('\n');
  Map<String, dynamic> toJson() => {
    'hasHeader': hasHeader,
    'rows': rows.map((r) => r.map((c) => c.toJson()).toList()).toList(),
    if (calculations != null) 'calculations': calculations!.toJson(),
  };
  factory NoteTable.fromJson(Map<String, dynamic> json) {
    if (json['rows'] is! List || json['hasHeader'] is! bool) {
      throw const FormatException('Invalid table.');
    }
    return NoteTable(
      hasHeader: json['hasHeader'] as bool,
      calculations: json['calculations'] is Map
          ? TableCalculations.fromJson(
              Map<String, dynamic>.from(json['calculations'] as Map),
            )
          : null,
      rows: (json['rows'] as List).map((row) {
        // Cloud rows use a map wrapper because Firestore cannot store nested
        // arrays. Local files, clipboard and historical hashes retain lists.
        final cells = row is Map ? row['cells'] : row;
        if (cells is! List) throw const FormatException('Invalid table row.');
        return cells
            .map(
              (c) =>
                  NoteTableCell.fromJson(Map<String, dynamic>.from(c as Map)),
            )
            .toList();
      }).toList(),
    );
  }
  NoteTable setCell(int row, int column, List<dynamic> delta) =>
      isComputed(row, column)
      ? this
      : NoteTable(
          hasHeader: hasHeader,
          calculations: calculations,
          rows: [
            for (var r = 0; r < rowCount; r++)
              [
                for (var c = 0; c < columnCount; c++)
                  r == row && c == column
                      ? rows[r][c].copyWith(delta: delta)
                      : rows[r][c],
              ],
          ],
        );
  NoteTable toggleHeader() =>
      NoteTable(rows: rows, hasHeader: !hasHeader, calculations: calculations);
  NoteTable insertRow(int at) {
    if (rowCount >= maxRows) return this;
    return NoteTable(
      hasHeader: hasHeader,
      calculations: calculations,
      rows: [...rows]
        ..insert(
          at.clamp(0, rowCount),
          List.generate(columnCount, (_) => NoteTableCell()),
        ),
    );
  }

  NoteTable insertColumn(int at) {
    if (columnCount >= maxColumns) return this;
    return NoteTable(
      hasHeader: hasHeader,
      calculations: calculations?.copyWith(
        columns: [...calculations!.columns]
          ..insert(at.clamp(0, columnCount), const Uuid().v4()),
      ),
      rows: [
        for (final row in rows)
          [...row]..insert(at.clamp(0, columnCount), NoteTableCell()),
      ],
    );
  }

  NoteTable removeRow(int at) => rowCount <= 1
      ? this
      : NoteTable(
          hasHeader: hasHeader,
          rows: [...rows]..removeAt(at),
          calculations: calculations,
        );
  NoteTable removeColumn(int at) => columnCount <= 1
      ? this
      : NoteTable(
          hasHeader: hasHeader,
          calculations: calculations?.copyWith(
                  columns: [...calculations!.columns]..removeAt(at),
                  summaries: {...calculations!.summaries}
                    ..remove(calculations!.columns[at]),
                  products: {...calculations!.products}
                    ..remove(calculations!.columns[at]),
                ),
          rows: [
            for (final row in rows) [...row]..removeAt(at),
          ],
        );
  bool get hasCalculations =>
      calculations != null &&
      (calculations!.summaries.isNotEmpty || calculations!.products.isNotEmpty);
  bool isComputed(int row, int column) =>
      !(hasHeader && row == 0) &&
      calculations?.products.containsKey(calculations!.columns[column]) == true;
  String columnName(int column) =>
      hasHeader && rows.first[column].text.trim().isNotEmpty
      ? rows.first[column].text.trim()
      : 'Column ${column + 1}';
  final _numberCache = <(int, int), TableNumber>{};
  final _summaryCache = <int, TableSummaryValue>{};
  TableNumber numberAt(int row, int column) =>
      _numberCache.putIfAbsent((row, column), () => _numberAt(row, column));
  TableNumber _numberAt(int row, int column) {
    if (!isComputed(row, column)) {
      return TableNumber.parse(rows[row][column].text);
    }
    final config = calculations!,
        sources = calculations!.products[calculations!.columns[column]]!;
    final left = config.columns.indexOf(sources[0]),
        right = config.columns.indexOf(sources[1]);
    if (left < 0 || right < 0) {
      return const TableNumber(error: 'Source column removed');
    }
    final a = TableNumber.parse(rows[row][left].text),
        b = TableNumber.parse(rows[row][right].text);
    if (a.error != null || b.error != null) {
      return const TableNumber(error: 'Check source numbers');
    }
    if (a.blank || b.blank) return const TableNumber();
    final expression = '(${a.expression})*(${b.expression})';
    final value = Calculation.evaluate(expression);
    return TableNumber(
      expression: expression,
      result: value.result,
      error: value.error,
    );
  }

  String displayTextAt(int row, int column) {
    if (!isComputed(row, column)) return rows[row][column].text;
    final value = numberAt(row, column);
    return value.result ?? (value.error == null ? '' : 'Check values');
  }

  ColumnSummary? summaryKind(int column) =>
      calculations?.summaries[calculations!.columns[column]];
  TableSummaryValue summaryAt(int column) =>
      _summaryCache.putIfAbsent(column, () => _summaryAt(column));
  TableSummaryValue _summaryAt(int column) {
    final kind = summaryKind(column);
    if (kind == null) return const TableSummaryValue();
    final values = <String>[];
    var ignored = 0;
    for (var r = hasHeader ? 1 : 0; r < rowCount; r++) {
      final value = numberAt(r, column);
      if (value.blank) continue;
      if (value.error != null) {
        if (!isComputed(r, column) && value.error == 'Not a number') {
          ignored++;
          continue;
        }
        return TableSummaryValue(
          error: 'Check row ${r + 1}',
          numbers: values.length,
          ignored: ignored,
        );
      }
      values.add(value.expression!);
    }
    final result = Calculation.aggregate(
      values,
      average: kind == ColumnSummary.average,
    );
    return TableSummaryValue(
      result: result.result,
      error: result.error,
      numbers: values.length,
      ignored: ignored,
    );
  }

  String summaryText(int column) {
    final kind = summaryKind(column);
    if (kind == null) return '';
    final value = summaryAt(column);
    return '${kind == ColumnSummary.total ? 'Total' : 'Average'}: ${value.result ?? value.error ?? '—'}${value.ignored == 0 ? '' : ' (${value.ignored} non-numeric ignored)'}';
  }

  TableCalculations get _config =>
      calculations ??
      TableCalculations(
        columns: List.generate(columnCount, (_) => const Uuid().v4()),
      );
  NoteTable withCalculations(TableCalculations? value) =>
      NoteTable(rows: rows, hasHeader: hasHeader, calculations: value);
  NoteTable setSummary(int column, ColumnSummary? kind) {
    final config = _config;
    final summaries = {...config.summaries};
    if (kind == null) {
      summaries.remove(config.columns[column]);
    } else {
      summaries[config.columns[column]] = kind;
    }
    return withCalculations(
      summaries.isEmpty && config.products.isEmpty
          ? null
          : config.copyWith(summaries: summaries),
    );
  }

  NoteTable addProduct(int left, int right) {
    if (columnCount >= maxColumns) return this;
    if (left < 0 ||
        right < 0 ||
        left >= columnCount ||
        right >= columnCount ||
        calculations?.products.containsKey(calculations!.columns[left]) ==
            true ||
        calculations?.products.containsKey(calculations!.columns[right]) ==
            true) {
      throw ArgumentError('Choose two input columns.');
    }
    final config = _config, id = const Uuid().v4();
    return NoteTable(
      hasHeader: hasHeader,
      calculations: config.copyWith(
        columns: [...config.columns, id],
        products: {
          ...config.products,
          id: [config.columns[left], config.columns[right]],
        },
      ),
      rows: [
        for (var r = 0; r < rowCount; r++)
          [
            ...rows[r],
            NoteTableCell(
              delta: hasHeader && r == 0
                  ? [
                      {'insert': 'Amount\n'},
                    ]
                  : null,
            ),
          ],
      ],
    );
  }

  NoteTable removeProduct(int column) {
    if (calculations == null) return this;
    if (!calculations!.products.containsKey(calculations!.columns[column])) {
      return this;
    }
    final frozen = <int, String>{};
    for (var r = hasHeader ? 1 : 0; r < rowCount; r++) {
      final value = numberAt(r, column);
      if (value.error != null) {
        throw StateError('Fix the calculation before keeping results.');
      }
      frozen[r] = value.result ?? '';
    }
    final products = {...calculations!.products}
      ..remove(calculations!.columns[column]);
    return NoteTable(
      hasHeader: hasHeader,
      calculations: products.isEmpty && calculations!.summaries.isEmpty
          ? null
          : calculations!.copyWith(products: products),
      rows: [
        for (var r = 0; r < rowCount; r++)
          [
            for (var c = 0; c < columnCount; c++)
              c == column && frozen.containsKey(r)
                  ? rows[r][c].copyWith(
                      delta: [
                        {'insert': '${frozen[r]}\n'},
                      ],
                    )
                  : rows[r][c],
          ],
      ],
    );
  }

  NoteTable setProduct(int destination, int left, int right) {
    final config = calculations;
    if (config == null ||
        !config.products.containsKey(config.columns[destination]) ||
        [left, right].any(
          (c) =>
              c < 0 ||
              c >= columnCount ||
              config.products.containsKey(config.columns[c]),
        )) {
      throw ArgumentError('Choose two input columns.');
    }
    return withCalculations(
      config.copyWith(
        products: {
          ...config.products,
          config.columns[destination]: [
            config.columns[left],
            config.columns[right],
          ],
        },
      ),
    );
  }
}
