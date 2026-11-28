import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/document_find.dart';
import 'package:scribefold/features/notes/presentation/document_find_highlights.dart';
import 'package:scribefold/features/notes/domain/note_details.dart';
import 'package:scribefold/features/notes/presentation/block_copy_button.dart';
import 'package:scribefold/features/notes/presentation/details_block.dart';
import 'package:scribefold/features/notes/presentation/details_value_row.dart';
import 'package:scribefold/features/notes/presentation/details_card_surface.dart';
import 'package:scribefold/app/motion.dart';
import 'package:scribefold/features/notes/presentation/document_find_navigation.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/notes/presentation/nexa_rich_text.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'note_details_test.dart' show sampleDetails;
import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  final copied = <String>[];
  setUpAll(() async {
    for (final family in ['SpaceGrotesk', 'JetBrainsMono']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
    final font = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
    copied.clear();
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NoteClipboard.channel, (call) async {
          expect(call.method, 'copySensitive');
          copied.add((call.arguments as Map)['text'] as String);
          return null;
        });
  });
  tearDown(() {
    container.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NoteClipboard.channel, null);
  });
  Note saved() => container.read(notesProvider).single;
  Finder inputs() => find.descendant(
    of: find.byType(DetailsBlock),
    matching: find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText != 'Details',
    ),
  );
  Future<void> open(
    WidgetTester tester,
    Note note, {
    double width = 420,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 920);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await container.read(notesProvider.notifier).put(note);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('details-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  Future<void> undo(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
  }

  void activate(WidgetTester tester) {
    final editor = tester.widget<q.QuillEditor>(
      find.byType(q.QuillEditor).first,
    );
    editor.focusNode.requestFocus();
  }

  testWidgetsAtFixedTime(
    'labelled text converts explicitly, copies only values, and survives Undo/reopen',
    (tester) async {
      const text =
          'Holder: Sample Person\nReference: 001234567890\nSite: https://example.test/a:b';
      final source = NoteBlock.text(text);
      final note = Note(title: 'Quick details', blocks: [source]);
      await open(tester, note);
      activate(tester);
      await tester.pumpAndSettle();
      await tapPill(tester, 'Details');
      expect(saved().blocks.single.id, source.id);
      expect(saved().blocks.single.kind, BlockKind.details);
      expect(saved().blocks.single.details!.rows[1].value, '001234567890');
      await tester.tap(find.byTooltip('Done editing details'));
      await tester.pumpAndSettle();
      expect(inputs(), findsNothing);
      await tester.tap(find.byTooltip('Copy Reference'));
      await tester.pumpAndSettle();
      expect(copied, ['001234567890']);
      await tester.pump(const Duration(seconds: 3));
      await undo(tester);
      expect(saved().blocks.single.kind, BlockKind.paragraph);
      expect(saved().blocks.single.copyText, text);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.details!.rows.length, 3);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy Reference'), findsNothing);
      await tester.tap(find.byTooltip('Expand details'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy Reference'), findsOneWidget);
      expect(saved().blocks.single.details!.text, text);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'mixed prose stays intact when adding Details; filled Details cannot be overwritten by type changes',
    (tester) async {
      final original = NoteBlock.text('Reference: 00123\nKeep this prose');
      await open(tester, Note(title: 'Keep every word', blocks: [original]));
      activate(tester);
      await tester.pumpAndSettle();
      await tapPill(tester, 'Details');
      expect(saved().blocks.first.toJson(), original.toJson());
      expect(saved().blocks.last.kind, BlockKind.details);
      await tester.enterText(inputs().first, 'Reference');
      await tester.enterText(inputs().last, '00042');
      await tester.pumpAndSettle();
      final details = saved().blocks.last;
      await tapPill(tester, 'Quote');
      expect(saved().blocks[1].toJson(), details.toJson());
      expect(saved().blocks.last.kind, BlockKind.quote);
      await undo(tester);
      expect(saved().blocks.length, 2);
      expect(saved().blocks.last.details!.rows.single.value, '00042');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'Details row navigation keeps the keyboard, adds rows and restores removal in one Undo',
    (tester) async {
      await open(tester, Note(title: 'Editable rows'));
      activate(tester);
      await tester.pumpAndSettle();
      await tapPill(tester, 'Details');
      await tester.enterText(inputs().first, 'Reference');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(inputs().last).focusNode!.hasFocus, true);
      await tester.enterText(inputs().last, '00123');
      final hides = tester.testTextInput.log
          .where((c) => c.method == 'TextInput.hide')
          .length;
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(saved().blocks.single.details!.rows.length, 2);
      expect(
        tester.widget<TextField>(inputs().at(2)).focusNode!.hasFocus,
        true,
      );
      expect(
        tester.testTextInput.log
            .where((c) => c.method == 'TextInput.hide')
            .length,
        hides,
      );
      await tester.enterText(inputs().at(2), 'Website');
      await tester.enterText(inputs().at(3), 'https://example.test');
      await tester.tap(find.byTooltip('Add detail'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.details!.rows.length, 3);
      expect(
        tester.widget<TextField>(inputs().at(4)).focusNode!.hasFocus,
        true,
      );
      expect(
        tester.testTextInput.log
            .where((c) => c.method == 'TextInput.hide')
            .length,
        hides,
      );
      await undo(tester);
      // Finish the row edit without losing the values when the first row goes.
      await tester.tap(find.byTooltip('Edit details'));
      await tester.pumpAndSettle();
      final before = saved().blocks.single.details!.toJson();
      await tester.tap(find.byTooltip('Remove Reference'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.details!.rows.single.label, 'Website');
      expect(
        tester.widget<TextField>(inputs().first).controller!.text,
        'Website',
      );
      expect(
        tester.widget<TextField>(inputs().last).controller!.text,
        'https://example.test',
      );
      await undo(tester);
      expect(saved().blocks.single.details!.toJson(), before);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'Details private clipboard keeps complete rows and paste is separate from value copying',
    (tester) async {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(),
      );
      await open(tester, Note(title: 'Portable rows', blocks: [block]));
      await tester.tap(find.byTooltip('Edit details'));
      await tester.pumpAndSettle();
      await tapPill(tester, 'Copy block');
      expect(container.read(blockClipboardProvider), isNotNull);
      expect(copied, isEmpty);
      await tapPill(tester, 'Paste block');
      expect(saved().blocks.length, 2);
      expect(saved().blocks.first.id, block.id);
      expect(saved().blocks.last.id, isNot(block.id));
      expect(saved().blocks.last.details!.toJson(), block.details!.toJson());
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'reading Details supports hold-swipe copy and delete with Undo',
    (tester) async {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(),
      );
      await open(tester, Note(title: 'Movable fields', blocks: [block]));
      for (final dx in [-88.0, 88.0]) {
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(ValueKey('block-surface-${block.id}'))),
        );
        await tester.pump(const Duration(milliseconds: 675));
        await gesture.moveBy(Offset(dx, 0));
        await tester.pumpAndSettle();
        await gesture.up();
        await tester.pumpAndSettle();
        if (dx < 0) {
          expect(
            container
                .read(blockClipboardProvider)!
                .instantiate(0)
                .single
                .details!
                .toJson(),
            block.details!.toJson(),
          );
          expect(saved().blocks.single.id, block.id);
          expect(copied, isEmpty);
        } else {
          expect(
            saved().blocks.where((b) => b.kind == BlockKind.details),
            isEmpty,
          );
          await undo(tester);
          expect(saved().blocks.single.toJson(), block.toJson());
        }
      }
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'find navigates Details labels and values without editing or saving them',
    (tester) async {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(),
      );
      await open(tester, Note(title: 'Find a field', blocks: [block]));
      final before = saved().toJson();
      await tester.tap(find.byTooltip('Edit details'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find in note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('find-in-note-input')),
        '001234',
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      final scope = tester.widget<DocumentFindScope>(
        find.byType(DocumentFindScope),
      );
      expect(scope.current!.kind, FindFieldKind.details);
      expect(
        scope.current!.fieldId,
        findDetailsField(block.id, block.details!.rows[1].id, true),
      );
      expect(find.text('1/1'), findsOneWidget);
      expect(inputs(), findsNothing);
      expect(saved().toJson(), before);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'find reveals the correct row when Details values repeat',
    (tester) async {
      final rows = List.generate(
        12,
        (i) => DetailEntry(
          label: 'Field $i',
          value: i == 0 || i == 11 ? 'Repeated-value' : 'Other value $i',
        ),
      );
      final block = NoteBlock(
        kind: BlockKind.details,
        details: NoteDetails(rows: rows),
      );
      await open(tester, Note(title: 'Repeated fields', blocks: [block]));
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find in note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('find-in-note-input')),
        'Repeated-value',
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Next match'));
      await tester.pumpAndSettle();
      final scope = tester.widget<DocumentFindScope>(
        find.byType(DocumentFindScope),
      );
      expect(
        scope.current!.fieldId,
        findDetailsField(block.id, rows.last.id, true),
      );
      final render = tester
          .element(find.byKey(ValueKey(scope.current!.fieldId)))
          .findRenderObject()!;
      final rect = paragraphFindRect(
        findParagraph(render)!,
        0,
        'Repeated-value'.length,
      )!;
      expect(rect.top, greaterThan(100));
      expect(rect.bottom, lessThan(860));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'filled cards default folded, dispose hidden rows, and unfolding never changes history',
    (tester) async {
      final details = NoteDetails(
        name: 'Everyday card',
        rows: List.generate(
          80,
          (i) => DetailEntry(label: 'Field $i', value: 'Sample value $i'),
        ),
      );
      final block = NoteBlock(kind: BlockKind.details, details: details);
      await open(tester, Note(title: 'Compact card', blocks: [block]));
      final before = saved().toJson();
      final historyBefore = container
          .read(notesProvider.notifier)
          .history
          .encode();
      expect(find.byType(DetailsValueRow), findsNothing);
      expect(inputs(), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DetailsBlock),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
      expect(
        tester.getSize(find.byType(DetailsCardSurface)).height,
        lessThan(130),
      );
      expect(find.text('80 fields'), findsOneWidget);
      await tester.tap(find.byTooltip('Expand details'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsValueRow), findsNWidgets(80));
      expect(
        find.descendant(
          of: find.byType(DetailsBlock),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
      expect(saved().toJson(), before);
      await tester.ensureVisible(find.byTooltip('Collapse details'));
      await tester.tap(find.byTooltip('Collapse details'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsValueRow), findsNothing);
      expect(find.byType(BlockCopyButton), findsNothing);
      expect(saved().toJson(), before);
      expect(
        container.read(notesProvider.notifier).history.encode(),
        historyBefore,
      );
      expect(tester.hasRunningAnimations, false);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'new card opens for typing, remains open for copying, then header folds it',
    (tester) async {
      await open(tester, Note(title: 'A new card'));
      activate(tester);
      await tester.pumpAndSettle();
      await tapPill(tester, 'Details');
      expect(inputs(), findsNWidgets(2));
      expect(
        tester.widget<TextField>(inputs().first).focusNode!.hasFocus,
        true,
      );
      await tester.enterText(inputs().first, 'Reference');
      await tester.enterText(inputs().last, '00123');
      await tester.tap(find.byTooltip('Done editing details'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Collapse details'), findsOneWidget);
      await tester.tap(find.byTooltip('Copy Reference'));
      await tester.pumpAndSettle();
      expect(copied, ['00123']);
      await tester.pump(const Duration(seconds: 3));
      final header = find.byKey(
        ValueKey(findDetailsNameField(saved().blocks.single.id)),
      );
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand details'), findsOneWidget);
      expect(find.byType(DetailsValueRow), findsNothing);
      await tester.tap(find.byTooltip('Edit details'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(inputs().last).controller!.text, '00123');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'Find expands only a matched card and restores its folded reading state',
    (tester) async {
      final first = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(name: 'Everyday card'),
      );
      final second = NoteBlock(
        kind: BlockKind.details,
        details: NoteDetails(
          name: 'Other card',
          rows: [DetailEntry(label: 'Other', value: 'unrelated')],
        ),
      );
      await open(
        tester,
        Note(title: 'Find folded cards', blocks: [first, second]),
      );
      expect(find.byType(DetailsValueRow), findsNothing);
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find in note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('find-in-note-input')),
        '001234',
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsValueRow), findsNWidgets(3));
      expect(
        find.byKey(
          ValueKey(findDetailsField(first.id, first.details!.rows[1].id, true)),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close find'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsValueRow), findsNothing);
      expect(find.byTooltip('Expand details'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'fold animation clips at native text size and respects reduced motion',
    (tester) async {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(name: 'Everyday card'),
      );
      await open(tester, Note(title: 'Quiet disclosure', blocks: [block]));
      final initial = tester.getSize(find.byType(DetailsCardSurface)).height;
      await tester.tap(find.byTooltip('Expand details'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final animated = find.descendant(
        of: find.byType(DetailsBlock),
        matching: find.byType(AnimatedSize),
      );
      expect(animated, findsOneWidget);
      expect(tester.getSize(animated).height, greaterThan(initial));
      expect(tester.hasRunningAnimations, true);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, false);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(DetailsBlock),
          matching: find.byType(NexaAnimatedSize),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(DetailsBlock),
          matching: find.byType(AnimatedSize),
        ),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Collapse details'));
      await tester.pump();
      expect(find.byType(DetailsValueRow), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'many cards recycle without hidden editors and remember reading folds',
    (tester) async {
      final blocks = List.generate(
        30,
        (i) => NoteBlock(
          kind: BlockKind.details,
          details: sampleDetails(name: 'Reference card $i'),
        ),
      );
      await open(tester, Note(title: 'A compact collection', blocks: blocks));
      final before = saved().toJson();
      expect(find.byType(DetailsValueRow), findsNothing);
      expect(find.byType(DetailsCardSurface).evaluate().length, lessThan(20));
      await tester.tap(
        find.byKey(ValueKey('details-toggle-${blocks.first.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DetailsValueRow), findsNWidgets(3));
      await tester.fling(
        find.byType(CustomScrollView).last,
        const Offset(0, -1600),
        2400,
      );
      await tester.pumpAndSettle();
      expect(find.byType(DetailsValueRow), findsNothing);
      expect(find.byType(DetailsCardSurface).evaluate().length, lessThan(20));
      expect(
        find.descendant(
          of: find.byType(DetailsBlock),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
      await tester.fling(
        find.byType(CustomScrollView).last,
        const Offset(0, 4500),
        4000,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('details-toggle-${blocks.first.id}')),
        findsOneWidget,
      );
      expect(find.byType(DetailsValueRow), findsNWidgets(3));
      expect(tester.hasRunningAnimations, false);
      expect(saved().toJson(), before);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  Finder nameInput() => find.descendant(
    of: find.byType(DetailsBlock),
    matching: find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Details',
    ),
  );

  testWidgetsAtFixedTime(
    'rename Details inline with keyboard Next, Undo, copy and persistence',
    (tester) async {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(),
      );
      final note = Note(title: 'Named fields', blocks: [block]);
      await open(tester, note);
      await tester.tap(find.byTooltip('Edit details'));
      await tester.pumpAndSettle();
      await tester.enterText(nameInput(), 'Amazon Pay ICICI Credit Card');
      await tester.pumpAndSettle();
      final hides = tester.testTextInput.log
          .where((c) => c.method == 'TextInput.hide')
          .length;
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(inputs().at(1)).focusNode!.hasFocus,
        true,
      );
      expect(
        tester.testTextInput.log
            .where((c) => c.method == 'TextInput.hide')
            .length,
        hides,
      );
      await tester.tap(find.byTooltip('Done editing details'));
      await tester.pumpAndSettle();
      expect(
        saved().blocks.single.details!.name,
        'Amazon Pay ICICI Credit Card',
      );
      await tester.tap(find.byTooltip('Copy Reference'));
      await tester.pumpAndSettle();
      expect(copied, ['001234567890']);
      await tester.pump(const Duration(seconds: 3));
      await undo(tester);
      expect(saved().blocks.single.details!.name, '');
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      expect(
        saved().blocks.single.details!.name,
        'Amazon Pay ICICI Credit Card',
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Amazon Pay ICICI Credit Card'), findsOneWidget);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<NexaRichText>(
              find.byKey(ValueKey(findDetailsNameField(block.id))),
            )
            .text
            .toPlainText(),
        'Amazon Pay ICICI Credit Card',
      );
      expect(
        saved().blocks.single.details!.rows.map((r) => r.value),
        block.details!.rows.map((r) => r.value),
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'find navigates a custom Details heading and clearing it restores Details',
    (tester) async {
      final block = NoteBlock(
        kind: BlockKind.details,
        details: sampleDetails(name: 'Union Bank Debit Card'),
      );
      await open(tester, Note(title: 'Find a card', blocks: [block]));
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find in note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('find-in-note-input')),
        'Union Bank',
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      final scope = tester.widget<DocumentFindScope>(
        find.byType(DocumentFindScope),
      );
      expect(scope.current!.fieldId, findDetailsNameField(block.id));
      expect(scope.current!.cellId, isNull);
      expect(find.text('1/1'), findsOneWidget);
      await tester.tap(find.byTooltip('Close find'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit details'));
      await tester.pumpAndSettle();
      await tester.enterText(nameInput(), '');
      await tester.tap(find.byTooltip('Done editing details'));
      await tester.pumpAndSettle();
      expect(saved().blocks.single.details!.name, '');
      expect(
        tester
            .widget<NexaRichText>(
              find.byKey(ValueKey(findDetailsNameField(block.id))),
            )
            .text
            .toPlainText(),
        'Details',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime('custom Details names wrap cleanly ${mode.name}', (
      tester,
    ) async {
      await open(
        tester,
        Note(
          title: 'Cards & IDs',
          blocks: [
            NoteBlock(
              kind: BlockKind.details,
              details: NoteDetails(
                name: 'Amazon Pay ICICI Credit Card',
                rows: [DetailEntry(label: 'Reference', value: 'DEMO-CARD-01')],
              ),
            ),
            NoteBlock(
              kind: BlockKind.details,
              details: NoteDetails(
                name: 'Aadhaar & PAN',
                rows: [DetailEntry(label: 'Reference', value: 'DEMO-ID-02')],
              ),
            ),
          ],
        ),
        width: 320,
        scale: 1.3,
      );
      await container.read(themeModeProvider.notifier).set(mode);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('details-capture')),
        matchesGoldenFile('goldens/details-named-${mode.name}.png'),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime(
      'Details compact view and pill groups ${mode.name}',
      (tester) async {
        await open(
          tester,
          Note(
            title: 'Everyday details',
            blocks: [
              NoteBlock.text('One tap to copy just the value.'),
              NoteBlock(kind: BlockKind.details, details: sampleDetails()),
            ],
          ),
        );
        await container.read(themeModeProvider.notifier).set(mode);
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('details-capture')),
          matchesGoldenFile('goldens/details-${mode.name}.png'),
        );
        await tester.tap(find.byTooltip('Expand details'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('details-capture')),
          matchesGoldenFile('goldens/details-expanded-${mode.name}.png'),
        );
        await tester.tap(find.byTooltip('Edit details'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('details-capture')),
          matchesGoldenFile('goldens/details-fields-${mode.name}.png'),
        );
        await tapPill(tester, 'Copy and paste');
        expect(find.byTooltip('Copy block'), findsOneWidget);
        expect(find.byTooltip('Paste block'), findsOneWidget);
        expect(find.byTooltip('Text formatting'), findsNothing);
        await expectLater(
          find.byKey(const ValueKey('details-capture')),
          matchesGoldenFile('goldens/pill-clipboard-${mode.name}.png'),
        );
        await tester.tap(find.byTooltip('Back to tools'));
        await tester.pumpAndSettle();
        await tapPill(tester, 'Nesting and spacing');
        expect(find.byTooltip('More spacing'), findsOneWidget);
        expect(find.byTooltip('Split block at cursor'), findsNothing);
        await expectLater(
          find.byKey(const ValueKey('details-capture')),
          matchesGoldenFile('goldens/pill-layout-${mode.name}.png'),
        );
        await tester.tap(find.byTooltip('Back to tools'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Split block at cursor'), findsOneWidget);
        expect(find.byTooltip('Add child block'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgetsAtFixedTime(
    'Details remains usable at 320 px and large text with caret above the pill',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Accessible rows',
          blocks: [
            for (var i = 0; i < 5; i++) NoteBlock.text('A short paragraph.'),
            NoteBlock(kind: BlockKind.details, details: sampleDetails()),
          ],
        ),
        width: 320,
        scale: 1.5,
      );
      await tester.ensureVisible(find.byTooltip('Edit details'));
      await tester.tap(find.byTooltip('Edit details'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      await tester.enterText(
        inputs().last,
        'https://example.test/a-long-reference-value',
      );
      await tester.pumpAndSettle();
      final editable = find.descendant(
        of: inputs().last,
        matching: find.byType(EditableText),
      );
      final render = tester.renderObject<RenderBox>(editable);
      expect(
        render.localToGlobal(Offset.zero).dy + render.size.height,
        lessThan(tester.getTopLeft(find.byType(FormattingToolbar)).dy),
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
