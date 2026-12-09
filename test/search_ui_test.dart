import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/document_find_highlights.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/notes/presentation/search_highlight.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/features/security/application/vault_crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;
import 'vault_fixture.dart' show FixtureVaultCrypto;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late NotesController notes;
  setUpAll(() async {
    for (final name in ['SpaceGrotesk', 'JetBrainsMono', 'MaterialIcons']) {
      await (FontLoader(name)..addFont(
            rootBundle.load(
              name == 'MaterialIcons'
                  ? 'fonts/MaterialIcons-Regular.otf'
                  : 'assets/fonts/$name.ttf',
            ),
          ))
          .load();
    }
    final font = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await font.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcomed': true});
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        vaultCryptoProvider.overrideWithValue(FixtureVaultCrypto()),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    notes = container.read(notesProvider.notifier);
    await notes.load();
  });
  tearDown(() => container.dispose());
  Future<void> seed() async {
    for (final n in [
      Note(
        id: 'title',
        title: 'Budget',
        color: 'violet',
        blocks: [NoteBlock.text('A little room for the things that matter.')],
      ),
      Note(
        id: 'label',
        title: 'Summer plans',
        color: 'cyan',
        labels: ['personal', 'budget'],
        blocks: [NoteBlock.text('Pack a camera', kind: BlockKind.checklist)],
      ),
      Note(
        id: 'deep',
        title: 'Field journal',
        color: 'pink',
        isPinned: true,
        blocks: [
          for (var i = 0; i < 12; i++)
            NoteBlock.text('Background observation $i. Nothing unusual today.'),
          NoteBlock.text(
            'Our lunar budget leaves room for one more discovery.',
          ),
          NoteBlock.text('More distant observations. ' * 12),
        ],
      ),
      Note(
        id: 'other',
        title: 'Weekend reading',
        blocks: [NoteBlock.text('A book for a quiet afternoon.')],
      ),
      Note(
        id: 'archive',
        title: 'Archived budget',
        isArchived: true,
        blocks: [NoteBlock.text('An earlier estimate.')],
      ),
      Note(
        id: 'trash',
        title: 'Deleted budget',
        isDeleted: true,
        deletedAt: DateTime(2026, 11, 7).millisecondsSinceEpoch,
        blocks: [NoteBlock.text('Recoverable from Trash.')],
      ),
      Note(
        id: 'purged',
        title: '',
        blocks: [],
        isDeleted: true,
        isPurged: true,
        deletedAt: DateTime(2026, 11, 7).millisecondsSinceEpoch,
      ),
    ]) {
      await notes.put(n);
    }
  }

  Future<void> launch(
    WidgetTester tester, {
    bool light = false,
    Size size = const Size(420, 920),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    if (light) {
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('search-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byKey(const ValueKey('search')), query);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  Finder card(String id) => find.byWidgetPredicate(
    (widget) => widget is NoteCard && widget.note.id == id,
    description: 'note card $id',
  );

  testWidgetsAtFixedTime(
    'Home return keeps the search and position after editing with the keyboard',
    (tester) async {
      for (var i = 0; i < 24; i++) {
        await notes.put(
          Note(
            id: 'return-$i',
            title: 'Reading record $i',
            blocks: [
              NoteBlock.text('Nebula note body with a shared reference.'),
            ],
          ),
        );
      }
      await launch(tester, size: const Size(360, 770));
      await search(tester, 'nebula');
      final home = find.byKey(const ValueKey('home-scroll'));
      final scroll = tester.widget<CustomScrollView>(home).controller!;
      scroll.jumpTo(430);
      await tester.pumpAndSettle();
      final candidates = tester.widgetList<NoteCard>(
        find.byType(NoteCard).hitTestable(),
      );
      final opened = candidates.firstWhere(
        (tile) => tester.getCenter(card(tile.note.id)).dy > 80,
      );
      final before = scroll.offset;
      await tester.tap(card(opened.note.id));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(before, 1));
      expect(card(opened.note.id).hitTestable(), findsOneWidget);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('search')))
            .controller!
            .text,
        'nebula',
      );
      expect(tester.takeException(), isNull);
    },
  );

  List<String> visibleIds(WidgetTester tester) => tester
      .widgetList<NoteCard>(find.byType(NoteCard))
      .map((card) => card.note.id)
      .toList();
  testWidgetsAtFixedTime(
    'Insert matches New note dimensions and keeps its tonal color',
    (tester) async {
      await container.read(accentColorProvider.notifier).set('pink');
      await launch(tester, size: const Size(320, 760), scale: 1.3);
      final hint = find.byKey(const ValueKey('new-note-hint'));
      final hintBubble = find.ancestor(
        of: hint,
        matching: find.byType(IgnorePointer),
      );
      final newNote = find.byTooltip('Create a note');
      final create = find.byType(FloatingActionButton);
      expect(hint, findsOneWidget);
      final hintText = tester.widget<Text>(find.text('Start your first note'));
      expect(hintText.style!.color!.a, closeTo(.80, .01));
      expect(
        tester
            .widgetList<IgnorePointer>(hintBubble)
            .any((pointer) => pointer.ignoring),
        isTrue,
      );
      expect(
        tester.getRect(hint).bottom,
        lessThan(tester.getRect(newNote).top),
      );
      final homeSize = tester.getSize(create);
      final homeRight = tester.getRect(create).right;
      final homeStyle = Theme.of(tester.element(create))
          .floatingActionButtonTheme;
      final homeLabel = find.descendant(
        of: create,
        matching: find.text('New note'),
      );
      final homeFontSize = DefaultTextStyle.of(tester.element(homeLabel))
          .style
          .fontSize;
      expect(
        find.descendant(
          of: create,
          matching: find.byIcon(Icons.edit_note_rounded),
        ),
        findsOneWidget,
      );
      await tester.tap(newNote);
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      final block = find.byKey(const ValueKey('pill-add'));
      final insert = find.descendant(
        of: block,
        matching: find.byType(FloatingActionButton),
      );
      final insertLabel = find.descendant(
        of: insert,
        matching: find.text('Insert'),
      );
      expect(insertLabel, findsOneWidget);
      expect(
        tester.widget<Text>(insertLabel).style?.fontSize,
        homeFontSize! + 2,
      );
      expect(tester.getRect(insert).right, homeRight);
      expect(tester.getSize(insert), homeSize);
      final plus = tester.widget<Icon>(
        find.descendant(of: insert, matching: find.byIcon(Icons.add_rounded)),
      );
      expect(plus.size, 23);
      expect(
        tester.widget<Text>(insertLabel).style?.fontWeight,
        FontWeight.w700,
      );
      final theme = Theme.of(tester.element(insert));
      final colors = theme.colorScheme;
      final insertButton = tester.widget<FloatingActionButton>(insert);
      expect(theme.floatingActionButtonTheme.shape, homeStyle.shape);
      expect(insertButton.foregroundColor, accents['pink']);
      expect(
        (tester
                    .widget<AnimatedContainer>(
                      find.byKey(const ValueKey('insert-action-surface')),
                    )
                    .decoration!
                as BoxDecoration)
            .color,
        Color.alphaBlend(
          colors.primary.withValues(alpha: .13),
          colors.surfaceContainer,
        ),
      );
      expect(notes.notes.single.color, 'pink');
      expect(
        find.descendant(of: block, matching: find.byIcon(Icons.add_rounded)),
        findsOneWidget,
      );
      expect(find.byTooltip('Finish editing'), findsNothing);

      final picker = find.byKey(const ValueKey(PillMenu.types));
      final surface = find.byKey(const ValueKey('insert-action-surface'));
      final initial = tester.getRect(surface);
      await tester.tap(block);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      final entering = tester.getTopLeft(surface);
      await tester.pumpAndSettle();
      final open = tester.getTopLeft(surface);
      expect(entering.dx, greaterThan(open.dx));
      expect(entering.dy, greaterThan(open.dy));
      await tester.tap(find.byTooltip('Back to tools'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      final closing = tester.getTopLeft(surface);
      expect(closing.dx, greaterThan(open.dx));
      expect(closing.dy, greaterThan(open.dy));
      await tester.pumpAndSettle();
      expect(picker, findsNothing);
      expect(tester.getRect(surface), initial);
      expect(block.hitTestable(), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
      expect(
        container.read(preferencesProvider).getBool('new_note_hint_seen'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Home result highlights the best line and opens at the exact deep occurrence',
    (tester) async {
      const line = 'The lunar budget leaves room for one more discovery.';
      final body = [
        'Early budget estimate.',
        for (var i = 0; i < 40; i++)
          'Observation ${i + 1}. The archive is quiet.',
        line,
        'The journal continues.',
      ].join('\n');
      final target = NoteBlock.text(body);
      await notes.put(
        Note(
          id: 'long',
          title: 'Field journal',
          blocks: [
            for (var i = 0; i < 18; i++) NoteBlock.text('Field record $i'),
            target,
          ],
        ),
      );
      await launch(tester);
      await search(tester, 'budget lunar');
      final excerpt = tester.widget<SearchHighlight>(
        find.byKey(const ValueKey('search-excerpt-long')),
      );
      expect(excerpt.text, line);
      expect(excerpt.query.highlights(excerpt.text), hasLength(2));
      await tester.tap(card('long'));
      await tester.pumpAndSettle();
      final scope = tester.widget<DocumentFindScope>(
        find.byType(DocumentFindScope),
      );
      final match = scope.current!;
      final index = body.indexOf('lunar');
      expect(match.blockId, target.id);
      expect(match.range.start, index);
      final editor = tester
          .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
          .singleWhere(
            (e) => e.controller.document.toPlainText().contains(line),
          );
      final render = editor.config.editorKey!.currentState!.renderEditor;
      final local = render.getLocalRectForCaret(
        TextPosition(offset: index + 1),
      );
      expect(render.localToGlobal(local.center).dy, inInclusiveRange(100, 790));
      expect(editor.focusNode.hasFocus, isFalse);
      expect(find.byTooltip('Close find'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(card('long').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'search ranks results and shows real deep excerpts with subtle highlights ${light ? 'light' : 'dark'}',
      (tester) async {
        await seed();
        await launch(tester, light: light);
        final before = jsonEncode(notes.notes.map((n) => n.toJson()).toList());
        await search(tester, 'budget');
        expect(visibleIds(tester), ['title', 'label', 'deep']);
        final excerpt = tester.widget<SearchHighlight>(
          find.byKey(const ValueKey('search-excerpt-deep')),
        );
        expect(excerpt.text, contains('lunar budget'));
        expect(excerpt.query.highlights(excerpt.text), isNotEmpty);
        final tag = tester.widget<SearchHighlight>(
          find.byKey(const ValueKey('search-label-label')),
        );
        expect(tag.text, '# budget');
        expect(jsonEncode(notes.notes.map((n) => n.toJson()).toList()), before);
        await expectLater(
          find.byKey(const ValueKey('search-capture')),
          matchesGoldenFile('goldens/search-${light ? 'light' : 'dark'}.png'),
        );
        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();
        expect(find.byType(NoteEditor), findsOneWidget);
        expect(notes.notes.firstWhere((n) => n.id == 'deep').blocks.length, 14);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(visibleIds(tester), ['title', 'label', 'deep']);
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();
        expect(find.byType(SearchHighlight), findsNothing);
        expect(
          visibleIds(tester),
          containsAll(['title', 'label', 'deep', 'other']),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgetsAtFixedTime(
    'search stays within Notes Archive and Trash; purge content never appears',
    (tester) async {
      await seed();
      await launch(tester);
      await search(tester, 'budget');
      await openLibraryFolder(tester, 'Archive');
      await tester.pumpAndSettle();
      expect(find.text('1 result'), findsOneWidget);
      expect(visibleIds(tester), ['archive']);
      await openLibraryFolder(tester, 'Trash');
      await tester.pumpAndSettle();
      expect(find.text('1 result'), findsOneWidget);
      expect(visibleIds(tester), ['trash']);
      await tester.tap(find.text('Deleted budget'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Restore notes'));
      await tester.pumpAndSettle();
      expect(notes.notes.firstWhere((n) => n.id == 'trash').isDeleted, false);
      expect(find.text('0 results'), findsOneWidget);
      expect(find.text('No matching notes'), findsOneWidget);
    },
  );
  testWidgetsAtFixedTime(
    'filters combine with search; empty results offer independent recovery controls',
    (tester) async {
      await seed();
      await launch(tester);
      await search(tester, 'budget');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pinned'));
      await tester.pumpAndSettle();
      expect(visibleIds(tester), ['deep']);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Tasks'));
      await tester.pumpAndSettle();
      expect(visibleIds(tester), isEmpty);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pinned'));
      await tester.pumpAndSettle();
      expect(visibleIds(tester), ['label']);
      await search(tester, 'missing');
      expect(find.text('Reset filters'), findsOneWidget);
      expect(find.text('Clear search'), findsOneWidget);
      await tester.tap(find.text('Reset filters'));
      await tester.pumpAndSettle();
      expect(find.text('Reset filters'), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('search')))
            .controller!
            .text,
        'missing',
      );
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      expect(visibleIds(tester), hasLength(4));
      await search(tester, '  \n ');
      expect(find.textContaining('results in'), findsNothing);
      expect(visibleIds(tester), hasLength(4));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'search and filter changes clear hidden selections before bulk actions',
    (tester) async {
      await seed();
      await launch(tester);
      await search(tester, 'budget');
      await tester.longPress(card('deep'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Clear selection'), findsOneWidget);
      await search(tester, 'reading');
      expect(find.byTooltip('Clear selection'), findsNothing);
      expect(visibleIds(tester), ['other']);
      await tester.longPress(card('other'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pinned'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Clear selection'), findsNothing);
      expect(notes.notes.firstWhere((n) => n.id == 'deep').isDeleted, false);
    },
  );
  testWidgetsAtFixedTime(
    'account switch clears private query filters selections and normalized cache',
    (tester) async {
      await seed();
      await launch(tester);
      await search(tester, 'lunar');
      await tester.longPress(card('deep'));
      await tester.pumpAndSettle();
      await notes.load('another-account');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('search')))
            .controller!
            .text,
        isEmpty,
      );
      expect(find.byTooltip('Clear selection'), findsNothing);
      expect(find.textContaining('lunar'), findsNothing);
      await notes.put(
        Note(
          id: 'fresh',
          title: 'New account',
          blocks: [NoteBlock.text('Private here')],
        ),
      );
      await tester.pumpAndSettle();
      await search(tester, 'budget');
      expect(visibleIds(tester), isEmpty);
      expect(find.text('No matching notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'live edits update search immediately; narrow large-text results remain usable',
    (tester) async {
      await seed();
      await launch(tester, size: const Size(320, 720), scale: 1.5);
      await search(tester, 'budget');
      expect(visibleIds(tester), ['title', 'label', 'deep']);
      final deep = notes.notes.firstWhere((n) => n.id == 'deep');
      await notes.put(
        deep.copyWith(blocks: [NoteBlock.text('Different content')]),
      );
      await tester.pumpAndSettle();
      expect(visibleIds(tester), ['title', 'label']);
      await tester.ensureVisible(find.text('Budget'));
      await tester.tap(find.text('Budget'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
