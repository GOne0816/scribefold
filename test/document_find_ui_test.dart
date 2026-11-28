import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/notes/domain/document_find.dart';
import 'package:scribefold/features/notes/presentation/document_find_bar.dart';
import 'package:scribefold/features/notes/presentation/document_find_highlights.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/notes/presentation/table_block.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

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
          key: ValueKey('find-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Note options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find in note'));
    await tester.pumpAndSettle();
  }

  Future<void> query(WidgetTester tester, String text) async {
    await tester.enterText(
      find.byKey(const ValueKey('find-in-note-input')),
      text,
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
  }

  DocumentFindScope scope(WidgetTester tester) =>
      tester.widget<DocumentFindScope>(find.byType(DocumentFindScope));
  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Next match'));
    await tester.pumpAndSettle();
  }

  Note saved() => container.read(notesProvider).single;
  q.QuillEditor editorWith(WidgetTester tester, String text) => tester
      .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
      .firstWhere((e) => e.controller.document.toPlainText().contains(text));
  Rect caret(q.QuillEditor editor, int source) {
    final render = editor.config.editorKey!.currentState!.renderEditor;
    final local = render.getLocalRectForCaret(TextPosition(offset: source + 1));
    return Rect.fromPoints(
      render.localToGlobal(local.topLeft),
      render.localToGlobal(local.bottomRight),
    );
  }

  testWidgetsAtFixedTime(
    'find walks title, rich text, code, table cells and logins without saving or exposing passwords',
    (tester) async {
      final table = NoteBlock(
        kind: BlockKind.table,
        table: NoteTable(
          rows: [
            [
              NoteTableCell(
                delta: [
                  {'insert': 'Orbit table\n'},
                ],
              ),
              NoteTableCell(
                delta: [
                  {'insert': 'Other\n'},
                ],
              ),
            ],
          ],
        ),
      );
      final note = Note(
        title: 'Orbit notebook',
        color: 'cyan',
        blocks: [
          NoteBlock(
            delta: [
              {
                'insert': 'Or',
                'attributes': {'bold': true},
              },
              {'insert': 'bit and orbit.'},
              {'insert': '\n'},
            ],
          ),
          NoteBlock.text('Orbit();', kind: BlockKind.code),
          table,
          NoteBlock(
            kind: BlockKind.login,
            login: const LoginDetails(
              platform: 'Orbit platform',
              account: 'orbit@example.com',
              password: 'secret-only-value',
            ),
          ),
        ],
      );
      await open(tester, note);
      final before = jsonEncode(saved().toJson());
      await start(tester);
      expect(find.byType(FormattingToolbar), findsNothing);
      await query(tester, 'orbit');
      expect(find.text('1/7'), findsOneWidget);
      expect(scope(tester).current!.kind, FindFieldKind.title);
      for (var i = 1; i < 7; i++) {
        await next(tester);
        expect(find.text('${i + 1}/7'), findsOneWidget);
      }
      expect(scope(tester).current!.kind, FindFieldKind.login);
      await next(tester);
      expect(find.text('1/7'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous match'));
      await tester.pumpAndSettle();
      expect(find.text('7/7'), findsOneWidget);
      await query(tester, 'secret-only-value');
      expect(find.text('0/0'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Next match',
              ),
            )
            .onPressed,
        null,
      );
      await tester.tap(find.byTooltip('Clear find'));
      await tester.pumpAndSettle();
      expect(scope(tester).result!.matches, isEmpty);
      await tester.tap(find.byTooltip('Close find'));
      await tester.pumpAndSettle();
      expect(find.byType(FormattingToolbar), findsOneWidget);
      expect(jsonEncode(saved().toJson()), before);
      final undo = tester.widget<IconButton>(
        find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'Undo'),
      );
      expect(undo.onPressed, null);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'find reaches lazy blocks both ways and a match deep in a very long code block',
    (tester) async {
      final deep = '${List.filled(160, 'ordinary line').join('\n')}\nneedle';
      final note = Note(
        title: 'A long document',
        blocks: [
          NoteBlock.text('alpha'),
          for (var i = 1; i < 249; i++)
            NoteBlock.text(
              'Paragraph $i. ${List.filled(i % 4 + 1, 'Some details.').join(' ')}',
            ),
          NoteBlock.text(deep, kind: BlockKind.code),
        ],
      );
      await open(tester, note);
      final before = jsonEncode(saved().toJson());
      await start(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();
      await query(tester, 'needle');
      expect(find.text('1/1'), findsOneWidget);
      final target = editorWith(tester, 'needle');
      final rect = caret(target, deep.indexOf('needle'));
      expect(rect.top, greaterThan(56));
      expect(rect.bottom, lessThan(600));
      expect(find.byType(q.QuillEditor).evaluate().length, lessThan(30));
      await query(tester, 'alpha');
      expect(
        caret(editorWith(tester, 'alpha'), 0).top,
        inInclusiveRange(56, 580),
      );
      expect(jsonEncode(saved().toJson()), before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'table find reveals the matching column without opening a cell editor or losing search focus',
    (tester) async {
      final table = NoteTable(
        rows: List.generate(
          10,
          (r) => List.generate(
            5,
            (c) => NoteTableCell(
              delta: [
                {
                  'insert': r == 8 && c == 4
                      ? 'hidden target\n'
                      : 'Row $r col $c\n',
                },
              ],
            ),
          ),
        ),
      );
      await open(
        tester,
        Note(
          title: 'Wide table',
          blocks: [NoteBlock(kind: BlockKind.table, table: table)],
        ),
        width: 320,
        scale: 1.5,
      );
      await start(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      await query(tester, 'hidden target');
      final state = tester.state<TableBlockState>(find.byType(TableBlock));
      expect(state.horizontalScroll.offset, greaterThan(0));
      final rect = await state.revealFindCell(table.rows[8][4].id, 0, 13);
      expect(rect, isNotNull);
      expect(rect!.left, greaterThanOrEqualTo(24));
      expect(rect.right, lessThanOrEqualTo(296));
      expect(rect.top, greaterThan(56));
      expect(rect.bottom, lessThan(580));
      expect(find.byType(q.QuillEditor), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('find-in-note-input')))
            .focusNode!
            .hasFocus,
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Ctrl F, Escape and Back close search before leaving the note and do not add blank blocks',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Keyboard shortcuts',
          blocks: [NoteBlock.text('Some searchable text')],
        ),
      );
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      editor.focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(DocumentFindBar), findsOneWidget);
      await query(tester, 'searchable');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DocumentFindBar), findsNothing);
      expect(find.byType(NoteEditor), findsOneWidget);
      await start(tester);
      await query(tester, 'missing');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(find.byType(DocumentFindBar), findsNothing);
      expect(saved().blocks.length, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'rapid query and selection changes cancel old navigation and closing leaves note intact',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Safe find',
          blocks: [
            NoteBlock.text('orbit orbit'),
            for (var i = 0; i < 80; i++) NoteBlock.text('Some detail $i'),
            NoteBlock.text('distant needle'),
          ],
        ),
      );
      final before = jsonEncode(saved().toJson());
      await start(tester);
      await query(tester, 'orbit');
      await next(tester);
      expect(find.text('2/2'), findsOneWidget);
      final input = tester.widget<TextField>(
        find.byKey(const ValueKey('find-in-note-input')),
      );
      input.controller!.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 5,
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('2/2'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('find-in-note-input')),
        'distant',
      );
      await tester.pump(const Duration(milliseconds: 130));
      await tester.tap(find.byTooltip('Close find'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentFindBar), findsNothing);
      expect(jsonEncode(saved().toJson()), before);
      expect(tester.takeException(), isNull);
    },
  );

  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'find toolbar and rounded matches visual ${light ? 'light' : 'dark'}',
      (tester) async {
        if (light) {
          await container.read(themeModeProvider.notifier).set(ThemeMode.light);
        }
        await open(
          tester,
          Note(
            title: 'Space for ideas',
            color: 'violet',
            blocks: [
              NoteBlock.text('Capture an idea before it disappears.'),
              NoteBlock.text(
                'One idea can become something useful.',
                kind: BlockKind.quote,
              ),
              NoteBlock.text('final idea = sketch();', kind: BlockKind.code),
            ],
          ),
        );
        await start(tester);
        await query(tester, 'idea');
        await next(tester);
        await expectLater(
          find.byKey(const ValueKey('find-capture')),
          matchesGoldenFile(
            'goldens/find-note-${light ? 'light' : 'dark'}.png',
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
