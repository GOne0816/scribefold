import 'package:flutter/material.dart';

import '../../../app/visuals.dart';
import '../domain/note_table.dart';
import '../domain/table_calculations.dart';
import 'library_sheet_frame.dart';

Future<NoteTable?> showTableCalculations(
  BuildContext context,
  NoteTable table,
) => showModalBottomSheet<NoteTable>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => TableCalculationsSheet(table: table),
);

class TableCalculationsSheet extends StatefulWidget {
  final NoteTable table;
  const TableCalculationsSheet({super.key, required this.table});
  @override
  State<TableCalculationsSheet> createState() => _TableCalculationsSheetState();
}

class _TableCalculationsSheetState extends State<TableCalculationsSheet> {
  late NoteTable draft = widget.table;
  Future<void> multiply([int? destination]) async {
    if (draft.calculations != null &&
        draft.calculations!.products.length == draft.columnCount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add an input column first using table tools.'),
        ),
      );
      return;
    }
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _MultiplyDialog(table: draft, destination: destination),
    );
    if (!mounted || result == null) return;
    setState(
      () => draft = destination == null
          ? draft.addProduct(result.$1, result.$2)
          : draft.setProduct(destination, result.$1, result.$2),
    );
  }

  @override
  Widget build(BuildContext context) => LibrarySheetFrame(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NexaSheetHeader(
          title: 'Table calculations',
          subtitle: 'Live totals, averages and multiplication.',
          closeLabel: 'Close table calculations',
          onClose: () => Navigator.pop(context),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              Text(
                'Header and blank cells are excluded. Non-numeric text is counted as ignored. Use plain numbers; grouped commas are supported.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              for (var c = 0; c < draft.columnCount; c++) _column(c),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: draft.columnCount < NoteTable.maxColumns
                    ? () => multiply()
                    : null,
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Multiply columns'),
              ),
              if (draft.columnCount == NoteTable.maxColumns)
                const Text(
                  'Maximum 12 columns. Remove a column to add a calculation.',
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            const Spacer(),
            FilledButton(
              onPressed: () => Navigator.pop(context, draft),
              child: const Text('Apply calculations'),
            ),
          ],
        ),
      ],
    ),
  );
  Widget _column(int c) {
    final config = draft.calculations;
    final sources = config?.products[config.columns[c]];
    final value = draft.summaryAt(c);
    final canFreeze =
        sources != null &&
        [
          for (var r = draft.hasHeader ? 1 : 0; r < draft.rowCount; r++)
            draft.numberAt(r, c),
        ].every((v) => v.error == null);
    String name(String id) {
      final at = config!.columns.indexOf(id);
      return at < 0 ? 'Source removed' : draft.columnName(at);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  draft.columnName(c),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton<String>(
                key: ValueKey('summary-$c'),
                value: draft.summaryKind(c)?.name ?? 'none',
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('No summary')),
                  DropdownMenuItem(value: 'total', child: Text('Total')),
                  DropdownMenuItem(value: 'average', child: Text('Average')),
                ],
                onChanged: (v) => setState(
                  () => draft = draft.setSummary(
                    c,
                    v == 'none' ? null : ColumnSummary.values.byName(v!),
                  ),
                ),
              ),
            ],
          ),
          if (sources != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${name(sources[0])} × ${name(sources[1])}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Edit multiplication ${c + 1}',
                  onPressed: () => multiply(c),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  tooltip: 'Keep results as text ${c + 1}',
                  onPressed: canFreeze
                      ? () => setState(() => draft = draft.removeProduct(c))
                      : null,
                  icon: const Icon(Icons.text_fields_rounded, size: 18),
                ),
              ],
            ),
          if (draft.summaryKind(c) != null)
            Text(
              '${value.result ?? value.error ?? '—'} · ${value.numbers} numbers${value.ignored == 0 ? '' : ' · ${value.ignored} ignored'}',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
        ],
      ),
    );
  }
}

class _MultiplyDialog extends StatefulWidget {
  final NoteTable table;
  final int? destination;
  const _MultiplyDialog({required this.table, this.destination});
  @override
  State<_MultiplyDialog> createState() => _MultiplyDialogState();
}

class _MultiplyDialogState extends State<_MultiplyDialog> {
  late final choices = [
    for (var c = 0; c < widget.table.columnCount; c++)
      if (widget.table.calculations?.products.containsKey(
            widget.table.calculations!.columns[c],
          ) !=
          true)
        c,
  ];
  late int left, right;
  @override
  void initState() {
    super.initState();
    final t = widget.table, config = t.calculations;
    final refs = widget.destination == null
        ? null
        : config?.products[config.columns[widget.destination!]];
    left = refs == null ? choices.first : config!.columns.indexOf(refs[0]);
    right = refs == null
        ? choices[choices.length > 1 ? 1 : 0]
        : config!.columns.indexOf(refs[1]);
    if (!choices.contains(left)) left = choices.first;
    if (!choices.contains(right)) right = choices.last;
  }

  Widget field(String label, int value, ValueChanged<int?> onChanged) =>
      DropdownButtonFormField<int>(
        key: ValueKey(label),
        initialValue: value,
        isExpanded: true,
        decoration: NexaUi.fieldDecoration(context, labelText: label),
        items: [
          for (final c in choices)
            DropdownMenuItem(
              value: c,
              child: Text(
                widget.table.columnName(c),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: onChanged,
      );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.destination == null ? 'Multiply columns' : 'Edit multiplication',
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Multiply two input columns for each row. Results update as you type.',
          ),
          const SizedBox(height: 16),
          field('First column', left, (v) => setState(() => left = v!)),
          const SizedBox(height: 12),
          field('Second column', right, (v) => setState(() => right = v!)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, (left, right)),
        child: Text(
          widget.destination == null
              ? 'Add Amount column'
              : 'Update calculation',
        ),
      ),
    ],
  );
}
