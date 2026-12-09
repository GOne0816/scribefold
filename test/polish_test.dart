import 'fixed_time.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/features/notes/presentation/block_text_controller.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  setUpAll(() async {
    await (FontLoader(
      'SpaceGrotesk',
    )..addFont(rootBundle.load('assets/fonts/SpaceGrotesk.ttf'))).load();
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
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
  tearDown(() => container.dispose());
  Future<void> launch(
    WidgetTester tester, [
    Size size = const Size(420, 920),
  ]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('polish-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, Note note) async {
    await container.read(notesProvider.notifier).put(note);
    await launch(tester);
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  q.QuillEditor editor(WidgetTester tester, int index) =>
      tester.widget<q.QuillEditor>(find.byType(q.QuillEditor).at(index));

  testWidgetsAtFixedTime(
    'Trash supports multi-restore and preserves the original archive state',
    (tester) async {
      final notes = [
        Note(
          title: 'One',
          isDeleted: true,
          blocks: [NoteBlock.text('Keep me')],
        ),
        Note(
          title: 'Two',
          isDeleted: true,
          isArchived: true,
          blocks: [NoteBlock.text('Archived thought')],
        ),
        Note(
          title: 'Other',
          isDeleted: true,
          blocks: [NoteBlock.text('Leave in Trash')],
        ),
      ];
      final c = container.read(notesProvider.notifier);
      for (final n in notes) {
        await c.put(n);
      }
      await launch(tester, const Size(320, 760));
      await openLibraryFolder(tester, 'Trash');
      await tester.pumpAndSettle();
      final position = tester.getTopLeft(find.text('Two'));
      await tester.longPress(find.text('One'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Two')), position);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byTooltip('Accent color'), findsNothing);
      expect(find.byTooltip('Resize cards'), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('polish-capture')),
        matchesGoldenFile('goldens/trash-selection.png'),
      );
      await tester.tap(find.byTooltip('Restore notes'));
      await tester.pumpAndSettle();
      expect(c.notes.firstWhere((n) => n.id == notes[0].id).isDeleted, false);
      final archived = c.notes.firstWhere((n) => n.id == notes[1].id);
      expect(archived.isDeleted, false);
      expect(archived.isArchived, true);
      expect(c.notes.firstWhere((n) => n.id == notes[2].id).isDeleted, true);
      expect(find.byKey(const ValueKey('home-selection-pill')), findsNothing);
      await tester.tap(find.byTooltip('Back to notes'));
      await tester.pumpAndSettle();
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Two'), findsNothing);
      await openLibraryFolder(tester, 'Archive');
      await tester.pumpAndSettle();
      expect(find.text('Two'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Trash bulk deletion confirms the count and only purges selected notes',
    (tester) async {
      final c = container.read(notesProvider.notifier);
      for (final title in ['One', 'Two', 'Other']) {
        await c.put(
          Note(
            title: title,
            isDeleted: true,
            blocks: [NoteBlock.text('Private text $title')],
          ),
        );
      }
      final ids = c.notes
          .where((n) => n.title != 'Other')
          .map((n) => n.id)
          .toSet();
      await launch(tester);
      await openLibraryFolder(tester, 'Trash');
      await tester.pumpAndSettle();
      // A regular tap in Trash also enters selection, without a second menu.
      await tester.tap(find.text('One'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete forever'));
      await tester.pumpAndSettle();
      expect(find.text('Delete 2 notes forever?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.notes.every((n) => !n.isPurged), true);
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete forever'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      final deleted = c.notes.where((n) => ids.contains(n.id));
      expect(
        deleted.every((n) => n.isPurged && n.blocks.isEmpty && n.title.isEmpty),
        true,
      );
      expect(c.notes.firstWhere((n) => n.title == 'Other').isPurged, false);
      final stored = await container.read(localStoreProvider).read('guest');
      expect(stored.pending.containsAll(ids), true);
      expect(
        stored.notes.where((n) => ids.contains(n.id)).every((n) => n.isPurged),
        true,
      );
      expect(find.byKey(const ValueKey('home-selection-pill')), findsNothing);
      expect(find.text('Other'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Android IME Backspace removes an empty block, merges rich text, and can undo',
    (tester) async {
      final note = Note(
        title: 'Boundary editing',
        blocks: [
          NoteBlock(
            delta: [
              {
                'insert': 'Alpha',
                'attributes': {'bold': true},
              },
              {'insert': '\n'},
            ],
          ),
          NoteBlock(),
          NoteBlock(
            delta: [
              {
                'insert': 'Beta',
                'attributes': {'italic': true},
              },
              {'insert': '\n'},
            ],
          ),
        ],
      );
      await open(tester, note);
      editor(tester, 1).focusNode.requestFocus();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.hasAnyClients, true);
      // Actual soft-keyboard update: the invisible editor boundary is deleted.
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '\n',
          selection: TextSelection.collapsed(offset: 0),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.length, 2);
      expect(editor(tester, 0).focusNode.hasFocus, true);
      expect(editor(tester, 0).controller.selection.baseOffset, 6);

      editor(tester, 1).focusNode.requestFocus();
      await tester.pumpAndSettle();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Beta\n',
          selection: TextSelection.collapsed(offset: 0),
        ),
      );
      await tester.pumpAndSettle();
      final merged = container.read(notesProvider).single.blocks.single;
      expect(merged.text, 'AlphaBeta');
      expect(merged.delta.first['attributes']['bold'], true);
      expect(
        merged.delta.any((op) => op['attributes']?['italic'] == true),
        true,
      );
      expect(
        jsonEncode(container.read(notesProvider).single.toJson())
            .contains(BlockTextController.boundary),
        false,
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.map((b) => b.text), [
        'Alpha',
        'Beta',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'hold-to-drag surfaces support reordering in both directions',
    (tester) async {
      final note = Note(
        title: 'Arrange a thought',
        blocks: [
          NoteBlock.text('First paragraph'),
          NoteBlock.text('Second paragraph'),
          NoteBlock.text('Third paragraph'),
        ],
      );
      await open(tester, note);
      final grips = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('block-surface-'),
      );
      expect(grips, findsNWidgets(3));
      final destination = tester.getCenter(grips.last) + const Offset(0, 15);
      final gesture = await tester.startGesture(tester.getCenter(grips.first));
      await tester.pump(const Duration(milliseconds: 1300));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      await gesture.moveTo(destination);
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump(const Duration(milliseconds: 250));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.map((b) => b.text), [
        'Second paragraph',
        'Third paragraph',
        'First paragraph',
      ]);
      final top = tester.getCenter(grips.first) - const Offset(0, 20);
      final reverse = await tester.startGesture(tester.getCenter(grips.last));
      await tester.pump(const Duration(milliseconds: 1300));
      await reverse.moveBy(const Offset(0, -20));
      await tester.pump();
      await reverse.moveTo(top);
      await tester.pump(const Duration(milliseconds: 400));
      await reverse.moveBy(const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 250));
      await reverse.up();
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks.first.text,
        'First paragraph',
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks.first.text,
        'Second paragraph',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Auto bento grows with content and home resize persists',
    (tester) async {
      final short = Note(
        title: 'Short',
        blocks: [NoteBlock.text('A quick idea.')],
      );
      final long = Note(
        title: 'Long',
        blocks: List.generate(
          5,
          (i) => NoteBlock.text(
            'A longer paragraph with enough words to wrap onto several lines.',
          ),
        ),
      );
      await container.read(notesProvider.notifier).put(short);
      await container.read(notesProvider.notifier).put(long);
      await launch(tester);
      final shortCard = find.byWidgetPredicate(
        (w) => w is NoteCard && w.note.id == short.id,
      );
      final longCard = find.byWidgetPredicate(
        (w) => w is NoteCard && w.note.id == long.id,
      );
      expect(
        tester.getSize(longCard).height,
        greaterThan(tester.getSize(shortCard).height + 60),
      );
      await tester.longPress(find.text('Short'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More selection actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resize cards'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Tall'));
      await tester.tap(find.byTooltip('Tall'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == short.id)
            .tileSize,
        TileSize.tall,
      );
      expect(tester.getSize(shortCard).height, 310);
      final stored = await container.read(localStoreProvider).read('guest');
      expect(
        stored.notes.firstWhere((n) => n.id == short.id).tileSize,
        TileSize.tall,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'selection pill supports multiple cards without a modal or shifting the grid',
    (tester) async {
      for (final title in ['One', 'Two', 'Three']) {
        await container
            .read(notesProvider.notifier)
            .put(
              Note(title: title, blocks: [NoteBlock.text('A small thought.')]),
            );
      }
      await launch(tester);
      final position = tester.getTopLeft(find.text('One'));
      await tester.longPress(find.text('One'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('More selection actions'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byTooltip('Create a note'), findsNothing);
      expect(tester.getTopLeft(find.text('One')), position);
      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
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
      expect(
        container.read(notesProvider).where((n) => n.isArchived).length,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'compact pill and horizontal formatting submenu fit a narrow phone',
    (tester) async {
      final note = Note(
        title: 'Small screen',
        blocks: [NoteBlock.text('Readable text')],
      );
      await container.read(notesProvider.notifier).put(note);
      await launch(tester, const Size(320, 760));
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      editor(tester, 0).focusNode.requestFocus();
      editor(tester, 0).controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 9),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Underline'), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('polish-capture')),
        matchesGoldenFile('goldens/pill-icons.png'),
      );
      final rail = find.byKey(const ValueKey('pill-root'));
      await tester.drag(rail, const Offset(-650, 0));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('polish-capture')),
        matchesGoldenFile('goldens/pill-icons-scrolled.png'),
      );
      await tester.drag(rail, const Offset(650, 0));
      await tester.pumpAndSettle();
      await tapPill(tester, 'Text formatting');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('polish-capture')),
        matchesGoldenFile('goldens/formatting-sheet.png'),
      );
      await tapPill(tester, 'Underline');
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .single
            .blocks
            .first
            .delta
            .first['attributes']['underline'],
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'leading and final empty blocks handle Backspace safely, and empty lists exit on Enter',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Empty paragraphs',
          blocks: [NoteBlock(), NoteBlock.text('Next')],
        ),
      );
      editor(tester, 0).focusNode.requestFocus();
      await tester.pumpAndSettle();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '\n',
          selection: TextSelection.collapsed(offset: 0),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.single.text, 'Next');
      editor(tester, 0).controller.replaceText(
        1,
        4,
        '',
        const TextSelection.collapsed(offset: 1),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.length, 1);
      expect(container.read(notesProvider).single.blocks.single.text, isEmpty);
      await tapPill(tester, 'Add content to note');
      await tester.pumpAndSettle();
      await tapPill(tester, 'Bullet list');
      await tester.pumpAndSettle();
      editor(tester, 0).controller.replaceText(
        1,
        0,
        '\n',
        const TextSelection.collapsed(offset: 2),
      );
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.length, 1);
      expect(
        container.read(notesProvider).single.blocks.single.kind,
        BlockKind.paragraph,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'dragging near the viewport edge scrolls a long document',
    (tester) async {
      final note = Note(
        title: 'A longer document',
        blocks: List.generate(35, (i) => NoteBlock.text('Paragraph number $i')),
      );
      await open(tester, note);
      final grip = find.byKey(
        ValueKey('block-surface-${note.blocks.first.id}'),
      );
      final start = tester.getCenter(grip);
      final gesture = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 1300));
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      final viewportBottom = tester
          .getBottomLeft(find.byType(CustomScrollView))
          .dy;
      await gesture.moveTo(Offset(start.dx, viewportBottom - 8));
      // Reorder mode includes a block-options touch target in each row.
      // Give these taller rows enough edge-scroll time to pass the first viewport.
      for (var i = 0; i < 24; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .single
            .blocks
            .indexWhere((b) => b.id == note.blocks.first.id),
        greaterThan(20),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'home pill color and size submenus allow more selection on a narrow phone',
    (tester) async {
      final one = Note(
        title: 'One',
        blocks: [NoteBlock.text('A first thought')],
      );
      final two = Note(
        title: 'Two',
        blocks: [NoteBlock.text('A second thought')],
      );
      final c = container.read(notesProvider.notifier);
      await c.put(one);
      await c.put(two);
      await launch(tester, const Size(320, 760));
      final position = tester.getTopLeft(find.text('Two'));
      await tester.longPress(find.text('One'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getTopLeft(find.text('Two')), position);
      await tester.tap(find.byTooltip('More selection actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accent color'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to selection actions'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('polish-capture')),
        matchesGoldenFile('goldens/selection-colors.png'),
      );
      await tester.ensureVisible(find.byTooltip('Cyan accent'));
      await tester.tap(find.byTooltip('Cyan accent'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).every((n) => n.color == 'cyan'),
        true,
      );
      expect(find.byTooltip('Create a note'), findsOneWidget);
      await tester.longPress(find.text('One'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More selection actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resize cards'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('polish-capture')),
        matchesGoldenFile('goldens/selection-sizes.png'),
      );
      await tester.ensureVisible(find.byTooltip('Small'));
      await tester.tap(find.byTooltip('Small'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .every((n) => n.tileSize == TileSize.small),
        true,
      );
      await tester.longPress(find.text('One'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Move to Trash'));
      await tester.tap(find.byTooltip('Move to Trash'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == one.id)
            .isDeleted,
        true,
      );
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == two.id)
            .isDeleted,
        false,
      );
      await tester.longPress(find.text('Two'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear selection'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Create a note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
