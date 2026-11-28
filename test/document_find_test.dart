import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/notes/domain/document_find.dart';
import 'package:scribefold/features/notes/domain/search_query.dart';

void main() {
  test('literal phrases preserve Unicode UTF-16 offsets across whitespace, typography and punctuation', () {
    const text = '😀 Hello\n  WORLD — हिंदी “quoted” HELLO world';
    final matches = literalSearchRanges(text, 'hello world');
    expect(matches.length, 2);
    expect(text.substring(matches[0].start, matches[0].end), 'Hello\n  WORLD');
    expect(text.substring(matches[1].start, matches[1].end), 'HELLO world');
    expect(
      literalSearchRanges(text, 'हिंदी').single.start,
      text.indexOf('हिंदी'),
    );
    expect(literalSearchRanges(text, '"quoted"').length, 1);
    expect(literalSearchRanges(text, '-').length, 1);
    expect(literalSearchRanges(text, '😀').single.end, 2);
    expect(literalSearchRanges('Äpfel', 'äP').single.end, 2);
    expect(literalSearchRanges('a.*b [x]', '.*').length, 1);
    expect(literalSearchRanges('one two', 'two one'), isEmpty);
  });
  test('document order includes title, split rich runs, every table cell and safe login metadata', () {
    final table = NoteBlock(
      kind: BlockKind.table,
      table: NoteTable(
        rows: [
          [
            NoteTableCell(
              delta: [
                {'insert': 'Orbit\n'},
              ],
            ),
            NoteTableCell(
              delta: [
                {'insert': 'Second orbit\n'},
              ],
            ),
          ],
        ],
      ),
    );
    final rich = NoteBlock(
      delta: [
        {
          'insert': 'Or',
          'attributes': {'bold': true},
        },
        {'insert': 'bit\nOrbit'},
        {'insert': '\n'},
      ],
    );
    final login = NoteBlock(
      kind: BlockKind.login,
      login: const LoginDetails(
        platform: 'Orbit',
        account: 'orbit@example.com',
        password: 'private-secret',
      ),
    );
    final note = Note(
      title: 'Orbit',
      blocks: [
        rich,
        table,
        login,
        NoteBlock(kind: BlockKind.image),
      ],
    );
    final before = jsonEncode(note.toJson());
    final index = DocumentFindIndex(note);
    final result = index.find('orbit');
    expect(result.matches.length, 7);
    expect(result.matches.first.kind, FindFieldKind.title);
    expect(result.matches[1].range.start, 0);
    expect(result.matches[2].range.start, 6);
    expect(
      result.matches[3].fieldId,
      findCellField(table.id, table.table!.rows[0][0].id),
    );
    expect(result.matches[6].fieldId, findLoginField(login.id, true));
    expect(index.find('private-secret').matches, isEmpty);
    expect(index.find('Image').matches, isEmpty);
    expect(index.find('Heading 1').matches, isEmpty);
    expect(index.find('  ').matches, isEmpty);
    expect(jsonEncode(note.toJson()), before);
  });
  test('large result sets have an explicit bounded count without truncating stored text', () {
    final note = Note(
      blocks: [NoteBlock.text(List.filled(1500, 'match').join(' '))],
    );
    final results = DocumentFindIndex(note).find('match');
    expect(results.matches.length, DocumentFindResult.maxMatches);
    expect(results.truncated, true);
    expect(note.blocks.single.copyText.split(' ').length, 1500);
    final exact = DocumentFindIndex(
      Note(
        title: 'match',
        blocks: [NoteBlock.text(List.filled(999, 'match').join(' '))],
      ),
    ).find('match');
    expect(exact.matches.length, 1000);
    expect(exact.truncated, false);
    expect(
      DocumentFindIndex(Note(title: 'match')).find('missing').truncated,
      false,
    );
  });
}
