import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/calculation.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_template.dart';
import 'package:scribefold/features/notes/domain/note_details.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/domain/note_link.dart';
import 'package:scribefold/features/notes/domain/block_merge.dart';
import 'package:scribefold/features/notes/domain/document_find.dart';
import 'package:scribefold/features/notes/application/block_split.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/data/firestore_note_codec.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';

void main() {
  test(
    'failed template mutation preserves the last library and allows retry',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'nexa-template-failure',
      );
      addTearDown(() => dir.delete(recursive: true));
      final store = LocalStore(dir);
      final template = NoteTemplate.capture(
        Note(blocks: [NoteBlock.text('Keep')]),
        'Keep',
      );
      await store.updateTemplates('owner', (items) => items.add(template));
      await expectLater(
        store.updateTemplates('owner', (items) {
          items.clear();
          throw StateError('Simulated failure');
        }),
        throwsStateError,
      );
      expect((await store.readTemplates('owner')).single.name, 'Keep');
      await store.updateTemplates('owner', (items) => items.add(template));
      expect((await LocalStore(dir).readTemplates('owner')).length, 2);
    },
  );
  test(
    'home calculation previews bound long paste without splitting emoji pairs',
    () {
      final huge = '1' * 10000;
      expect(Calculation.preview(huge).length, 513);
      expect(Calculation.preview(huge), endsWith('…'));
      expect(Calculation.preview('${'1' * 511}😀rest'), '${'1' * 511}…');
      expect(Calculation.preview('1+2'), '1+2\n= 3');
    },
  );
  test('safe arithmetic has precedence, decimal precision and explicit percentages', () {
    for (final e in {
      '(1250 + 350) × 2': '3200',
      '2+3*4': '14',
      '(2+3)*4': '20',
      '0.1 + 0.2': '0.3',
      '1/3': '0.333333333333',
      '2/3': '0.666666666667',
      '200 × 10%': '20',
      '200 + 10%': '200.1',
      '-(3−5)÷.5': '4',
      '00012.50 + 0.50': '13',
      '99999999999999999999 + 1': '100000000000000000000',
      '1 / -2': '-0.5',
      '-0': '0',
      '.25%': '0.0025',
      ' 2\n + 3 ': '5',
    }.entries) {
      expect(Calculation.evaluate(e.key).result, e.value, reason: e.key);
    }
  });
  test(
    'invalid and malicious arithmetic stays bounded with helpful errors',
    () {
      for (final text in [
        '1/0',
        '0/0',
        '1+',
        '(2',
        '2)',
        '2(3)',
        '2**3',
        '1..2',
        'print(1)',
        'NaN',
        '1e309',
        '12,34',
        '1%%',
        '${'(' * 33}1${')' * 33}',
        '-' * 33 + '1',
        '1' * 513,
      ]) {
        final result = Calculation.evaluate(text);
        expect(result.result, isNull, reason: text);
        expect(result.error, isNotNull, reason: text);
      }
      expect(Calculation.evaluate('').error, isNull);
      expect(Calculation.evaluate('1/0').error, contains('zero'));
    },
  );
  test(
    'calculation survives clipboard, history, cloud codec, find and export',
    () {
      final b = NoteBlock.text('(1250 + 350) × 2', kind: BlockKind.calculation);
      final note = Note(title: 'Totals', blocks: [b]);
      final wire = Note.fromJson(firestoreNoteData(note));
      expect(wire.blocks.single.kind, BlockKind.calculation);
      expect(wire.blocks.single.text, b.text);
      expect(DocumentFindIndex(note).find('1250').matches.single.blockId, b.id);
      expect(noteMarkdown(note), contains('(1250 + 350) × 2 = 3200'));
      final copy = BlockCopy(
        'owner',
        jsonEncode([b.toJson()]),
      ).instantiate(0).single;
      expect(copy.id, isNot(b.id));
      expect(Calculation.evaluate(copy.text).result, '3200');
      expect(canSplitBlock(b, 4), false);
      expect(canMergeBlocks([b, NoteBlock.text('prose')], 0), false);
      final revision = NoteRevision.capture(
        note,
        123,
        RevisionReason.automatic,
      );
      expect(
        NoteRevision.fromJson(revision.toJson()).contentHash,
        revision.contentHash,
      );
    },
  );
  test(
    'internal destinations reject other hosts, paths, queries and traversal',
    () {
      expect(
        normalizeNoteLink(noteDestination('note-123')),
        'nexa://note/note-123',
      );
      expect(linkedNoteId('nexa://note/note-123'), 'note-123');
      for (final url in [
        'nexa://other/id',
        'nexa://note/a/b',
        'nexa://note/..',
        'nexa://note/id?owner=other',
        'nexa://note/id#x',
        'nexa://user@note/id',
        'nexa://note:23/id',
        'nexa://note/',
        'nexa://note/%2F',
      ]) {
        expect(linkedNoteId(url), isNull, reason: url);
        expect(normalizeNoteLink(url), isNull, reason: url);
      }
    },
  );
  test('templates keep layout and field labels while clearing values and table body', () {
    final table = NoteTable(
      rows: [
        [
          NoteTableCell(
            delta: [
              {'insert': 'Item\n'},
            ],
          ),
        ],
        [
          NoteTableCell(
            delta: [
              {'insert': 'private table value\n'},
            ],
          ),
        ],
      ],
    );
    final note = Note(
      title: 'Routine',
      labels: ['Work'],
      color: 'cyan',
      blocks: [
        NoteBlock(
          kind: BlockKind.details,
          details: NoteDetails(
            name: 'Bank card',
            rows: [DetailEntry(label: 'Reference', value: '001234')],
          ),
        ),
        NoteBlock(
          kind: BlockKind.login,
          login: const LoginDetails(
            platform: 'Example',
            account: 'person',
            password: 'secret',
          ),
        ),
        NoteBlock.text(
          'Repeat this',
          kind: BlockKind.checklist,
          checked: true,
          depth: 1,
          gapAfter: 12,
        ),
        NoteBlock(kind: BlockKind.table, table: table),
        NoteBlock(kind: BlockKind.image),
      ],
    );
    final template = NoteTemplate.capture(note, ' Routine ');
    final stored = jsonEncode(template.toJson());
    expect(stored, isNot(contains('001234')));
    expect(stored, isNot(contains('secret')));
    expect(stored, isNot(contains('person')));
    expect(stored, isNot(contains('private table value')));
    final a = template.instantiate(), b = template.instantiate();
    expect(a.blocks.length, 4);
    expect(a.id, isNot(b.id));
    expect(a.blocks.first.id, isNot(b.blocks.first.id));
    expect(a.blocks.first.details!.name, 'Bank card');
    expect(a.blocks.first.details!.rows.single.label, 'Reference');
    expect(a.blocks.first.details!.rows.single.value, '');
    expect(a.blocks[1].login!.platform, 'Example');
    expect(a.blocks[1].login!.account, '');
    expect(a.blocks[2].checked, false);
    expect(a.blocks[2].depth, 1);
    expect(a.blocks[2].gapAfter, 12);
    expect(a.blocks[3].table!.rows.first.single.text, 'Item');
    expect(a.blocks[3].table!.rows.last.single.text, '');
    expect(note.blocks.first.details!.rows.single.value, '001234');
    expect(note.blocks[2].checked, true);
    expect(a.color, 'cyan');
    expect(a.labels, ['Work']);
    expect(template.name, 'Routine');
  });
  test(
    'block templates exclude note metadata and source/destination mutations',
    () {
      final source = NoteBlock.text('Reusable', kind: BlockKind.quote);
      final note = Note(title: 'Source', labels: ['Private'], blocks: [source]);
      final template = NoteTemplate.capture(note, 'Quote', blocks: [source]);
      expect(template.title, '');
      expect(template.labels, isEmpty);
      final copy = template.instantiateBlocks().single;
      (copy.delta.first as Map)['insert'] = 'Changed\n';
      expect(template.blocks.single.text, 'Reusable');
      expect(source.text, 'Reusable');
    },
  );
  test(
    'template storage is atomic, queued, persistent and scoped by account',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nexa-template-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = LocalStore(directory);
      final first = NoteTemplate.capture(
        Note(blocks: [NoteBlock.text('One')]),
        'One',
      );
      final second = NoteTemplate.capture(
        Note(blocks: [NoteBlock.text('Two')]),
        'Two',
      );
      await Future.wait([
        store.updateTemplates('owner/a', (items) => items.add(first)),
        store.updateTemplates('owner/a', (items) => items.add(second)),
        store.updateTemplates('owner-b', (items) => items.add(second)),
      ]);
      expect(
        (await LocalStore(directory).readTemplates('owner/a'))
            .map((t) => t.name),
        ['One', 'Two'],
      );
      expect((await store.readTemplates('owner-b')).map((t) => t.name), [
        'Two',
      ]);
      expect(await store.readTemplates('guest'), isEmpty);
      await store.updateTemplates(
        'owner/a',
        (items) => items.removeWhere((t) => t.id == first.id),
      );
      expect((await store.readTemplates('owner/a')).single.name, 'Two');
      expect((await store.readTemplates('owner-b')).single.name, 'Two');
    },
  );
  test('global label rename merges duplicates and deletion persists in Archive/Trash', () async {
    final directory = await Directory.systemTemp.createTemp('nexa-label-test');
    final controller = NotesController(LocalStore(directory));
    addTearDown(() async {
      controller.dispose();
      await directory.delete(recursive: true);
    });
    await controller.load('owner');
    await controller.put(Note(title: 'One', labels: ['Old', 'New', 'Other']));
    await controller.put(Note(title: 'Two', isArchived: true, labels: ['Old']));
    await controller.put(
      Note(title: 'Three', isDeleted: true, labels: ['Old']),
    );
    controller.pending.clear();
    await controller.store.updateTemplates(
      'owner',
      (items) =>
          items.add(NoteTemplate.capture(controller.notes.first, 'Labels')),
    );
    await controller.changeLabel('Old', ' New ');
    expect(
      (await controller.store.readTemplates('owner')).single.labels.toSet(),
      {'New', 'Other'},
    );
    expect(controller.notes.first.labels.toSet(), {'New', 'Other'});
    expect(
      controller.notes.every(
        (n) => n.labels.contains('New') && !n.labels.contains('Old'),
      ),
      true,
    );
    expect(controller.pending.length, 3);
    await controller.changeLabel('New', null);
    expect((await controller.store.readTemplates('owner')).single.labels, [
      'Other',
    ]);
    await controller.load('owner');
    expect(controller.notes.every((n) => !n.labels.contains('New')), true);
    expect(controller.notes.length, 3);
    expect(controller.notes.where((n) => n.isArchived).length, 1);
    await expectLater(
      controller.changeLabel('Other', ' '),
      throwsArgumentError,
    );
    await controller.load('other-owner');
    expect(controller.notes, isEmpty);
  });
}
