import 'dart:math' as math;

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
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/presentation/table_block.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/history/presentation/history_sheet.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;
import 'table_test.dart' show sampleTable;
import 'table_calculations_test.dart' show calculationTable;

import 'package:scribefold/features/notes/domain/table_calculations.dart';

void main() {
  late ProviderContainer container;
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
          key: ValueKey('table-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  Note saved() =>
      container.read(notesProvider).firstWhere((n) => n.id == 'table-note');
  NoteTable data() =>
      saved().blocks.firstWhere((b) => b.kind == BlockKind.table).table!;
  TableBlockState state(WidgetTester tester) =>
      tester.state<TableBlockState>(find.byType(TableBlock).first);
  q.QuillEditor focused(WidgetTester tester) => tester
      .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
      .singleWhere((e) => e.focusNode.hasFocus);
  Future<void> input(WidgetTester tester, String text) async {
    final c = focused(tester).controller;
    final range = c.selection;
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: c.document.toPlainText().replaceRange(
          range.start,
          range.end,
          text,
        ),
        selection: TextSelection.collapsed(offset: range.start + text.length),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> cell(WidgetTester tester, int r, int c) async {
    await tester.tap(
      find.byKey(ValueKey('table-cell-${data().rows[r][c].id}')),
    );
    await tester.pumpAndSettle();
  }

  void visibleCaret(WidgetTester tester) {
    final editor = focused(tester);
    final render = editor.config.editorKey!.currentState!.renderEditor;
    final caret = render.getLocalRectForCaret(
      TextPosition(offset: editor.controller.selection.extentOffset),
    );
    final bottom = render.localToGlobal(caret.bottomRight).dy;
    final barTop = tester.getTopLeft(find.byType(FormattingToolbar)).dy;
    final keyboardTop =
        tester.view.physicalSize.height - tester.view.viewInsets.bottom;
    expect(bottom, lessThanOrEqualTo(math.min(barTop, keyboardTop) - 8));
    expect(render.localToGlobal(caret.topLeft).dy, greaterThan(56));
  }

  testWidgetsAtFixedTime(
    'late keyboard updates and Next actions from the previous cell cannot edit the destination',
    (tester) async {
      final block = NoteBlock(kind: BlockKind.table);
      final table = block.table!.setCell(0, 1, [
        {'insert': 'Keep destination\n'},
      ]);
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Late keyboard messages',
          blocks: [block.copyWith(table: table)],
        ),
      );
      await cell(tester, 0, 0);
      await input(tester, 'Previous');
      int clientId() =>
          (tester.testTextInput.log
                          .lastWhere(
                            (call) => call.method == 'TextInput.setClient',
                          )
                          .arguments
                      as List)
                  .first
              as int;
      Future<void> send(int id, String method, Object value) async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/textinput',
          const JSONMethodCodec().encodeMethodCall(
            MethodCall(method, [id, value]),
          ),
          (_) {},
        );
      }

      final oldId = clientId();
      await tester.testTextInput.receiveAction(TextInputAction.next);
      // Android may have queued a final composition/selection update before
      // processing our new cell state. It must still belong to the old cell.
      await send(
        oldId,
        'TextInputClient.updateEditingState',
        const TextEditingValue(
          text: '\u200BPrevious\n',
          selection: TextSelection.collapsed(offset: 9),
          composing: TextRange(start: 1, end: 9),
        ).toJSON(),
      );
      await tester.pumpAndSettle();
      expect(data().rows[0][1].text, 'Keep destination');
      expect(
        focused(tester).controller.document.toPlainText(),
        '\u200BKeep destination\n',
      );
      expect(clientId(), isNot(oldId));
      await send(
        oldId,
        'TextInputClient.performAction',
        'TextInputAction.next',
      );
      await tester.pump();
      expect(state(tester).selectedCellId, data().rows[0][1].id);
      await input(tester, ' appended');
      expect(data().rows[0][0].text, 'Previous');
      expect(data().rows[0][1].text, 'Keep destination appended');
      expect(tester.testTextInput.isVisible, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'typing and navigating before the next frame preserves every cell edit',
    (tester) async {
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Fast table entry',
          blocks: [NoteBlock(kind: BlockKind.table)],
        ),
      );
      await cell(tester, 0, 0);
      final table = state(tester);
      for (final word in ['First', 'Second', 'Third', 'Fourth', 'Fifth']) {
        table.controller!.replaceText(
          1,
          0,
          word,
          TextSelection.collapsed(offset: word.length + 1),
        );
        table.nextCell();
      }
      await tester.pumpAndSettle();
      expect(data().rows[0][0].text, 'First');
      expect(data().rows[0][1].text, 'Second');
      expect(data().rows[1][0].text, 'Third');
      expect(data().rows[1][1].text, 'Fourth');
      expect(data().rows[2][0].text, 'Fifth');
      expect(data().rows[2][1].text, '');
      expect(table.controller!.document.toPlainText(), '\u200B\n');
      expect(tester.testTextInput.isVisible, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'cell navigation clears prior IME composition without hiding keyboard',
    (tester) async {
      final block = NoteBlock(kind: BlockKind.table);
      final table = block.table!.setCell(0, 1, [
        {'insert': 'Destination content\n'},
      ]);
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Composition',
          blocks: [block.copyWith(table: table)],
        ),
      );
      await cell(tester, 0, 0);
      await input(tester, 'Previous');
      final text = focused(tester).controller.document.toPlainText();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: text,
          selection: const TextSelection.collapsed(offset: 9),
          composing: const TextRange(start: 1, end: 9),
        ),
      );
      await tester.pump();
      tester.testTextInput.log.clear();
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(
        tester.testTextInput.editingState!['text'],
        '\u200BDestination content\n',
      );
      expect(tester.testTextInput.editingState!['composingBase'], -1);
      expect(
        focused(tester).controller.selection.extentOffset,
        focused(tester).controller.document.length - 1,
      );
      await input(tester, ' appended');
      expect(data().rows[0][1].text, 'Destination content appended');
      final dynamic raw = focused(tester).config.editorKey!.currentState;
      expect(raw.composingRange.value, TextRange.empty);
      expect(
        tester.testTextInput.log.where(
          (c) =>
              c.method == 'TextInput.hide' ||
              c.method == 'TextInput.clearClient',
        ),
        isEmpty,
      );
      expect(data().rows[0][0].text, 'Previous');
      expect(data().rows[0][1].text, 'Destination content appended');
    },
  );

  testWidgetsAtFixedTime(
    'cell changes paint only destination content before any typing',
    (tester) async {
      final block = NoteBlock(kind: BlockKind.table);
      await open(
        tester,
        Note(id: 'table-note', title: 'Cell paint', blocks: [block]),
      );
      await cell(tester, 0, 0);
      await input(tester, 'Previous cell content');
      final key = focused(tester).config.editorKey!;
      String visible() => tester
          .widgetList<RichText>(
            find.descendant(
              of: find.byType(q.QuillEditor),
              matching: find.byType(RichText),
            ),
          )
          .map((w) => w.text.toPlainText())
          .join();
      expect(visible(), contains('Previous cell content'));
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(focused(tester).controller.document.toPlainText(), '\u200B\n');
      expect(key.currentState!.renderEditor.document.toPlainText(), '\u200B\n');
      expect(visible(), isNot(contains('Previous cell content')));
      await tester.pumpAndSettle();
      expect(visible(), isNot(contains('Previous cell content')));
      expect(tester.testTextInput.editingState!['text'], '\u200B\n');
      await input(tester, 'Destination cell');
      await cell(tester, 0, 0);
      expect(visible(), contains('Previous cell content'));
      expect(visible(), isNot(contains('Destination cell')));
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(visible(), contains('Destination cell'));
      expect(visible(), isNot(contains('Previous cell content')));
      expect(tester.testTextInput.isVisible, true);
    },
  );

  testWidgetsAtFixedTime(
    'cell Next and taps retain the live editor and visible Android keyboard',
    (tester) async {
      final table = NoteBlock(kind: BlockKind.table);
      await open(
        tester,
        Note(id: 'table-note', title: 'Continuous typing', blocks: [table]),
      );
      await cell(tester, 0, 0);
      await input(tester, 'First');
      final original = focused(tester);
      final key = original.config.editorKey;
      final focus = original.focusNode;
      tester.testTextInput.log.clear();
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(focused(tester).focusNode, same(focus));
      expect(focused(tester).config.editorKey, same(key));
      expect(tester.testTextInput.isVisible, true);
      expect(
        tester.testTextInput.log.where(
          (c) =>
              c.method == 'TextInput.hide' ||
              c.method == 'TextInput.clearClient',
        ),
        isEmpty,
      );
      await input(tester, 'Second');
      tester.testTextInput.log.clear();
      await cell(tester, 1, 0);
      expect(focused(tester).focusNode, same(focus));
      expect(tester.testTextInput.isVisible, true);
      expect(
        tester.testTextInput.log.where(
          (c) =>
              c.method == 'TextInput.hide' ||
              c.method == 'TextInput.clearClient',
        ),
        isEmpty,
      );
      await input(tester, 'Third');
      expect(data().rows[0][0].text, 'First');
      expect(data().rows[0][1].text, 'Second');
      expect(data().rows[1][0].text, 'Third');
      await tapPill(tester, 'Next cell');
      expect(tester.testTextInput.isVisible, true);
      tester.testTextInput.log.clear();
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(data().rowCount, 3);
      expect(tester.testTextInput.isVisible, true);
      expect(
        tester.testTextInput.log.where(
          (c) =>
              c.method == 'TextInput.hide' ||
              c.method == 'TextInput.clearClient',
        ),
        isEmpty,
      );
    },
  );

  testWidgetsAtFixedTime(
    'insert a table, type multiline rich cells, keyboard Next and link without splitting blocks',
    (tester) async {
      await open(
        tester,
        Note(id: 'table-note', title: 'Study plan', blocks: [NoteBlock()]),
      );
      await tapPill(tester, 'Table');
      expect(saved().blocks.length, 1);
      expect(data().rowCount, 2);
      expect(data().columnCount, 2);
      expect(find.byType(q.QuillEditor), findsNothing);
      await cell(tester, 0, 0);
      await input(tester, 'Subject');
      expect(data().rows[0][0].text, 'Subject');
      final c = focused(tester).controller;
      c.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 8),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      await tapPill(tester, 'Bold');
      expect(data().rows[0][0].delta.first['attributes']['bold'], true);
      expect(c.selection.isCollapsed, false);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await input(tester, 'Status');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await input(tester, 'Flutter\nWidgets & हिंदी');
      expect(data().rows[1][0].text, 'Flutter\nWidgets & हिंदी');
      expect(saved().blocks.length, 1);
      final linked = focused(tester).controller;
      linked.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 8),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      await tapPill(tester, 'Link');
      final address = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Website or email',
      );
      await tester.enterText(address, 'flutter.dev');
      await tester.tap(find.text('Save link'));
      await tester.pumpAndSettle();
      expect(
        data().rows[1][0].delta.first['attributes']['link'],
        'https://flutter.dev',
      );
      await tapPill(tester, 'Align cell center');
      expect(data().rows[1][0].alignment, 'center');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await input(tester, 'Done');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(data().rowCount, 3);
      expect(state(tester).row, 2);
      expect(state(tester).column, 0);
      expect(find.byType(q.QuillEditor), findsOneWidget);
      await tapPill(tester, 'Text');
      expect(saved().blocks.length, 2);
      expect(saved().blocks.last.kind, BlockKind.paragraph);
      expect(data().rows[1][0].text, contains('हिंदी'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'row column controls preserve cells, removal and formatting Undo, block copy paste between notes',
    (tester) async {
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Budget',
          blocks: [NoteBlock(kind: BlockKind.table, table: sampleTable())],
        ),
      );
      final original = data().toJson();
      await cell(tester, 1, 0);
      await tapPill(tester, 'Add row above');
      expect(data().rowCount, 3);
      expect(data().rows[2][0].text, startsWith('Coffee'));
      await tapPill(tester, 'Add column left');
      expect(data().columnCount, 3);
      expect(data().rows[2][1].text, startsWith('Coffee'));
      await tapPill(tester, 'Remove column');
      expect(data().columnCount, 2);
      await tapPill(tester, 'Remove row');
      expect(data().toJson(), original);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(data().rowCount, 3);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      expect(data().toJson(), original);
      await cell(tester, 1, 1);
      await tapPill(tester, 'Header row');
      expect(data().hasHeader, false);
      await tapPill(tester, 'Copy block');
      expect(container.read(blockClipboardProvider), isNotNull);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      final other = Note(id: 'other', title: 'Copied table');
      await container.read(notesProvider.notifier).put(other);
      await tester.pumpAndSettle();
      await tester.tap(find.text(other.title));
      await tester.pumpAndSettle();
      await tapPill(tester, 'Paste block');
      final pasted = container
          .read(notesProvider)
          .firstWhere((n) => n.id == other.id)
          .blocks
          .single;
      expect(pasted.kind, BlockKind.table);
      expect(pasted.table!.rows[1][0].text, startsWith('Coffee'));
      expect(pasted.table!.hasHeader, false);
      expect(pasted.id, isNot(saved().blocks.single.id));
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == other.id)
            .blocks
            .single
            .kind,
        BlockKind.paragraph,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'narrow large-text table scrolls independently and reveals low cells above keyboard',
    (tester) async {
      final table = NoteTable(
        rows: List.generate(
          12,
          (r) => List.generate(
            4,
            (c) => NoteTableCell(
              delta: [
                {'insert': 'Row $r cell $c\n'},
              ],
            ),
          ),
        ),
      );
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Long table',
          blocks: [NoteBlock(kind: BlockKind.table, table: table)],
        ),
        width: 320,
        scale: 1.5,
      );
      final before = tester.getRect(find.byType(FormattingToolbar));
      final scroll = state(tester).horizontalScroll;
      await tester.drag(
        find.byType(NoteTableView).first,
        const Offset(-180, 0),
      );
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(0));
      expect(tester.getRect(find.byType(FormattingToolbar)), before);
      state(tester).selectCell(10, 3);
      await tester.pumpAndSettle();
      for (final height in [120.0, 260.0, 340.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pumpAndSettle();
        visibleCaret(tester);
      }
      await input(tester, '\nMore lines\nLast line');
      visibleCaret(tester);
      expect(find.byType(q.QuillEditor), findsOneWidget);
      final c = focused(tester).controller;
      c.updateSelection(
        const TextSelection.collapsed(offset: 1),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      c.replaceText(0, 1, '', const TextSelection.collapsed(offset: 0));
      await tester.pumpAndSettle();
      expect(data().rowCount, 12);
      expect(saved().blocks.length, 1);
      final page = tester.state(find.byType(NoteEditor));
      expect(page.mounted, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'table focus hands off to prose and dismissing a cell range does not append a block',
    (tester) async {
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Focus and selection',
          blocks: [
            NoteBlock(kind: BlockKind.table, table: sampleTable()),
            NoteBlock.text('After the table'),
          ],
        ),
      );
      await cell(tester, 1, 0);
      final c = focused(tester).controller;
      c.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 7),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      final page = find.descendant(
        of: find.byType(NoteEditor),
        matching: find.byType(CustomScrollView),
      );
      await tester.tapAt(Offset(100, tester.getBottomLeft(page).dy - 110));
      await tester.pumpAndSettle();
      expect(saved().blocks.length, 2);
      expect(c.selection.isCollapsed, true);
      final prose = tester
          .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
          .last;
      prose.focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Bold');
      expect(
        tester
            .widget<FormattingToolbar>(find.byType(FormattingToolbar))
            .activeKind,
        BlockKind.paragraph,
      );
      expect(prose.focusNode.hasFocus, true);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'table holds copy left, reorder vertically and delete right with Undo preserving rich cells',
    (tester) async {
      final block = NoteBlock(kind: BlockKind.table, table: sampleTable());
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Move the whole table',
          blocks: [NoteBlock.text('Before'), block, NoteBlock.text('After')],
        ),
      );
      final source = find.byKey(ValueKey('block-surface-${block.id}'));
      var gesture = await tester.startGesture(tester.getCenter(source));
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveBy(const Offset(-90, 0));
      await tester.pump(const Duration(milliseconds: 120));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(container.read(blockClipboardProvider), isNotNull);
      expect(saved().blocks.length, 3);
      gesture = await tester.startGesture(tester.getCenter(source));
      await tester.pump(const Duration(milliseconds: 700));
      final after = saved().blocks.last;
      await gesture.moveTo(
        tester.getBottomLeft(
              find.byKey(ValueKey('block-surface-${after.id}')),
            ) +
            const Offset(90, 75),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(saved().blocks.last.id, block.id);
      gesture = await tester.startGesture(tester.getCenter(source));
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveBy(const Offset(90, 0));
      await tester.pump(const Duration(milliseconds: 120));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(saved().blocks.any((b) => b.id == block.id), false);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(data().toJson(), block.table!.toJson());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Android caret paints above inline code in a note and a table cell',
    (tester) async {
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Edit inline code',
          blocks: [
            NoteBlock.text('Print'),
            NoteBlock(kind: BlockKind.table, table: sampleTable()),
          ],
        ),
      );

      Future<void> expectVisibleCaret() async {
        final editor = focused(tester);
        editor.controller.formatText(0, 4, q.Attribute.inlineCode);
        editor.controller.updateSelection(
          const TextSelection.collapsed(offset: 2),
          q.ChangeSource.local,
        );
        await tester.pump();
        final rawFinder = find.byWidgetPredicate(
          (widget) =>
              widget is q.QuillRawEditor &&
              identical(widget.controller, editor.controller),
        );
        final raw = tester.widget<q.QuillRawEditor>(rawFinder);
        final colors = Theme.of(tester.element(rawFinder)).colorScheme;
        final render = editor.config.editorKey!.currentState!.renderEditor;
        final canvas = TestRecordingCanvas();
        final context = TestRecordingPaintingContext(canvas);
        render.paint(context, Offset.zero);
        context.dispose();

        int paintIndex(Symbol method, Color color) =>
            canvas.invocations.indexWhere((record) {
              final call = record.invocation;
              return call.memberName == method &&
                  (call.positionalArguments[1] as Paint).color.toARGB32() ==
                      color.toARGB32();
            });
        final chip = paintIndex(#drawRRect, colors.surfaceContainerLowest);
        final caret = paintIndex(#drawRect, raw.config.cursorStyle.color);
        expect(chip, isNonNegative);
        expect(caret, greaterThan(chip));
      }

      tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor).first)
          .focusNode
          .requestFocus();
      await tester.pump();
      await expectVisibleCaret();

      await cell(tester, 1, 0);
      await expectVisibleCaret();
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgetsAtFixedTime(
    'adding a table preserves filled code and slash table consumes only its command',
    (tester) async {
      final code = NoteBlock.text('final value = 42;', kind: BlockKind.code);
      await open(
        tester,
        Note(id: 'table-note', title: 'Compose blocks', blocks: [code]),
      );
      final codeEditor = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor),
      );
      codeEditor.focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Table');
      expect(saved().blocks.first.delta, code.delta);
      expect(saved().blocks.last.kind, BlockKind.table);
      await tapPill(tester, 'Text');
      await input(tester, '/table');
      await tapPill(tester, 'Table');
      expect(saved().blocks.length, 3);
      expect(saved().blocks.where((b) => b.kind == BlockKind.table).length, 2);
      expect(saved().preview, isNot(contains('/table')));
      expect(tester.takeException(), isNull);
    },
  );

  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'table editor card and history visuals ${light ? 'light' : 'dark'}',
      (tester) async {
        if (light) {
          await container.read(themeModeProvider.notifier).set(ThemeMode.light);
        }
        await open(
          tester,
          Note(
            id: 'table-note',
            title: 'A little structure',
            color: 'cyan',
            blocks: [
              NoteBlock.text('Compare ideas, keep the details together.'),
              NoteBlock(kind: BlockKind.table, table: sampleTable()),
              NoteBlock.text('A table that fits your notes.'),
            ],
          ),
        );
        await cell(tester, 1, 1);
        await tapPill(tester, 'Table tools');
        await expectLater(
          find.byKey(const ValueKey('table-capture')),
          matchesGoldenFile(
            'goldens/table-editor-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('table-capture')),
          matchesGoldenFile(
            'goldens/table-home-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThemeData(
                brightness: light ? Brightness.light : Brightness.dark,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: RevisionPreview(note: saved()),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NoteTableView), findsOneWidget);
        expect(find.byType(q.QuillEditor), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgetsAtFixedTime(
    'calculation panel applies live summaries, multiplication and one-step Undo',
    (tester) async {
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Live costs',
          blocks: [NoteBlock(kind: BlockKind.table, table: calculationTable())],
        ),
      );
      await cell(tester, 1, 0);
      await tapPill(tester, 'Table calculations');
      await tester.tap(find.byKey(const ValueKey('summary-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Average').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Multiply columns'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add Amount column'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('summary-2')));
      await tester.tap(find.byKey(const ValueKey('summary-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Total').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Apply calculations'));
      await tester.pumpAndSettle();
      expect(data().columnCount, 3);
      expect(data().summaryAt(2).result, '2501.3');
      expect(data().summaryAt(1).result, '625.3');
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(data().columnCount, 2);
      expect(data().calculations, isNull);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      await cell(tester, 1, 0);
      focused(tester).controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 2),
        q.ChangeSource.local,
      );
      await input(tester, '4');
      expect(data().summaryAt(2).result, '5002.3');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'Next skips computed body cells without hiding the keyboard or moving the caret to the start',
    (tester) async {
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Keep keyboard',
          blocks: [
            NoteBlock(
              kind: BlockKind.table,
              table: calculationTable().addProduct(0, 1),
            ),
          ],
        ),
      );
      await cell(tester, 1, 1);
      final originalController = focused(tester).controller;
      state(tester).nextCell();
      await tester.pumpAndSettle();
      expect(state(tester).row, 2);
      expect(state(tester).column, 0);
      expect(focused(tester).controller, same(originalController));
      expect(tester.testTextInput.isVisible, true);
      expect(
        focused(tester).controller.selection.extentOffset,
        focused(tester).controller.document.length - 1,
      );
      state(tester).nextCell(backwards: true);
      await tester.pumpAndSettle();
      expect(state(tester).row, 1);
      expect(state(tester).column, 1);
      expect(tester.testTextInput.isVisible, true);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'Cancel calculations preserves the table and selected cell contents',
    (tester) async {
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Cancel safely',
          blocks: [NoteBlock(kind: BlockKind.table, table: calculationTable())],
        ),
      );
      final before = data().toJson();
      await cell(tester, 1, 0);
      await tapPill(tester, 'Table calculations');
      await tester.tap(find.byKey(const ValueKey('summary-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Total').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(data().toJson(), before);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime('calculated table and panel ${mode.name}', (
      tester,
    ) async {
      await container.read(themeModeProvider.notifier).set(mode);
      final table = calculationTable()
          .addProduct(0, 1)
          .setSummary(2, ColumnSummary.total)
          .setSummary(1, ColumnSummary.average);
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Calculated costs',
          blocks: [NoteBlock(kind: BlockKind.table, table: table)],
        ),
        width: 360,
        scale: 1.15,
      );
      await expectLater(
        find.byKey(const ValueKey('table-capture')),
        matchesGoldenFile('goldens/table-calculation-${mode.name}.png'),
      );
      state(tester).horizontalScroll
          .jumpTo(state(tester).horizontalScroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('table-capture')),
        matchesGoldenFile('goldens/table-calculation-result-${mode.name}.png'),
      );
      state(tester).horizontalScroll.jumpTo(0);
      await tester.pumpAndSettle();
      await cell(tester, 1, 0);
      await tapPill(tester, 'Table calculations');
      await expectLater(
        find.byKey(const ValueKey('table-capture')),
        matchesGoldenFile('goldens/table-calculation-panel-${mode.name}.png'),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgetsAtFixedTime(
    'copy total copies only the result and Find reveals computed cells',
    (tester) async {
      final copied = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await open(
        tester,
        Note(
          id: 'table-note',
          title: 'Copy computed',
          blocks: [
            NoteBlock(
              kind: BlockKind.table,
              table: calculationTable()
                  .addProduct(0, 1)
                  .setSummary(2, ColumnSummary.total),
            ),
          ],
        ),
      );
      state(tester).horizontalScroll
          .jumpTo(state(tester).horizontalScroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy total column 3'));
      await tester.pump();
      expect(copied, ['2501.3']);
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find in note'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('find-in-note-input')),
        '2501',
      );
      await tester.pumpAndSettle();
      expect(find.text('1/1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
