import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';
import 'package:scribefold/features/history/domain/history_ledger.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/application/block_split.dart';
import 'package:scribefold/features/notes/data/firestore_note_codec.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/domain/block_merge.dart';
import 'package:scribefold/features/notes/domain/document_find.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_details.dart';

NoteDetails sampleDetails({String name = ''}) => NoteDetails(
  name: name,
  rows: [
    DetailEntry(label: 'Holder', value: 'Sample Person'),
    DetailEntry(label: 'Reference', value: '001234567890'),
    DetailEntry(label: 'Website', value: 'https://example.test/a:b'),
  ],
);

void main() {
  test('1.0.39 Details history keeps its original checksum with the default heading', () async {
    final raw = jsonDecode(
      await File('test/fixtures/details-history-1.0.39.json').readAsString(),
    ) as Map<String, dynamic>;
    final revision = NoteRevision.fromJson(raw);
    final restored = revision.applyTo(Note(id: 'legacy-note'));
    expect(restored.blocks.single.details!.displayName, 'Details');
    expect(restored.blocks.single.details!.toJson().containsKey('name'), false);
    expect(contentFingerprint(restored), raw['contentHash']);
    expect(
      NoteRevision.fromJson(revision.toJson()).contentHash,
      raw['contentHash'],
    );
    final data =
        jsonDecode(raw['contentJson'] as String) as Map<String, dynamic>;
    data['blocks'][0]['details']['rows'][0]['value'] = 'tampered';
    expect(
      () => NoteRevision.fromJson({...raw, 'contentJson': jsonEncode(data)}),
      throwsFormatException,
    );
  });

  test('startup loads legacy local Details history then saves and restores a named revision', () async {
    final dir = await Directory.systemTemp.createTemp(
      'nexa-details-legacy-history',
    );
    final store = LocalStore(dir);
    final controller = NotesController(store);
    addTearDown(() async {
      controller.dispose();
      await dir.delete(recursive: true);
    });
    final raw = jsonDecode(
      await File('test/fixtures/details-history-1.0.39.json').readAsString(),
    ) as Map<String, dynamic>;
    final revision = NoteRevision.fromJson(raw);
    final note = revision.applyTo(
      Note(id: 'legacy-note', updatedAt: 1800000000000),
    );
    await store.write('legacy-owner', [note], {});
    await store.writeHistory(
      'legacy-owner',
      jsonEncode({
        'version': 1,
        'revisions': [raw],
        'pending': [],
        'purges': [],
        'cleaned': [],
      }),
    );
    await controller.load('legacy-owner');
    expect(controller.notes.single.blocks.single.details!.name, '');
    expect(
      controller.history.versions(note.id).single.contentHash,
      raw['contentHash'],
    );
    final named = note.copyWith(
      blocks: [
        note.blocks.single.copyWith(
          details: note.blocks.single.details!.copyWith(name: 'Everyday card'),
        ),
      ],
    );
    final namedRevision = NoteRevision.capture(
      named,
      1800000000001,
      RevisionReason.automatic,
    );
    expect(
      NoteRevision.fromJson(namedRevision.toJson())
          .applyTo(named)
          .blocks
          .single
          .details!
          .name,
      'Everyday card',
    );
    final ledger = HistoryLedger.decode(
      jsonEncode({
        'revisions': [raw, namedRevision.toJson()],
      }),
    );
    expect(ledger.versions(note.id).length, 2);
    expect(HistoryLedger.decode(ledger.encode()).versions(note.id).length, 2);
  });

  test(
    'custom names survive row operations and legacy Details keeps its default',
    () {
      final legacy = NoteDetails.fromJson({
        'rows': [DetailEntry(label: 'Reference', value: '00123').toJson()],
      });
      expect(legacy.name, '');
      expect(legacy.displayName, 'Details');
      final named = legacy.copyWith(name: 'Amazon Pay ICICI Credit Card');
      final updated = named
          .replace(named.rows.first.copyWith(value: '00456'))
          .add();
      expect(updated.name, named.name);
      expect(updated.remove(updated.rows.last.id).name, named.name);
      expect(NoteDetails.fromJson(updated.toJson()).name, named.name);
      expect(legacy.name, '');
      expect(named.copyWith(name: '').displayName, 'Details');
      expect(named.copyWith(name: '   ').displayName, 'Details');
      final nameOnly = Note(
        blocks: [
          NoteBlock(
            kind: BlockKind.details,
            details: NoteDetails(name: 'PAN card'),
          ),
        ],
      );
      expect(nameOnly.isEmpty, false);
      expect(nameOnly.matches('PAN'), true);
    },
  );

  test('custom names are searchable, findable, exported safely and kept out of value copying', () {
    final details = sampleDetails(name: '<Everyday & card>');
    final block = NoteBlock(kind: BlockKind.details, details: details);
    final note = Note(blocks: [block]);
    expect(note.matches('Everyday'), true);
    expect(note.preview, startsWith(details.name));
    expect(
      DocumentFindIndex(note).find('Everyday').matches.single.fieldId,
      findDetailsNameField(block.id),
    );
    expect(
      noteMarkdown(note),
      contains('<strong>&lt;Everyday &amp; card&gt;</strong>'),
    );
    expect(details.rows[1].value, '001234567890');
    expect(
      Note.fromJson(note.toJson()).blocks.single.details!.name,
      details.name,
    );
  });

  test(
    'Details preserves string values, stable rows and every note field in JSON',
    () {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(),
        depth: 2,
        gapAfter: 24,
      );
      final note = Note(blocks: [block], labels: ['Reference']);
      final restored = Note.fromJson(
        jsonDecode(jsonEncode(note.toJson())) as Map<String, dynamic>,
      );
      expect(restored.toJson(), note.toJson());
      expect(restored.blocks.single.details!.rows[1].value, '001234567890');
      expect(note.isEmpty, false);
      expect(note.matches('reference 001234'), true);
      expect(block.copyText, contains('Holder: Sample Person'));
      expect(Note(blocks: [NoteBlock(kind: BlockKind.details)]).isEmpty, true);
      expect(block.copyWith(kind: BlockKind.paragraph).details, isNull);
      expect(
        block.copyWith(kind: BlockKind.paragraph).toJson(),
        isNot(contains('details')),
      );
    },
  );

  test('Details round trips through Firestore wire, history and private block clipboard', () {
    final block = NoteBlock(
      kind: BlockKind.details,
      details: sampleDetails(name: 'Everyday card'),
    );
    final note = Note(blocks: [block]);
    expect(Note.fromJson(firestoreNoteData(note)).toJson(), note.toJson());
    void validFirestore(dynamic value, [bool inArray = false]) {
      if (value is List) {
        expect(
          inArray,
          false,
          reason: 'Firestore does not support nested arrays',
        );
        for (final item in value) {
          validFirestore(item, true);
        }
      } else if (value is Map) {
        for (final item in value.values) {
          validFirestore(item);
        }
      }
    }

    validFirestore(firestoreNoteData(note));
    final revision = NoteRevision.capture(
      note,
      note.updatedAt + 1,
      RevisionReason.automatic,
    );
    expect(revision.applyTo(note).blocks.single.toJson(), block.toJson());
    final copied = BlockCopy(
      'guest',
      jsonEncode([block.toJson()]),
    ).instantiate(1).single;
    expect(copied.id, isNot(block.id));
    expect(copied.depth, 1);
    expect(copied.details!.toJson(), block.details!.toJson());
  });

  test('labelled conversion splits once, accepts Unicode and empty values', () {
    final data = NoteDetails.fromLabelledText(
      'Holder: Sample Person\n\nReference：001234\nSite: https://example.test/a:b\nOptional:',
    );
    expect(data!.rows.map((r) => r.label), [
      'Holder',
      'Reference',
      'Site',
      'Optional',
    ]);
    expect(data.rows.map((r) => r.value), [
      'Sample Person',
      '001234',
      'https://example.test/a:b',
      '',
    ]);
    for (final text in [
      '',
      'Unlabelled text',
      'Good: value\nKeep this prose',
      ': no label',
      'https://example.test',
    ]) {
      expect(NoteDetails.fromLabelledText(text), isNull);
    }
  });

  test(
    'row edits are immutable, duplicate labels retain separate identities',
    () {
      final first = DetailEntry(label: 'ID', value: ' 001 ');
      final second = DetailEntry(label: 'ID', value: '002');
      final before = NoteDetails(rows: [first, second]);
      final after = before.replace(second.copyWith(value: '003')).add();
      expect(before.rows[1].value, '002');
      expect(after.rows[1].id, second.id);
      expect(after.rows.first.value, ' 001 ');
      expect(after.remove(first.id).rows.first.id, second.id);
      expect(
        NoteDetails(rows: [first]).remove(first.id).rows.single.id,
        first.id,
      );
      expect(() => before.rows.clear(), throwsUnsupportedError);
    },
  );

  test('Details rejects corrupt counts/duplicate ids and bounds new rows', () {
    final full = NoteDetails(
      rows: List.generate(NoteDetails.maxRows, (_) => DetailEntry()),
    );
    expect(identical(full.add(), full), true);
    expect(() => NoteDetails(rows: []), throwsFormatException);
    expect(
      () => NoteDetails(
        rows: List.generate(NoteDetails.maxRows + 1, (_) => DetailEntry()),
      ),
      throwsFormatException,
    );
    final row = DetailEntry();
    expect(() => NoteDetails(rows: [row, row]), throwsFormatException);
    expect(
      NoteDetails.fromLabelledText(List.filled(101, 'Label: value').join('\n')),
      isNull,
    );
  });

  test(
    'Details cannot be split or merged as rich text, even with legacy delta',
    () {
      final details = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(),
        delta: [
          {'insert': 'Legacy text\n'},
        ],
      );
      final text = NoteBlock.text('Keep this');
      expect(canSplitBlock(details, 3), false);
      expect(canMergeBlocks([text, details], 0), false);
      expect(canMergeBlocks([details, text], 0), false);
    },
  );

  test(
    'Markdown keeps labels and values, escaping HTML and multiline content',
    () {
      final details = NoteDetails(
        rows: [DetailEntry(label: '<Name>', value: 'Sample & test\n001')],
      );
      final output = noteMarkdown(
        Note(
          title: 'Details export',
          blocks: [NoteBlock(kind: BlockKind.details, details: details)],
        ),
      );
      expect(
        output,
        contains('<dt>&lt;Name&gt;</dt><dd>Sample &amp; test<br>001</dd>'),
      );
    },
  );

  test(
    'document find addresses each label and value without mutating data',
    () {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(),
      );
      final note = Note(blocks: [block]);
      final before = jsonEncode(note.toJson());
      final byValue = DocumentFindIndex(note).find('001234').matches.single;
      expect(byValue.kind, FindFieldKind.details);
      expect(byValue.blockId, block.id);
      expect(byValue.cellId, block.details!.rows[1].id);
      expect(
        byValue.fieldId,
        findDetailsField(block.id, block.details!.rows[1].id, true),
      );
      expect(
        DocumentFindIndex(note).find('Holder').matches.single.fieldId,
        findDetailsField(block.id, block.details!.rows.first.id, false),
      );
      expect(jsonEncode(note.toJson()), before);
    },
  );
}
