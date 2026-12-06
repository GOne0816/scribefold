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
import 'package:scribefold/features/notes/domain/note_details.dart';
import 'package:scribefold/features/notes/domain/note_link.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/domain/note_template.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/notes/presentation/table_block.dart';
import 'package:scribefold/features/notes/presentation/note_link_dialog.dart';
import 'package:scribefold/features/notes/presentation/calculation_frame.dart';
import 'package:scribefold/features/notes/presentation/templates_sheet.dart';
import 'package:scribefold/features/notes/presentation/manage_labels_sheet.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

class TemplateMemoryStore extends MemoryLocalStore {
  final templates = <String, List<NoteTemplate>>{};
  @override
  Future<List<NoteTemplate>> readTemplates(String owner) async => [
    ...?templates[owner],
  ];
  @override
  Future<void> updateTemplates(
    String owner,
    void Function(List<NoteTemplate>) change,
  ) async {
    final items = [...?templates[owner]];
    change(items);
    templates[owner] = items;
  }
}

void main() {
  late ProviderContainer container;
  late TemplateMemoryStore store;
  late NotesController notes;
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
    store = TemplateMemoryStore();
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    notes = container.read(notesProvider.notifier);
    await notes.load();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });
  tearDown(() {
    container.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  Future<void> launch(
    WidgetTester tester, {
    double width = 420,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 920);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('tools-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, Note note) async {
    await notes.put(note);
    await launch(tester);
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  Future<void> library(WidgetTester tester, String option) async {
    await tester.tap(find.byTooltip('Library tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option));
    await tester.pumpAndSettle();
  }

  q.QuillEditor editor(WidgetTester tester) =>
      tester.widget<q.QuillEditor>(find.byType(q.QuillEditor).first);

  testWidgetsAtFixedTime(
    'calculation inserts without eating prose, updates live, copies result and exits with Enter',
    (tester) async {
      final note = Note(
        title: 'Arithmetic',
        blocks: [NoteBlock.text('Keep this paragraph')],
      );
      await open(tester, note);
      editor(tester).focusNode.requestFocus();
      await tester.pump();
      await tapPill(tester, 'Calculation');
      expect(notes.notes.single.blocks.first.text, 'Keep this paragraph');
      expect(notes.notes.single.blocks.last.kind, BlockKind.calculation);
      final calc = tester.widget<q.QuillEditor>(
        find.descendant(
          of: find.byType(CalculationFrame),
          matching: find.byType(q.QuillEditor),
        ),
      );
      const text = '(1250 + 350) × 2';
      calc.controller.replaceText(
        1,
        0,
        text,
        const TextSelection.collapsed(offset: text.length + 1),
      );
      await tester.pumpAndSettle();
      expect(find.text('3200'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CalculationFrame),
          matching: find.byIcon(Icons.content_copy_rounded),
        ),
        findsNothing,
      );
      await tester.tap(find.text('3200'));
      await tester.pump();
      expect(copied, ['3200']);
      calc.controller.replaceText(
        calc.controller.document.length - 1,
        0,
        '\n',
        null,
      );
      await tester.pumpAndSettle();
      expect(notes.notes.single.blocks.last.kind, BlockKind.paragraph);
      expect(notes.notes.single.blocks[1].text, text);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'calculation reflows without replacing its live editor, selection or keyboard',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Compact arithmetic',
          blocks: [NoteBlock.text('200 × 10%', kind: BlockKind.calculation)],
        ),
      );
      tester.view.physicalSize = const Size(320, 920);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      final input = editor(tester);
      input.focusNode.requestFocus();
      await tester.pumpAndSettle();
      final liveEditor = input.config.editorKey!.currentState;
      final compactHeight = tester
          .getSize(find.byType(CalculationFrame))
          .height;
      final hidden = tester.testTextInput.log
          .where((c) => c.method == 'TextInput.hide')
          .length;
      final clients = tester.testTextInput.log
          .where((c) => c.method == 'TextInput.setClient')
          .length;
      expect(find.text('Calculation'), findsOneWidget);
      expect(find.byTooltip('Calculation help'), findsOneWidget);
      expect(compactHeight, lessThan(120));
      const expression = '12345678901234567890 + 1';
      input.controller.replaceText(
        1,
        '200 × 10%'.length,
        expression,
        const TextSelection.collapsed(offset: expression.length + 1),
      );
      await tester.pumpAndSettle();
      expect(find.text('12345678901234567891'), findsOneWidget);
      expect(input.config.editorKey!.currentState, same(liveEditor));
      expect(input.focusNode.hasFocus, true);
      expect(input.controller.selection.extentOffset, expression.length + 1);
      expect(
        tester.testTextInput.log
            .where((c) => c.method == 'TextInput.hide')
            .length,
        hidden,
      );
      expect(
        tester.testTextInput.log
            .where((c) => c.method == 'TextInput.setClient')
            .length,
        clients,
      );
      expect(
        tester.getSize(find.byType(CalculationFrame)).height,
        greaterThan(compactHeight),
      );
      await tester.tap(find.text('12345678901234567891'));
      await tester.pump();
      expect(copied, ['12345678901234567891']);
      expect(input.focusNode.hasFocus, true);
      expect(input.controller.selection.extentOffset, expression.length + 1);
      input.controller.replaceText(
        1,
        expression.length,
        '2 / 0',
        const TextSelection.collapsed(offset: 6),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cannot divide by zero.'), findsOneWidget);
      expect(find.byTooltip('Copy result'), findsNothing);
      await tester.tap(find.text('Cannot divide by zero.'));
      expect(copied, ['12345678901234567891']);
      expect(input.config.editorKey!.currentState, same(liveEditor));
      input.controller.replaceText(
        1,
        5,
        '',
        const TextSelection.collapsed(offset: 1),
      );
      await tester.pumpAndSettle();
      expect(find.text('Calculate…'), findsOneWidget);
      expect(input.config.editorKey!.currentState, same(liveEditor));
      expect(input.focusNode.hasFocus, true);
      await tester.tap(find.byTooltip('Calculation help'));
      await tester.pumpAndSettle();
      expect(find.text('Quick calculation'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'links use the picker and open another note with Back returning to source',
    (tester) async {
      final target = Note(
        title: 'Destination',
        blocks: [NoteBlock.text('Destination body')],
      );
      await notes.put(target);
      final source = Note(
        title: 'Source',
        blocks: [NoteBlock.text('See this')],
      );
      await open(tester, source);
      final c = editor(tester).controller;
      editor(tester).focusNode.requestFocus();
      c.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 9),
        q.ChangeSource.local,
      );
      await tester.pump();
      await tapPill(tester, 'Link');
      expect(find.byType(NoteLinkDialog), findsOneWidget);
      await tester.tap(find.text('Link to a note'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Source'), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('tools-capture')),
        matchesGoldenFile('goldens/note-picker-dark.png'),
      );
      await tester.tap(find.text('Destination'));
      await tester.pumpAndSettle();
      expect(
        jsonEncode(notes.notes.firstWhere((n) => n.id == source.id).toJson()),
        contains('nexa://note/${target.id}'),
      );
      await tapPill(tester, 'Link');
      expect(find.byKey(const ValueKey('link-destination')), findsNothing);
      expect(find.text('Destination'), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('tools-capture')),
        matchesGoldenFile('goldens/note-link-edit-dark.png'),
      );
      await tester.enterText(
        find.byKey(const ValueKey('link-label')),
        'Open destination',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save link'));
      await tester.pumpAndSettle();
      await tapPill(tester, 'Finish editing');
      final marker = find.byWidgetPredicate(
        (w) =>
            w is GestureDetector &&
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('inline-open-'),
      );
      await tester.tap(marker.first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<NoteEditor>(find.byType(NoteEditor).last).noteId,
        target.id,
      );
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<NoteEditor>(find.byType(NoteEditor)).noteId,
        source.id,
      );
      await notes.trash(target);
      await tester.tap(marker.first);
      await tester.pumpAndSettle();
      expect(find.textContaining('unavailable or in Trash'), findsOneWidget);
      expect(find.byType(NoteEditor), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'note link words and table links open directly but a typing session keeps cell editing',
    (tester) async {
      final target = Note(
        title: 'One tap destination',
        blocks: [NoteBlock.text('Target body')],
      );
      await notes.put(target);
      final linked = NoteBlock(
        delta: [
          {
            'insert': 'Open destination',
            'attributes': {'link': noteDestination(target.id)},
          },
          {'insert': '\n'},
        ],
      );
      final table = NoteTable().setCell(0, 1, [
        {
          'insert': 'Table destination',
          'attributes': {'link': noteDestination(target.id)},
        },
        {'insert': '\n'},
      ]);
      final source = Note(
        title: 'Automatic navigation',
        blocks: [
          linked,
          NoteBlock(kind: BlockKind.table, table: table),
        ],
      );
      await open(tester, source);
      Future<void> tapTableLink() async {
        final words = find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              w.text.toPlainText().contains('Table destination'),
        );
        await tester.tapAt(
          tester.getTopLeft(words.first) + const Offset(10, 10),
        );
        await tester.pumpAndSettle();
      }

      await tapTableLink();
      expect(
        tester.widget<NoteEditor>(find.byType(NoteEditor).last).noteId,
        target.id,
      );
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      final tableState = tester.state<TableBlockState>(find.byType(TableBlock));
      tableState.selectCell(0, 0);
      await tester.pumpAndSettle();
      await tapTableLink();
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(tableState.selectedCellId, table.rows[0][1].id);
      expect(tableState.focus!.hasFocus, true);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final render = editor(tester)
          .config
          .editorKey!
          .currentState!
          .renderEditor;
      await tester.tapAt(
        render.localToGlobal(
          render.getLocalRectForCaret(const TextPosition(offset: 5)).center,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<NoteEditor>(find.byType(NoteEditor).last).noteId,
        target.id,
      );
      expect(
        // Navigation uses the existing save/updatedAt path; its content and
        // formatting must stay untouched by opening links or selecting cells.
        notes.notes
            .firstWhere((n) => n.id == source.id)
            .copyWith(updatedAt: source.updatedAt)
            .toJson(),
        source.toJson(),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'save note template, create a new note and keep source values independent',
    (tester) async {
      final source = Note(
        title: 'Reusable card',
        blocks: [
          NoteBlock(
            kind: BlockKind.details,
            details: NoteDetails(
              name: 'Bank card',
              rows: [DetailEntry(label: 'Reference', value: '001234')],
            ),
          ),
        ],
      );
      await open(tester, source);
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save as template'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Bank blueprint');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(store.templates.keys, contains('guest'));
      expect(store.templates['guest']!.single.name, 'Bank blueprint');
      expect(
        store
            .templates['guest']!
            .single
            .blocks
            .single
            .details!
            .rows
            .single
            .value,
        '',
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await library(tester, 'Templates');
      await tester.tap(find.text('Bank blueprint'));
      await tester.pumpAndSettle();
      final fresh = notes.notes.firstWhere((n) => n.id != source.id);
      expect(
        tester.widget<NoteEditor>(find.byType(NoteEditor)).noteId,
        fresh.id,
      );
      expect(fresh.blocks.single.details!.rows.single.value, '');
      expect(
        notes.notes
            .firstWhere((n) => n.id == source.id)
            .blocks
            .single
            .details!
            .rows
            .single
            .value,
        '001234',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'insert block template is one undo step and library can rename/delete',
    (tester) async {
      final template = NoteTemplate.capture(
        Note(blocks: [NoteBlock.text('Reusable quote', kind: BlockKind.quote)]),
        'Quote',
      );
      await store.updateTemplates('guest', (items) => items.add(template));
      await open(
        tester,
        Note(title: 'Draft', blocks: [NoteBlock.text('Existing text')]),
      );
      editor(tester).focusNode.requestFocus();
      await tester.pump();
      await tapPill(tester, 'Templates');
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quote'));
      await tester.pumpAndSettle();
      expect(notes.notes.single.blocks.length, 2);
      expect(notes.notes.single.blocks.last.kind, BlockKind.quote);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(notes.notes.single.blocks.single.text, 'Existing text');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await library(tester, 'Templates');
      await tester.tap(find.byTooltip('Template options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Updated template');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Updated template'), findsOneWidget);
      await tester.tap(find.byTooltip('Template options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(store.templates['guest'], isEmpty);
      expect(notes.notes.single.blocks.single.text, 'Existing text');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'label manager renames and deletes without deleting notes',
    (tester) async {
      await notes.put(
        Note(title: 'First', labels: ['Old'], blocks: [NoteBlock.text('Keep')]),
      );
      await notes.put(
        Note(
          title: 'Archived',
          isArchived: true,
          labels: ['Old'],
          blocks: [NoteBlock.text('Keep too')],
        ),
      );
      await launch(tester);
      await library(tester, 'Manage labels');
      await tester.tap(find.byTooltip('Label options for Old'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'New');
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await tester.pumpAndSettle();
      expect(notes.notes.every((n) => n.labels.contains('New')), true);
      await tester.tap(find.byTooltip('Label options for New'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(notes.notes.length, 2);
      expect(notes.notes.every((n) => !n.isDeleted && n.labels.isEmpty), true);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'saving a block blueprint preserves children and excludes unrelated note text',
    (tester) async {
      final source = Note(
        title: 'Only this group',
        blocks: [
          NoteBlock.text('Parent quote', kind: BlockKind.quote),
          NoteBlock.text('Child text', depth: 1),
          NoteBlock.text('Unrelated private paragraph'),
        ],
      );
      await open(tester, source);
      editor(tester).focusNode.requestFocus();
      await tester.pump();
      await tapPill(tester, 'Save block as template');
      await tester.enterText(find.byType(TextField).last, 'Group blueprint');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      final template = store.templates['guest']!.single;
      expect(template.blocks.map((b) => b.text), [
        'Parent quote',
        'Child text',
      ]);
      expect(template.blocks.map((b) => b.depth), [0, 1]);
      expect(template.title, '');
      expect(notes.notes.single.blocks.length, 3);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'account change closes the old template library without leaking templates',
    (tester) async {
      final template = NoteTemplate.capture(
        Note(blocks: [NoteBlock.text('Old account')]),
        'Old blueprint',
      );
      await store.updateTemplates('guest', (items) => items.add(template));
      await launch(tester);
      await library(tester, 'Templates');
      expect(find.text('Old blueprint'), findsOneWidget);
      await notes.load('different-owner');
      await tester.pumpAndSettle();
      expect(find.text('Old blueprint'), findsNothing);
      expect(find.byType(TemplatesSheet), findsNothing);
      expect(await store.readTemplates('different-owner'), isEmpty);
      expect((await store.readTemplates('guest')).single.name, 'Old blueprint');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'library search stays above keyboard on a small phone with large text',
    (tester) async {
      await notes.put(
        Note(
          title: 'Small phone',
          labels: ['Work'],
          blocks: [NoteBlock.text('Body')],
        ),
      );
      await launch(tester, width: 320, scale: 1.3);
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      await library(tester, 'Manage labels');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final input = find.descendant(
        of: find.byType(ManageLabelsSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(input, 'Work');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(input).bottom, lessThanOrEqualTo(360));
      expect(find.byTooltip('Label options for Work'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'slash template insertion consumes the command and Undo restores it',
    (tester) async {
      final template = NoteTemplate.capture(
        Note(blocks: [NoteBlock.text('Reusable quote', kind: BlockKind.quote)]),
        'Quote',
      );
      await store.updateTemplates('guest', (items) => items.add(template));
      await open(tester, Note(title: 'Slash insertion', blocks: [NoteBlock()]));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      final e = editor(tester);
      e.focusNode.requestFocus();
      e.controller.replaceText(
        1,
        0,
        '/templates',
        const TextSelection.collapsed(offset: 11),
      );
      await tester.pumpAndSettle();
      await tapPill(tester, 'Templates');
      await tester.tap(find.text('Quote'));
      await tester.pumpAndSettle();
      expect(notes.notes.single.blocks.single.text, 'Reusable quote');
      expect(notes.notes.single.blocks.single.kind, BlockKind.quote);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(notes.notes.single.blocks.single.text, '/templates');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime(
      'calculation headers and results fit at large text ${mode.name}',
      (tester) async {
        await container.read(themeModeProvider.notifier).set(mode);
        final note = Note(
          title: 'Quick math',
          blocks: [
            NoteBlock(kind: BlockKind.calculation),
            NoteBlock.text('2 / 0', kind: BlockKind.calculation),
            NoteBlock.text(
              '12345678901234567890 × 12345678901234567890',
              kind: BlockKind.calculation,
            ),
            NoteBlock.text('200 × 10%', kind: BlockKind.calculation),
          ],
        );
        await notes.put(note);
        await launch(tester, width: 320, scale: 1.3);
        await tester.tap(find.text(note.title));
        await tester.pumpAndSettle();
        expect(find.text('Calculate…'), findsOneWidget);
        expect(find.text('Cannot divide by zero.'), findsOneWidget);
        expect(find.text('20'), findsOneWidget);
        expect(find.text('Calculation'), findsNWidgets(4));
        expect(find.byTooltip('Calculation help'), findsNWidgets(4));
        for (final frame in find.byType(CalculationFrame).evaluate()) {
          final card = find.byWidget(frame.widget);
          final heading = find.descendant(
            of: card,
            matching: find.text('Calculation'),
          );
          final editor = find.descendant(
            of: card,
            matching: find.byType(q.QuillEditor),
          );
          expect(
            tester.getBottomLeft(heading).dy,
            lessThan(tester.getTopLeft(editor).dy),
          );
          final result = find.descendant(
            of: card,
            matching: find.byKey(const ValueKey('calculation-result')),
          );
          if (result.evaluate().isEmpty) continue;
          final panel = tester.getRect(find.byWidget(frame.widget));
          final text = tester.getRect(result);
          expect(text.left, greaterThanOrEqualTo(panel.left));
          expect(text.right, lessThanOrEqualTo(panel.right));
          expect(text.bottom, lessThanOrEqualTo(panel.bottom));
        }
        await expectLater(
          find.byKey(const ValueKey('tools-capture')),
          matchesGoldenFile('goldens/calculation-compact-${mode.name}.png'),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgetsAtFixedTime(
      'new tools remain readable in ${mode.name} theme at narrow width',
      (tester) async {
        await container.read(themeModeProvider.notifier).set(mode);
        final template = NoteTemplate.capture(
          Note(blocks: [NoteBlock.text('Weekly plan')]),
          'Weekly plan',
        );
        await store.updateTemplates(
          'guest',
          (items) => items.addAll([
            template,
            NoteTemplate.capture(
              Note(blocks: [NoteBlock.text('Reading log')]),
              'Reading log',
            ),
            NoteTemplate.capture(
              Note(blocks: [NoteBlock.text('Project checklist')]),
              'Project checklist',
            ),
          ]),
        );
        final note = Note(
          title: 'Quick calculations',
          labels: ['Work'],
          blocks: [
            NoteBlock.text('(1250 + 350) × 2', kind: BlockKind.calculation),
            NoteBlock.text('200 × 10%', kind: BlockKind.calculation),
          ],
        );
        await notes.put(note);
        await launch(tester, width: 360, scale: 1.15);
        await tester.tap(find.text(note.title));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('tools-capture')),
          matchesGoldenFile('goldens/calculation-${mode.name}.png'),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await notes.put(
          note.copyWith(labels: ['Work', 'Ideas', 'Long-term planning']),
          markEdited: false,
        );
        await tester.pumpAndSettle();
        Rect item(String title) =>
            tester.getRect(find.widgetWithText(ListTile, title));
        void expectGrid(String first, String second, String third) {
          final left = item(first), right = item(second), next = item(third);
          expect(left.top, right.top);
          expect(left.right, lessThan(right.left));
          expect(next.left, left.left);
          expect(next.top, greaterThan(left.bottom));
        }

        await library(tester, 'Templates');
        expectGrid('Weekly plan', 'Reading log', 'Project checklist');
        await expectLater(
          find.byKey(const ValueKey('tools-capture')),
          matchesGoldenFile('goldens/templates-${mode.name}.png'),
        );
        await tester.tap(find.byTooltip('Close templates'));
        await tester.pumpAndSettle();
        await library(tester, 'Manage labels');
        expectGrid('Ideas', 'Long-term planning', 'Work');
        final search = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.hintText == 'Find a label',
        );
        await expectLater(
          find.byKey(const ValueKey('tools-capture')),
          matchesGoldenFile('goldens/manage-labels-${mode.name}.png'),
        );
        await tester.enterText(search, 'planning');
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(ListTile, 'Long-term planning'),
          findsOneWidget,
        );
        expect(find.widgetWithText(ListTile, 'Ideas'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
