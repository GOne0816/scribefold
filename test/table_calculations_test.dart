import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/domain/table_calculations.dart';
import 'package:scribefold/features/notes/domain/note_template.dart';
import 'package:scribefold/features/notes/domain/document_find.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/data/firestore_note_codec.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';

NoteTable calculationTable() => NoteTable(
  rows: [
    for (final row in [
      ['Quantity', 'Price'],
      ['2', '1,250.5'],
      ['3', '0.1'],
    ])
      [
        for (final value in row)
          NoteTableCell(
            delta: [
              {'insert': '$value\n'},
            ],
          ),
      ],
  ],
);

void main() {
  test(
    'legacy table history checksum remains unchanged and rejects tampering',
    () async {
      final json = jsonDecode(
        await File('test/fixtures/table-history-1.0.43.json').readAsString(),
      ) as Map<String, dynamic>;
      final revision = NoteRevision.fromJson(json);
      final note = revision.applyTo(Note(id: 'legacy'));
      expect(note.blocks.single.table!.calculations, isNull);
      expect(
        note.blocks.single.table!.toJson().containsKey('calculations'),
        false,
      );
      expect(contentFingerprint(note), json['contentHash']);
      expect(
        NoteRevision.fromJson(revision.toJson()).contentHash,
        json['contentHash'],
      );
      final content =
          jsonDecode(json['contentJson'] as String) as Map<String, dynamic>;
      content['blocks'][0]['table']['rows'][1][0]['delta'][0]['insert'] =
          '13\n';
      expect(
        () => NoteRevision.fromJson({
          ...json,
          'contentJson': jsonEncode(content),
        }),
        throwsFormatException,
      );
    },
  );
  test('plain decimal/grouped inputs are explicit and never interpret identifiers or prose', () {
    for (final value in {
      '1,234.50': '1234.5',
      '1,00,000': '100000',
      ' -0.5 ': '-0.5',
      '.25': '0.25',
      '0012': '12',
    }.entries) {
      expect(TableNumber.parse(value.key).result, value.value);
    }
    for (final value in [
      '1,23',
      '₹12',
      'ID:1234',
      '12O',
      '1+2',
      '1e20',
      '12%',
      '1 2',
    ]) {
      expect(TableNumber.parse(value).error, 'Not a number');
    }
    expect(TableNumber.parse('').blank, true);
  });
  test('live product, total and average use exact decimal sources', () {
    final table = calculationTable()
        .addProduct(0, 1)
        .setSummary(2, ColumnSummary.total)
        .setSummary(1, ColumnSummary.average);
    expect(table.displayTextAt(1, 2), '2501');
    expect(table.displayTextAt(2, 2), '0.3');
    expect(table.summaryAt(2).result, '2501.3');
    expect(table.summaryAt(1).result, '625.3');
    final updated = table.setCell(1, 0, [
      {'insert': '4\n'},
    ]);
    expect(updated.summaryAt(2).result, '5002.3');
    expect(table.summaryAt(2).result, '2501.3');
    final tiny = NoteTable(
      hasHeader: false,
      rows: [
        [
          NoteTableCell(
            delta: [
              {'insert': '0.0000000000004\n'},
            ],
          ),
        ],
        [
          NoteTableCell(
            delta: [
              {'insert': '0.0000000000004\n'},
            ],
          ),
        ],
      ],
    ).setSummary(0, ColumnSummary.total);
    expect(tiny.summaryAt(0).result, '0.000000000001');
    expect(tiny.setSummary(0, ColumnSummary.average).summaryAt(0).result, '0');
  });
  test('blank and nonnumeric inputs are disclosed and invalid products do not give partial totals', () {
    var table = calculationTable()
        .setCell(1, 1, [
          {'insert': 'Not entered\n'},
        ])
        .setSummary(1, ColumnSummary.total);
    expect(table.summaryAt(1).result, '0.1');
    expect(table.summaryAt(1).ignored, 1);
    expect(table.summaryAt(1).numbers, 1);
    table = table.addProduct(0, 1).setSummary(2, ColumnSummary.total);
    expect(table.numberAt(1, 2).error, isNotNull);
    expect(table.summaryAt(2).result, isNull);
    expect(table.summaryAt(2).error, 'Check row 2');
    expect(() => table.removeProduct(2), throwsStateError);
    table = table.setCell(1, 1, [
      {'insert': '\n'},
    ]);
    expect(table.numberAt(1, 2).blank, true);
    expect(table.summaryAt(2).result, '0.3');
    final empty = NoteTable().setSummary(1, ColumnSummary.average);
    expect(empty.summaryAt(1).result, isNull);
    expect(empty.setSummary(1, ColumnSummary.total).summaryAt(1).result, '0');
  });
  test('source identities survive structural edits and deleted sources require explicit repair', () {
    final original = calculationTable()
        .addProduct(0, 1)
        .setSummary(2, ColumnSummary.total);
    final shifted = original.insertColumn(0);
    expect(shifted.displayTextAt(1, 3), '2501');
    expect(shifted.summaryAt(3).result, '2501.3');
    expect(shifted.removeColumn(0).toJson(), original.toJson());
    expect(original.insertRow(1).displayTextAt(2, 2), '2501');
    final broken = original.removeColumn(0);
    expect(broken.numberAt(1, 1).error, 'Source column removed');
    expect(broken.summaryAt(1).result, isNull);
    final repaired = broken.setProduct(1, 0, 0);
    expect(repaired.displayTextAt(2, 1), '0.01');
    expect(original.removeRow(1).summaryAt(2).result, '0.3');
  });
  test(
    'keeping results as text detaches auto updates and preserves values',
    () {
      final original = calculationTable().addProduct(0, 1);
      final frozen = original.removeProduct(2);
      expect(frozen.calculations, isNull);
      expect(frozen.rows[1][2].text, '2501');
      expect(
        frozen
            .setCell(1, 0, [
              {'insert': '9\n'},
            ])
            .rows[1][2]
            .text,
        '2501',
      );
      expect(original.rows[1][2].text, '');
    },
  );
  test('formulas reject self references, computed inputs and malformed column identities', () {
    final table = calculationTable().addProduct(0, 1);
    expect(() => table.addProduct(2, 0), throwsArgumentError);
    expect(() => table.setProduct(2, 0, 2), throwsArgumentError);
    expect(() => TableCalculations(columns: ['x', 'x']), throwsFormatException);
    expect(
      () => TableCalculations(
        columns: ['x'],
        products: {
          'x': ['x', 'x'],
        },
      ),
      throwsFormatException,
    );
    expect(
      () => NoteTable(
        rows: [],
        calculations: TableCalculations(columns: ['a']),
      ),
      throwsFormatException,
    );
  });
  test('calculated tables survive local/cloud/history/clipboard, find, export and templates', () async {
    final table = calculationTable()
        .addProduct(0, 1)
        .setSummary(2, ColumnSummary.total);
    final note = Note(
      title: 'Costs',
      blocks: [NoteBlock(kind: BlockKind.table, table: table)],
    );
    final directory = await Directory.systemTemp.createTemp(
      'nexa-table-calculation',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = LocalStore(directory);
    await store.write('owner', [note], {note.id});
    expect(
      (await store.read('owner')).notes.single.blocks.single.table!.toJson(),
      table.toJson(),
    );
    final cloud = Note.fromJson(firestoreNoteData(note));
    expect(cloud.blocks.single.table!.toJson(), table.toJson());
    final revision = NoteRevision.capture(
      note,
      note.updatedAt,
      RevisionReason.automatic,
    );
    expect(
      NoteRevision.fromJson(revision.toJson())
          .applyTo(note)
          .blocks
          .single
          .table!
          .toJson(),
      table.toJson(),
    );
    final copy = BlockCopy(
      'owner',
      jsonEncode([note.blocks.single.toJson()]),
    ).instantiate(0).single;
    expect(copy.table!.displayTextAt(1, 2), '2501');
    expect(noteMarkdown(note), contains('Total: 2501.3'));
    expect(noteMarkdown(note), contains('>2501<'));
    expect(
      DocumentFindIndex(note).find('2501').matches.single.cellId,
      table.rows[1][2].id,
    );
    expect(note.matches('2501.3'), true);
    final template = NoteTemplate.capture(note, 'Costs');
    final blank = template.instantiate().blocks.single.table!;
    expect(blank.calculations!.toJson(), table.calculations!.toJson());
    expect(blank.summaryAt(2).result, '0');
    expect(blank.numberAt(1, 2).blank, true);
  });
}
