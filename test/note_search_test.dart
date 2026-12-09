import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_search.dart';
import 'package:scribefold/features/notes/domain/search_query.dart';
import 'package:scribefold/features/security/domain/sealed_note.dart';

void main() {
  List<NoteSearchHit> find(List<Note> notes, String query) =>
      (NoteSearchIndex()..update(notes)).find(notes, SearchQuery(query));
  test('locked search uses only its visible name and never private fields', () {
    final sealed = SealedNote(
      salt: base64Encode(List.filled(16, 1)),
      payload: base64Encode(List.filled(28, 2)),
    );
    final note = Note(
      title: 'private-title',
      labels: ['private-tag'],
      blocks: [NoteBlock.text('private-body')],
      sealed: sealed.withLabel('Union Bank card'),
    );
    expect(note.matches('union bank'), true);
    expect(find([note], 'bank').single.excerpt, isEmpty);
    for (final text in ['private-title', 'private-tag', 'private-body']) {
      expect(note.matches(text), false);
      expect(find([note], text), isEmpty);
    }
    expect(Note.fromJson(note.toJson()).displayTitle, 'Union Bank card');
    expect(sealed.toJson().containsKey('label'), false);
    expect(SealedNote.cardLabel('  Card\n name  '), 'Card name');
    expect(SealedNote.cardLabel(''), 'Untitled note');
    expect(SealedNote.cardLabel('${'a' * 119}😀suffix'), 'a' * 119);
    for (final label in [42, '', 'a' * 121]) {
      expect(
        () => SealedNote.fromJson({...sealed.toJson(), 'label': label}),
        throwsFormatException,
      );
    }
  });
  test(
    'all words match in any order across title, formatted body and labels',
    () {
      final n = Note(
        title: 'Travel ideas',
        labels: ['summer'],
        blocks: [
          NoteBlock(
            delta: [
              {
                'insert': 'Train ',
                'attributes': {'bold': true},
              },
              {'insert': 'budget\n'},
            ],
          ),
        ],
      );
      expect(n.matches('BUDGET   travel summer'), true);
      expect(find([n], 'summer budget travel'), hasLength(1));
      expect(find([n], 'summer missing'), isEmpty);
      expect(n.blocks.first.delta.first['attributes'], {'bold': true});
    },
  );
  test('quoted phrases require adjacent normalized words in one field', () {
    final good = Note(
      title: 'Travel plan',
      blocks: [NoteBlock.text('New\n  York trip')],
    );
    final apart = Note(
      title: 'Travel New',
      blocks: [NoteBlock.text('York trip')],
    );
    expect(find([good, apart], 'travel “new york”').map((h) => h.note.id), [
      good.id,
    ]);
    expect(SearchQuery(' print("hello") ').terms, ['print("hello")']);
    expect(SearchQuery('  \n ').isEmpty, true);
    expect(foldSearchText('  New\u00a0\tYork\u2003trip '), 'new york trip');
    expect(SearchQuery('"new york').terms, ['new york']);
    expect(SearchQuery('PLAN plan "plan"').terms, ['plan']);
  });
  test('relevance prefers exact titles, title matches, labels then body before recency or pin', () {
    final exact = Note(id: 'exact', title: 'Budget', updatedAt: 1);
    final title = Note(id: 'title', title: 'Travel budget', updatedAt: 2);
    final tag = Note(
      id: 'tag',
      title: 'Ideas',
      labels: ['budget'],
      updatedAt: 3,
    );
    final body = Note(
      id: 'body',
      title: 'Latest',
      isPinned: true,
      blocks: [NoteBlock.text('budget')],
      updatedAt: 9999,
    );
    expect(find([body, tag, title, exact], 'budget').map((h) => h.note.id), [
      'exact',
      'title',
      'tag',
      'body',
    ]);
  });
  test(
    'equal scores use edit date and stable ID; empty query uses recency',
    () {
      final notes = [
        Note(id: 'b', title: 'Budget', updatedAt: 1),
        Note(id: 'a', title: 'Budget', updatedAt: 1),
        Note(id: 'c', title: 'Budget', updatedAt: 2),
      ];
      expect(find(notes, 'budget').map((h) => h.note.id), ['c', 'a', 'b']);
      expect(find(notes, '').map((h) => h.note.id), ['c', 'a', 'b']);
    },
  );
  test(
    'Hindi, emoji, punctuation and typography search preserve literal meaning',
    () {
      final n = Note(
        title: 'कल की योजना 🚀',
        blocks: [NoteBlock.text('Don’t forget — C++ [v2]')],
      );
      expect(find([n], 'योजना 🚀'), hasLength(1));
      expect(find([n], "don't C++ [v2]"), hasLength(1));
      expect(find([n], 'forget -'), hasLength(1));
      expect(find([n], '[missing]'), isEmpty);
    },
  );
  test(
    'original highlight ranges survive Unicode, repeated spaces and overlaps',
    () {
      const text = '🚀  New\n  York और योजना';
      final ranges = SearchQuery('"new york" योजना').highlights(text);
      expect(ranges.map((r) => text.substring(r.start, r.end)), [
        'New\n  York',
        'योजना',
      ]);
      final overlap = SearchQuery('plan planning').highlights('Planning plan');
      expect(overlap.map((r) => 'Planning plan'.substring(r.start, r.end)), [
        'Planning',
        'plan',
      ]);
      const emoji = 'x🚀y';
      final range = SearchQuery('🚀').highlights(emoji).single;
      expect(emoji.substring(range.start, range.end), '🚀');
      for (final probe in ['ΟΣ', 'İSTANBUL', 'Straße', 'योजना 🚀']) {
        final highlights = SearchQuery('"${foldSearchText(probe)}"')
            .highlights(probe);
        expect(highlights, hasLength(1));
        expect(
          probe.substring(highlights.single.start, highlights.single.end),
          probe,
        );
      }
    },
  );
  test('excerpt reaches matches beyond the first five blocks without changing note content', () {
    final n = Note(
      title: 'Long note',
      blocks: [
        for (var i = 0; i < 20; i++)
          NoteBlock.text('Paragraph $i ordinary background text. ' * 4),
        NoteBlock.text('Unique telescope discovery'),
        NoteBlock.text('More writing. ' * 40),
      ],
    );
    final before = jsonEncode(n.toJson());
    final hit = find([n], 'telescope').single;
    expect(hit.excerpt, 'Unique telescope discovery');
    expect(hit.line?.match.blockId, n.blocks[20].id);
    expect(hit.line?.match.range.start, 'Unique '.length);
    expect(jsonEncode(n.toJson()), before);
  });
  test('excerpt chooses nearby combined matches instead of a common word at the top', () {
    final text =
        'The introduction. ${'Unrelated paragraph. ' * 30}The telescope discovery is here.';
    final excerpt = searchExcerpt(
      text,
      foldSearchText(text),
      SearchQuery('the telescope'),
    );
    expect(excerpt, contains('telescope'));
    expect(excerpt, isNot(contains('introduction')));
  });
  test('excerpt handles empty bodies, long unbroken emoji and large leading whitespace', () {
    final n = Note(title: 'Title only', blocks: []);
    expect(find([n], 'title').single.excerpt, '');
    final text = '${'🚀' * 100}target${'🚀' * 100}';
    final excerpt = searchExcerpt(
      text,
      foldSearchText(text),
      SearchQuery('target'),
    );
    expect(excerpt, contains('target'));
    expect(utf8.decode(utf8.encode(excerpt)), excerpt);
    final spaces = '${'  \n' * 50}needle ${'text ' * 100}';
    final gaps = 'begin${'\n' * 28}needle ${'text ' * 100}';
    final compact = searchExcerpt(
      gaps,
      foldSearchText(gaps),
      SearchQuery('needle'),
    );
    expect(compact, contains('needle'));
    expect(compact, isNot(contains('\n')));
    expect(
      searchExcerpt(spaces, foldSearchText(spaces), SearchQuery('needle')),
      contains('needle'),
    );
  });
  test('index updates edits, evicts purged/deleted records and clears account content', () {
    final index = NoteSearchIndex();
    final n = Note(id: 'same', title: 'Old');
    index.update([n]);
    expect(index.find([n], SearchQuery('old')), hasLength(1));
    final changed = n.copyWith(title: 'New');
    index.update([changed]);
    expect(index.find([changed], SearchQuery('old')), isEmpty);
    expect(index.find([changed], SearchQuery('new')), hasLength(1));
    index.update([changed.copyWith(isPurged: true)]);
    expect(index.find([changed], SearchQuery('new')), isEmpty);
    index.update([n]);
    index.update([]);
    expect(index.find([n], SearchQuery('old')), isEmpty);
    index.update([n]);
    index.clear();
    expect(index.find([n], SearchQuery('old')), isEmpty);
  });
  test('matched label can be a later label; formatting and checklist text are searchable', () {
    final n = Note(
      title: 'Tasks',
      labels: ['personal', 'work'],
      blocks: [
        NoteBlock.text(
          'Buy batteries',
          kind: BlockKind.checklist,
          checked: true,
        ),
        NoteBlock.text('code = true;', kind: BlockKind.code),
      ],
    );
    final result = find([n], 'work batteries').single;
    expect(result.matchedLabel, 'work');
    expect(result.excerpt, contains('batteries'));
    expect(find([n], 'code true'), hasLength(1));
  });
}
