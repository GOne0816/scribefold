import 'package:clock/clock.dart';

import 'fixed_time.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/settings/preferences.dart';

class MemoryLocalStore extends LocalStore {
  final snapshots = <String, LocalSnapshot>{};
  final histories = <String, String>{};
  MemoryLocalStore() : super(Directory.systemTemp);
  @override
  Future<LocalSnapshot> read(String owner) async =>
      snapshots[owner] ?? LocalSnapshot([], {});
  @override
  Future<void> write(
    String owner,
    Iterable<Note> notes,
    Set<String> pending,
  ) async {
    snapshots[owner] = LocalSnapshot(notes.toList(), {...pending});
  }

  @override
  Future<void> flush() async {}
  @override
  Future<String?> readHistory(String owner) async => histories[owner];
  @override
  Future<void> writeHistory(String owner, String payload) async {
    histories[owner] = payload;
  }
}

class FailingMemoryStore extends MemoryLocalStore {
  bool failWrites = false;
  @override
  Future<void> write(
    String owner,
    Iterable<Note> notes,
    Set<String> pending,
  ) async {
    if (failWrites) throw const FileSystemException('Disk full');
    await super.write(owner, notes, pending);
  }
}

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('SpaceGrotesk')
      ..addFont(rootBundle.load('assets/fonts/SpaceGrotesk.ttf'));
    await font.load();
    await (FontLoader(
      'JetBrainsMono',
    )..addFont(rootBundle.load('assets/fonts/JetBrainsMono.ttf'))).load();
    final documentFont = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      documentFont.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await documentFont.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  late Directory dir;
  late ProviderContainer container;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nexa-ui');
    SharedPreferences.setMockInitialValues({'welcomed': true});
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    await container.read(notesProvider.notifier).load();
  });
  tearDown(() async {
    container.dispose();
    await dir.delete(recursive: true);
  });
  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgetsAtFixedTime(
    'delete notice expires above the pill with accessibility and Undo stays usable',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      addTearDown(tester.view.resetViewInsets);
      final note = Note(
        title: 'A little less clutter',
        blocks: [
          NoteBlock.text('A paragraph worth keeping.'),
          NoteBlock.text('The rest of this note stays safe.'),
        ],
      );
      await container.read(notesProvider.notifier).put(note);
      await launch(tester);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      final pillRect = tester.getRect(
        find.byKey(const ValueKey('insert-action-surface')),
      );

      Future<void> removeFirst({bool capture = false}) async {
        final gesture = await tester.startGesture(
          tester.getCenter(
            find.byKey(ValueKey('block-surface-${note.blocks.first.id}')),
          ),
        );
        await tester.pump(const Duration(milliseconds: 800));
        await gesture.moveBy(const Offset(0, 12));
        await tester.pumpAndSettle();
        if (capture) {
          expect(
            tester.getRect(find.byKey(const ValueKey('insert-action-surface'))),
            pillRect,
          );
          await expectLater(
            find.byKey(const ValueKey('capture')),
            matchesGoldenFile('goldens/drag-delete-pill.png'),
          );
        }
        await gesture.moveBy(const Offset(88, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('Delete'), findsOneWidget);
        if (capture) {
          await expectLater(
            find.byKey(const ValueKey('capture')),
            matchesGoldenFile('goldens/drag-delete-hover.png'),
          );
        }
        await gesture.up();
        await tester.pumpAndSettle();
        expect(container.read(notesProvider).single.blocks.length, 1);
        final notice = find.byKey(const ValueKey('block-deleted-notice'));
        expect(notice, findsOneWidget);
        expect(find.text('Block removed'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(
          tester.getBottomLeft(notice).dy,
          lessThan(
            tester
                .getTopLeft(find.byKey(const ValueKey('insert-action-surface')))
                .dy,
          ),
        );
      }

      await removeFirst(capture: true);
      await expectLater(
        find.byKey(const ValueKey('capture')),
        matchesGoldenFile('goldens/block-deleted-notice.png'),
      );
      await tester.pump(const Duration(milliseconds: 3100));
      expect(find.text('Block removed'), findsNothing);
      expect(
        tester.getRect(find.byKey(const ValueKey('insert-action-surface'))),
        pillRect,
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.length, 2);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      await removeFirst();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('block-deleted-notice')),
          matching: find.text('Undo'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Block removed'), findsNothing);
      expect(container.read(notesProvider).single.blocks.length, 2);
      await removeFirst();
      // A subsequent edit must not leave an Undo labelled for an older deletion.
      await tester.enterText(
        find.byKey(const ValueKey('note-title')),
        'A new title',
      );
      await tester.pumpAndSettle();
      expect(find.text('Block removed'), findsNothing);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.length, 2);
      await removeFirst();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Block removed'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'only overflowing card previews soften at the bottom in both themes',
    (tester) async {
      final longText = List.filled(18, 'Ideas deserve room to grow.').join(' ');
      final note = Note(
        title: 'Room for ideas',
        tileSize: TileSize.small,
        color: 'cyan',
        labels: ['writing'],
        blocks: [NoteBlock.text(longText)],
      );
      await container.read(notesProvider.notifier).put(note);
      await container
          .read(notesProvider.notifier)
          .put(
            Note(
              title: 'A short thought',
              color: 'violet',
              tileSize: TileSize.small,
              blocks: [NoteBlock.text('Keep this fully readable.')],
            ),
          );
      await launch(tester);
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        await container.read(themeModeProvider.notifier).set(mode);
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('capture')),
          matchesGoldenFile('goldens/card-preview-${mode.name}.png'),
        );
      }
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      // Preview clipping is presentation-only; the editor retains the complete text.
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == note.id)
            .blocks
            .single
            .text,
        longText,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime('create, format blocks, autosave, undo and search', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Create a note'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('note-title')),
      'A durable thought',
    );
    await tester.pumpAndSettle();
    expect(container.read(notesProvider).single.title, 'A durable thought');
    var editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor).first);
    editor.controller.replaceText(
      1,
      0,
      '/heading',
      const TextSelection.collapsed(offset: 9),
    );
    await tester.pumpAndSettle();
    await tapPill(tester, 'Heading 2');
    await tester.pumpAndSettle();
    expect(
      container.read(notesProvider).single.blocks.first.kind,
      BlockKind.heading2,
    );
    editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor).first);
    editor.controller.replaceText(
      1,
      0,
      'Hello blocks',
      const TextSelection.collapsed(offset: 13),
    );
    await tester.pumpAndSettle();
    expect(container.read(notesProvider).single.preview, 'Hello blocks');
    await expectLater(
      find.byKey(const ValueKey('capture')),
      matchesGoldenFile('goldens/editor.png'),
    );
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(container.read(notesProvider).single.preview, isEmpty);
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    expect(container.read(notesProvider).single.preview, 'Hello blocks');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search')), 'hello');
    await tester.pumpAndSettle();
    expect(find.text('A durable thought'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('search')),
      'no such note',
    );
    await tester.pumpAndSettle();
    expect(find.text('No matching notes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgetsAtFixedTime('bento previews stay within cards on a compact phone', (
    tester,
  ) async {
    final controller = container.read(notesProvider.notifier);
    await controller.put(
      Note(
        title: 'Make room for what matters.',
        isPinned: true,
        tileSize: TileSize.wide,
        color: 'violet',
        labels: ['personal'],
        blocks: [
          NoteBlock.text(
            'A slower morning. A clearer mind. A few good ideas worth keeping.',
          ),
          NoteBlock.text(
            'Less noise. More possibility.',
            kind: BlockKind.callout,
          ),
        ],
      ),
    );
    await controller.put(
      Note(
        title: 'The small things',
        color: 'cyan',
        labels: ['life'],
        tileSize: TileSize.tall,
        blocks: [
          NoteBlock.text(
            'Coffee & a little sunlight',
            kind: BlockKind.checklist,
            checked: true,
          ),
          NoteBlock.text('Walk without headphones', kind: BlockKind.checklist),
          NoteBlock.text('Read a few pages', kind: BlockKind.checklist),
          NoteBlock.text('Call home', kind: BlockKind.checklist),
        ],
      ),
    );
    await controller.put(
      Note(
        title: 'A spark of an idea',
        color: 'pink',
        labels: ['ideas'],
        blocks: [
          NoteBlock.text('What if our best ideas had a place to breathe?'),
        ],
      ),
    );
    await controller.put(
      Note(
        title: 'Build with intention',
        color: 'blue',
        labels: ['work'],
        blocks: [NoteBlock.text('Simple is a feature.', kind: BlockKind.quote)],
      ),
    );
    final stamp = clock.now().millisecondsSinceEpoch;
    final examples = container
        .read(notesProvider)
        .map(
          (n) => n.copyWith(
            updatedAt:
                stamp +
                switch (n.title) {
                  'The small things' => 3,
                  'A spark of an idea' => 2,
                  _ => 1,
                },
          ),
        );
    await container.read(localStoreProvider).write('guest', examples, {});
    await controller.load();
    await launch(tester);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(const ValueKey('capture')),
      matchesGoldenFile('goldens/home.png'),
    );
    await container.read(themeModeProvider.notifier).set(ThemeMode.light);
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('capture')),
      matchesGoldenFile('goldens/home-light.png'),
    );
    await tester.longPress(find.text('A spark of an idea'));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    await expectLater(
      find.byKey(const ValueKey('capture')),
      matchesGoldenFile('goldens/selection-actions.png'),
    );
    await tester.ensureVisible(
      find.descendant(
        of: find.byKey(const ValueKey('home-selection-pill')),
        matching: find.byTooltip('Archive'),
      ),
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('home-selection-pill')),
        matching: find.byTooltip('Archive'),
      ),
    );
    await tester.pumpAndSettle();
    expect(container.read(notesProvider).where((n) => n.isArchived).length, 1);
    await openLibraryFolder(tester, 'Archive');
    await tester.pumpAndSettle();
    expect(find.text('A spark of an idea'), findsOneWidget);
  });
  testWidgetsAtFixedTime(
    'Markdown shortcuts, inline formatting and Enter preserve block data',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('Create a note'));
      await tester.pumpAndSettle();
      var editor = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor).first,
      );
      editor.controller.replaceText(
        1,
        0,
        '# ',
        const TextSelection.collapsed(offset: 3),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks.first.kind,
        BlockKind.heading1,
      );
      editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor).first);
      editor.controller.replaceText(
        1,
        0,
        'Hello world',
        const TextSelection.collapsed(offset: 12),
      );
      editor.controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 6),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      await tapPill(tester, 'Bold');
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .single
            .blocks
            .first
            .delta
            .first['attributes']['bold'],
        true,
      );
      editor.controller.replaceText(
        6,
        0,
        '\n',
        const TextSelection.collapsed(offset: 7),
      );
      await tester.pumpAndSettle();
      final blocks = container.read(notesProvider).single.blocks;
      expect(blocks.length, 1);
      expect(blocks.first.text, 'Hello\n world');
      expect(blocks.first.delta.first['attributes']['bold'], true);
      expect(blocks.first.kind, BlockKind.heading1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'settings and empty home fit a narrow phone with larger text',
    (tester) async {
      await launch(tester);
      tester.view.physicalSize = const Size(320, 760);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings and account'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Light'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Light'));
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.light);
      expect(container.read(preferencesProvider).getString('theme'), 'light');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'document paragraphs flow continuously and controls stay out of the text',
    (tester) async {
      final note = Note(
        title: 'A clearer way to write',
        blocks: [
          NoteBlock.text('One thought flows into the next.'),
          NoteBlock.text('No boxes. No oversized gaps.'),
          NoteBlock.text('Just a comfortable place to write.'),
          NoteBlock.text(
            'Longer paragraphs wrap naturally across the page, with the same comfortable line spacing as the shorter lines above. Your words stay together as one document.',
          ),
          NoteBlock.text('A little structure', kind: BlockKind.heading2),
          NoteBlock.text('Keep the important details', kind: BlockKind.bullet),
          NoteBlock.text('Make a little progress', kind: BlockKind.bullet),
          NoteBlock.text('Review the draft', kind: BlockKind.checklist),
        ],
      );
      await container.read(notesProvider.notifier).put(note);
      await launch(tester);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();

      final editors = find.byType(q.QuillEditor);
      final first = tester.getRect(editors.at(0));
      final second = tester.getRect(editors.at(1));
      // A paragraph break must not reserve a toolbar-sized empty row.
      expect(second.top - first.bottom, closeTo(6, 1));
      expect(second.top - first.top, lessThan(34));
      expect(find.byTooltip('Block options'), findsNothing);
      expect(find.byTooltip('Drag to reorder block'), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('capture')),
        matchesGoldenFile('goldens/document-dark.png'),
      );
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('capture')),
        matchesGoldenFile('goldens/document-light.png'),
      );

      // Styling remains accessible without putting a menu on every line.
      tester.widget<q.QuillEditor>(editors.at(1)).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Add content to note');
      await tester.pumpAndSettle();
      await tapPill(tester, 'Heading 3');
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks[1].kind,
        BlockKind.heading3,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'reference document uses a plain placeholder and a separate floating pill',
    (tester) async {
      final note = Note(
        title: 'Case Study\nfor your\nPortfolio',
        color: 'violet',
        blocks: [
          NoteBlock(
            delta: [
              {
                'insert': 'A case study ',
                'attributes': {'bold': true},
              },
              {
                'insert': 'tells the story behind a project. Describe the challenge, explain your choices, and share what you learned along the way.\n',
              },
            ],
          ),
          NoteBlock(),
          NoteBlock.text('Case study process:', kind: BlockKind.heading2),
          NoteBlock.text('Introduce the client', kind: BlockKind.checklist),
          NoteBlock.text('Describe the solution', kind: BlockKind.checklist),
          NoteBlock.text('Share what changed', kind: BlockKind.checklist),
        ],
      );
      await container.read(notesProvider.notifier).put(note);
      await launch(tester);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Drag to reorder block'), findsNothing);
      expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
      final editors = find.byType(q.QuillEditor);
      final box = tester.getRect(editors.at(1));
      final menu = tester.getRect(find.byType(FormattingToolbar));
      final nextHeading = tester.getRect(editors.at(2));
      expect(menu.top, greaterThan(nextHeading.bottom));
      expect(nextHeading.top, greaterThan(box.bottom));
      expect(find.byType(q.QuillEditor), findsNWidgets(note.blocks.length));
      await expectLater(
        find.byKey(const ValueKey('capture')),
        matchesGoldenFile('goldens/reference-editor-dark.png'),
      );
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('capture')),
        matchesGoldenFile('goldens/reference-editor-light.png'),
      );
      // The empty input is a real note block; tapping and typing autosaves normally.
      tester.widget<q.QuillEditor>(editors.at(1)).focusNode.requestFocus();
      await tester.pumpAndSettle();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '\u200bMy next idea\n',
          selection: TextSelection.collapsed(offset: 13),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks[1].text,
        'My next idea',
      );
      expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'nested lists and inline code stay readable in both appearances',
    (tester) async {
      final second = NoteBlock.text('Example 2', kind: BlockKind.numbered);
      final note = Note(
        title: 'Nested notes & code',
        blocks: [
          NoteBlock.text('Example', kind: BlockKind.numbered),
          NoteBlock.text('Sub-Example', kind: BlockKind.bullet, depth: 1),
          NoteBlock.text('Hello World', depth: 2),
          second,
          NoteBlock.text('Example text area.', depth: 1),
          NoteBlock(
            delta: [
              {'insert': 'Use '},
              {
                'insert': "print('Hello')",
                'attributes': {'code': true},
              },
              {'insert': ' inside a sentence.\n'},
            ],
          ),
          NoteBlock.text(
            "final message = 'Hello World';",
            kind: BlockKind.code,
          ),
        ],
      );
      await container.read(notesProvider.notifier).put(note);
      await launch(tester);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(ValueKey('number-${second.id}'))).data,
        '2.',
      );
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        await container.read(themeModeProvider.notifier).set(mode);
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('capture')),
          matchesGoldenFile('goldens/nested-code-${mode.name}.png'),
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'quote beside callout stays distinct and code remains readable in both themes',
    (tester) async {
      final note = Note(
        title: 'Room for every idea',
        color: 'violet',
        blocks: [
          NoteBlock.text('Good writing starts with one clear thought.'),
          NoteBlock.text(
            'Simplicity is the ultimate sophistication.',
            kind: BlockKind.quote,
          ),
          NoteBlock.text(
            'Keep the detail that makes the idea useful. The rest can wait.',
            kind: BlockKind.callout,
          ),
          NoteBlock.text(
            "final idea = 'Keep it simple';\nprint(idea);",
            kind: BlockKind.code,
          ),
          NoteBlock.text('Then keep writing.'),
        ],
      );
      await container.read(notesProvider.notifier).put(note);
      await launch(tester);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        await container.read(themeModeProvider.notifier).set(mode);
        await tester.pumpAndSettle();
        final editors = tester
            .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
            .toList();
        expect(
          editors[1].config.customStyles!.paragraph!.style.fontStyle,
          FontStyle.italic,
        );
        final code =
            tester
                    .widget<Container>(
                      find.byKey(ValueKey('block-frame-${note.blocks[3].id}')),
                    )
                    .decoration
                as BoxDecoration;
        final callout = find.byKey(
          ValueKey('block-frame-${note.blocks[2].id}'),
        );
        expect(
          find.descendant(of: callout, matching: find.text('Callout')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: callout, matching: find.byType(ColoredBox)),
          findsNothing,
        );
        final calloutSurface =
            tester
                    .widget<DecoratedBox>(
                      find
                          .descendant(
                            of: callout,
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration;
        expect(calloutSurface.color!.a, inExclusiveRange(0, .15));
        expect(calloutSurface.borderRadius, BorderRadius.circular(8));
        expect(code.borderRadius, calloutSurface.borderRadius);
        final ink = editors[3].config.customStyles!.paragraph!.style.color!;
        final a = ink.computeLuminance(), b = code.color!.computeLuminance();
        expect(
          (a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05)),
          greaterThan(7),
        );
        for (final block in note.blocks.skip(1).take(3)) {
          expect(
            find.byKey(ValueKey('block-frame-${block.id}')),
            findsOneWidget,
          );
        }
        await expectLater(
          find.byKey(const ValueKey('capture')),
          matchesGoldenFile('goldens/structured-blocks-${mode.name}.png'),
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'blank notes are recoverably removed on exit, while title-only and body-only notes stay',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('Create a note'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.isDeleted, false);
      await tester.enterText(find.byKey(const ValueKey('note-title')), '  ');
      final emptyEditor = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor).first,
      );
      emptyEditor.controller.replaceText(
        1,
        0,
        '  ',
        const TextSelection.collapsed(offset: 3),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      final discarded = container.read(notesProvider).single;
      expect(discarded.isDeleted, true);
      expect(discarded.isPurged, false);
      expect(discarded.deletedAt, isNotNull);
      final stored = await container.read(localStoreProvider).read('guest');
      expect(stored.notes.single.isDeleted, true);
      expect(stored.pending, contains(discarded.id));
      expect(find.text('Create your first note'), findsOneWidget);
      await tester.tap(find.byTooltip('Create a note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('note-title')),
        'Title only',
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).where((n) => !n.isDeleted).single.title,
        'Title only',
      );
      await tester.tap(find.byTooltip('Create a note'));
      await tester.pumpAndSettle();
      final bodyEditor = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor).first,
      );
      bodyEditor.controller.replaceText(
        1,
        0,
        'Only body',
        const TextSelection.collapsed(offset: 10),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).where((n) => !n.isDeleted).length,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'untitled Home card opens from its preview and keeps date title in options',
    (tester) async {
      final note = Note(blocks: [NoteBlock.text('A title-free note')]);
      await container.read(notesProvider.notifier).put(note);
      await launch(tester);
      expect(find.text('Untitled note'), findsNothing);
      await tester.tap(find.byKey(ValueKey('note-tile-${note.id}')));
      await tester.pumpAndSettle();
      expect(find.text('Use today as title'), findsNothing);
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use today as title'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.title,
        'Saturday, November 7, 2026',
      );
      expect(find.text('Use today as title'), findsNothing);
    },
  );

  testWidgets(
    'Trash countdown refreshes and expires notes while the app is open',
    (tester) async {
      final start = DateTime(2026, 11, 7, 10, 30);
      final fakeStart = tester.binding.clock.now();
      await withClock(
        Clock(
          () => start.add(tester.binding.clock.now().difference(fakeStart)),
        ),
        () async {
          final controller = container.read(notesProvider.notifier);
          await container.read(trashRetentionProvider.notifier).set(7);
          final soon = Note(
            title: 'Delete shortly',
            blocks: [NoteBlock.text('Disposable content')],
            isDeleted: true,
            deletedAt: start
                .subtract(const Duration(days: 7))
                .add(const Duration(seconds: 10))
                .millisecondsSinceEpoch,
          );
          final later = Note(
            title: 'Keep for one more day',
            isDeleted: true,
            deletedAt: start
                .subtract(const Duration(days: 6))
                .add(const Duration(seconds: 10))
                .millisecondsSinceEpoch,
          );
          await controller.put(soon);
          await controller.put(later);
          await launch(tester);
          await openLibraryFolder(tester, 'Trash');
          expect(find.text('1 day left'), findsOneWidget);
          expect(find.text('2 days left'), findsOneWidget);
          await tester.pump(const Duration(seconds: 11));
          await tester.pumpAndSettle();
          expect(find.text('Delete shortly'), findsNothing);
          expect(find.text('1 day left'), findsOneWidget);
          expect(find.text('2 days left'), findsNothing);
          final deleted = controller.notes.singleWhere(
            (note) => note.id == soon.id,
          );
          expect(deleted.isPurged, true);
          expect(deleted.blocks, isEmpty);
          expect(controller.pending, contains(soon.id));
          expect(
            controller.notes
                .singleWhere((note) => note.id == later.id)
                .isPurged,
            false,
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    },
  );

  testWidgetsAtFixedTime(
    'Trash retention settings save long retention and confirm shortening',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('Settings and account'));
      await tester.pumpAndSettle();
      final setting = find.byKey(const ValueKey('trash-retention'));
      await tester.ensureVisible(setting);
      await tester.tap(setting);
      await tester.pumpAndSettle();
      for (final days in [7, 14, 30, 90]) {
        expect(find.text('$days days'), findsWidgets);
      }
      await tester.tap(find.text('90 days').last);
      await tester.pumpAndSettle();
      expect(container.read(trashRetentionProvider), 90);
      expect(
        container.read(preferencesProvider).getInt('trash_retention_days'),
        90,
      );
      await tester.tap(setting);
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 days').last);
      await tester.pumpAndSettle();
      expect(find.text('Shorten Trash retention?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(container.read(trashRetentionProvider), 90);
    },
  );

  testWidgetsAtFixedTime(
    'home cleans existing blank drafts and keeps saved writing',
    (tester) async {
      final c = container.read(notesProvider.notifier);
      final blank = Note(blocks: [NoteBlock(kind: BlockKind.heading1)]);
      await c.put(blank);
      await c.put(Note(title: 'Keep this'));
      await launch(tester);
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == blank.id)
            .isDeleted,
        true,
      );
      expect(find.text('Untitled note'), findsNothing);
      expect(find.text('Keep this'), findsOneWidget);
      await openLibraryFolder(tester, 'Trash');
      await tester.pumpAndSettle();
      expect(find.text('Untitled note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'home shows a device save issue instead of claiming an unsaved draft is safe',
    (tester) async {
      container.dispose();
      final failing = FailingMemoryStore();
      container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(failing),
          preferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
        ],
      );
      await container.read(notesProvider.notifier).load();
      await launch(tester);
      failing.failWrites = true;
      await tester.tap(find.byTooltip('Create a note'));
      await tester.pumpAndSettle();
      expect(find.text('Save issue'), findsOneWidget);
      expect(
        find.text('Could not save to this device. Check available storage.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Your notes remain on this device'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('note-title')), findsNothing);
      expect(container.read(notesProvider.notifier).pending, isNotEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
