import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_details.dart';
import 'package:scribefold/features/notes/presentation/home_screen.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/features/notes/presentation/note_tile_layout.dart';
import 'package:scribefold/features/notes/presentation/lazy_bento_grid.dart';
import 'package:scribefold/features/notes/presentation/nexa_rich_text.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  test(
    'palette themes are reused across frames with isolated accents and AMOLED',
    () {
      final first = notePaperTheme('cyan', brightness: Brightness.dark);
      for (var i = 0; i < 1000; i++) {
        expect(
          notePaperTheme('cyan', brightness: Brightness.dark),
          same(first),
        );
      }
      expect(
        notePaperTheme('cyan', brightness: Brightness.light),
        isNot(same(first)),
      );
      expect(
        notePaperTheme(
          'cyan',
          brightness: Brightness.dark,
          amoled: true,
        ).scaffoldBackgroundColor,
        Colors.black,
      );
      expect(
        notePaperTheme('pink', brightness: Brightness.dark).colorScheme.primary,
        accents['pink'],
      );
    },
  );
  test('stable bento delegates keep geometry through selection and status rebuilds', () {
    final notes = [
      Note(title: 'One', blocks: [NoteBlock.text('A paragraph')]),
    ];
    final cache = NoteLayoutCache();
    BentoGridDelegate delegate(List<Note> values, {Object? token}) =>
        BentoGridDelegate(
          notes: values,
          cache: cache,
          scaler: TextScaler.noScaling,
          direction: TextDirection.ltr,
          excerpt: (_) => null,
          layoutToken: token,
        );
    final old = delegate(notes);
    expect(delegate([...notes]).shouldRelayout(old), false);
    expect(
      delegate([notes.single.copyWith(title: 'Changed')]).shouldRelayout(old),
      true,
    );
    expect(delegate(notes, token: 'search changed').shouldRelayout(old), true);
  });
  test('variable/wide tile geometry has no overlaps and includes every visible index', () {
    final tiles = [
      for (var i = 0; i < 150; i++)
        NoteTileLayout(i % 7 == 0 ? 2 : 1, 158 + (i % 6) * 35.0),
    ];
    for (final (columns, packGaps) in [
      (1, false),
      for (final columns in [2, 4, 6]) ...[(columns, false), (columns, true)],
    ]) {
      final layout = BentoGridLayout(
        width: columns * 180,
        columns: columns,
        tiles: tiles,
        packGaps: packGaps,
      );
      final rtl = BentoGridLayout(
        width: columns * 180,
        columns: columns,
        tiles: tiles,
        reverse: true,
        packGaps: packGaps,
      );
      expect(layout.sourceIndices.toSet().length, tiles.length);
      expect(rtl.sourceIndices, layout.sourceIndices);
      final rects = [
        for (final g in layout.geometries)
          Rect.fromLTWH(
            g.crossAxisOffset,
            g.scrollOffset,
            g.crossAxisExtent,
            g.mainAxisExtent,
          ),
      ];
      for (var i = 0; i < rects.length; i++) {
        expect(rects[i].left, greaterThanOrEqualTo(0));
        expect(rects[i].right, lessThanOrEqualTo(columns * 180 + .001));
        for (var j = i + 1; j < rects.length; j++) {
          expect(rects[i].overlaps(rects[j]), false);
        }
        expect(
          rtl.geometries[i].crossAxisOffset,
          closeTo(columns * 180 - rects[i].right, .001),
        );
      }
      final max = layout.computeMaxScrollOffset(tiles.length);
      for (var offset = 0.0; offset <= max; offset += 113) {
        final first = layout.getMinChildIndexForScrollOffset(offset);
        final last = layout.getMaxChildIndexForScrollOffset(offset + 720);
        for (var i = 0; i < rects.length; i++) {
          if (rects[i].bottom >= offset && rects[i].top <= offset + 720) {
            expect(i, inInclusiveRange(first, last));
          }
        }
      }
    }
  });

  test(
    'pinned packing backfills room beside a taller card before a wide card',
    () {
      const tiles = [
        NoteTileLayout(1, 340),
        NoteTileLayout(1, 158),
        NoteTileLayout(2, 220),
        NoteTileLayout(1, 158),
      ];
      final packed = BentoGridLayout(
        width: 360,
        columns: 2,
        tiles: tiles,
        packGaps: true,
      );
      final ungrouped = BentoGridLayout(width: 360, columns: 2, tiles: tiles);
      expect(packed.sourceIndices, [0, 1, 3, 2]);
      final narrow = packed.geometries[2];
      expect(narrow.crossAxisOffset, packed.geometries[1].crossAxisOffset);
      expect(
        narrow.scrollOffset,
        packed.geometries[1].trailingScrollOffset + 12,
      );
      expect(
        narrow.trailingScrollOffset,
        lessThan(packed.geometries[3].scrollOffset),
      );
      expect(
        packed.computeMaxScrollOffset(tiles.length),
        lessThan(ungrouped.computeMaxScrollOffset(tiles.length)),
      );
    },
  );

  test('pinned packing can move a wide card above a group of uneven cards', () {
    const tiles = [
      NoteTileLayout(1, 310),
      NoteTileLayout(1, 158),
      NoteTileLayout(2, 220),
      NoteTileLayout(1, 310),
    ];
    final packed = BentoGridLayout(
      width: 360,
      columns: 2,
      tiles: tiles,
      packGaps: true,
    );
    final ungrouped = BentoGridLayout(width: 360, columns: 2, tiles: tiles);
    expect(packed.sourceIndices.first, 2);
    expect(packed.geometries.first.crossAxisExtent, 360);
    expect(
      packed.computeMaxScrollOffset(tiles.length),
      lessThan(ungrouped.computeMaxScrollOffset(tiles.length)),
    );
    for (var i = 0; i < tiles.length; i++) {
      expect(
        packed.geometries[i].mainAxisExtent,
        tiles[packed.sourceIndices[i]].height,
      );
    }
  });

  test('measurement cache survives selection and invalidates content/width changes', () {
    final cache = NoteLayoutCache();
    final note = Note(
      title: 'Measured',
      blocks: [NoteBlock.text('Long text. ' * 35)],
    );
    NoteTileLayout measure(Note n, double width) => cache.measure(
      n,
      cellWidth: width,
      columns: 2,
      scaler: TextScaler.noScaling,
      direction: TextDirection.ltr,
    );
    final first = measure(note, 170);
    expect(measure(note, 170), same(first));
    expect(
      measure(note.copyWith(title: 'Changed title'), 170),
      isNot(same(first)),
    );
    expect(measure(note, 140), isNot(same(first)));
  });

  late ProviderContainer container;
  late MemoryLocalStore store;
  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcomed': true});
    store = MemoryLocalStore();
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
  });
  tearDown(() => container.dispose());
  Future<void> launch(WidgetTester tester, List<Note> notes) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    store.snapshots['guest'] = LocalSnapshot(notes, {});
    await container.read(notesProvider.notifier).load();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const NexaApp()),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the Pinned section packs cards and keeps their selection keyed to the note',
    (tester) async {
      final notes = [
        Note(
          id: 'pinned-tall',
          title: 'First tall pin',
          isPinned: true,
          updatedAt: 400,
          tileSize: TileSize.tall,
        ),
        Note(
          id: 'pinned-small',
          title: 'Short pin',
          isPinned: true,
          updatedAt: 300,
          tileSize: TileSize.small,
        ),
        Note(
          id: 'pinned-wide',
          title: 'Wide pin',
          isPinned: true,
          updatedAt: 200,
          tileSize: TileSize.large,
        ),
        Note(
          id: 'pinned-last',
          title: 'Last tall pin',
          isPinned: true,
          updatedAt: 100,
          tileSize: TileSize.tall,
        ),
      ];
      await launch(tester, notes);
      final wide = find.byKey(const ValueKey('note-tile-pinned-wide'));
      final first = find.byKey(const ValueKey('note-tile-pinned-tall'));
      expect(tester.getRect(wide).bottom, lessThan(tester.getRect(first).top));
      await tester.longPress(find.text('Short pin'));
      await tester.pumpAndSettle();
      final dynamic state = tester.state(find.byType(HomeScreen));
      expect(state.selected, {'pinned-small'});
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Auto keeps compact cards in one column using visible preview content',
    (tester) async {
      final wallet = Note(
        title: 'Sample wallet',
        blocks: [
          for (var i = 0; i < NoteTileLayout.previewBlockLimit; i++)
            NoteBlock(
              kind: BlockKind.details,
              details: NoteDetails(
                name: 'Card ${i + 1}',
                rows: [
                  DetailEntry(
                    label: 'Reference',
                    value: 'hidden example ' * 60,
                  ),
                ],
              ),
            ),
          NoteBlock.text('A long paragraph beyond the preview. ' * 60),
        ],
      );
      final short = Note(
        title: 'Short note',
        blocks: [NoteBlock.text('One idea.')],
      );
      final explicitWide = Note(
        title: 'Manual width',
        blocks: [NoteBlock.text('One idea.')],
        tileSize: TileSize.wide,
      );
      await launch(tester, [wallet, short, explicitWide]);
      Size tile(Note note) =>
          tester.getSize(find.byKey(ValueKey('note-tile-${note.id}')));
      expect(tile(short).height, lessThan(135));
      expect(tile(wallet).height, greaterThan(tile(short).height));
      expect(tile(explicitWide).height, greaterThanOrEqualTo(144));
      expect(tile(wallet).width, tile(short).width);
      expect(tile(wallet).width, lessThan(220));
      expect(tile(explicitWide).width, greaterThan(tile(wallet).width * 2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('long card text lays out only the visible preview window', (
    tester,
  ) async {
    final text = 'A long paragraph with inline formatting. ' * 2000;
    final note = Note(
      id: 'long-preview',
      title: 'Long preview',
      tileSize: TileSize.small,
      blocks: [NoteBlock.text(text)],
    );
    await launch(tester, [note]);
    final rich = find.descendant(
      of: find.byType(NoteCard),
      matching: find.byType(NexaRichText),
    );
    final preview = tester.widget<NexaRichText>(rich);
    expect(preview.maxLines, inInclusiveRange(2, 10));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: rich, matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isTrue);
    expect(paragraph.size.height, lessThan(200));
    expect(tester.layers.whereType<ShaderMaskLayer>(), isEmpty);
    expect(
      container.read(notesProvider).single.blocks.single.text,
      text.trimRight(),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '400 notes mount a bounded visible range; recycled selection persists',
    (tester) async {
      final notes = [
        for (var i = 0; i < 400; i++)
          Note(
            id: 'card-$i',
            title: 'Card $i',
            createdAt: 100,
            updatedAt: 10000 - i,
            tileSize: i % 9 == 0 ? TileSize.wide : TileSize.auto,
            blocks: [NoteBlock.text('A note with a few lines. ' * (1 + i % 6))],
          ),
      ];
      await launch(tester, notes);
      final initial = find.byType(NoteCard).evaluate().length;
      debugPrint('Mounted cards out of 400 at home: $initial');
      expect(initial, inInclusiveRange(2, 25));
      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      final position = tester.state<ScrollableState>(scroll).position;
      await tester.fling(scroll, const Offset(0, -2200), 2600);
      for (var frame = 0; frame < 15; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(NoteCard).evaluate().length, lessThan(30));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('Card 399'), findsOneWidget);
      await tester.longPress(find.text('Card 399'));
      await tester.pumpAndSettle();
      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('Card 399'), findsNothing);
      await tester.tap(find.text('Card 0'));
      await tester.pumpAndSettle();
      final dynamic state = tester.state(find.byType(HomeScreen));
      expect(state.selected, {'card-399', 'card-0'});
      expect(find.byType(NoteCard).evaluate().length, lessThan(30));
    },
  );

  testWidgets(
    'long-note opening mounts one bounded live editor without a preview handoff',
    (tester) async {
      final note = Note(
        title: 'Long document',
        blocks: [
          for (var i = 0; i < 250; i++)
            NoteBlock.text('Paragraph $i. Some writing.'),
        ],
      );
      await launch(tester, [note]);
      await tester.tap(find.text(note.title));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        find.byWidgetPredicate((w) => w is Hero && w.tag == 'note-${note.id}'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('note-title')), findsOneWidget);
      final dynamic state = tester.state(find.byType(NoteEditor));
      final title = tester.renderObject(
        find.byKey(const ValueKey('note-title')),
      );
      final liveCount = state.controllers.length as int;
      expect(liveCount, inExclusiveRange(0, 35));
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        tester.renderObject(find.byKey(const ValueKey('note-title'))),
        same(title),
      );
      expect(state.controllers.length as int, liveCount);
      await tester.pumpAndSettle();
      expect(state.controllers.length as int, lessThan(35));
      debugPrint(
        'Quill controllers created at opening out of 250: ${state.controllers.length}',
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.toJson(), note.toJson());
    },
  );
}
