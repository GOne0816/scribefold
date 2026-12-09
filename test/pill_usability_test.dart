import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  setUpAll(() async {
    for (final family in ['SpaceGrotesk', 'JetBrainsMono', 'MaterialIcons']) {
      await (FontLoader(family)..addFont(
            rootBundle.load(
              family == 'MaterialIcons'
                  ? 'fonts/MaterialIcons-Regular.otf'
                  : 'assets/fonts/$family.ttf',
            ),
          ))
          .load();
    }
    final body = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      body.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await body.load();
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
    WidgetTester t, {
    double width = 420,
    bool light = false,
  }) async {
    t.view.physicalSize = Size(width, 920);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetViewInsets);
    final block = NoteBlock(kind: BlockKind.table);
    await container
        .read(notesProvider.notifier)
        .put(
          Note(
            id: 'pill-note',
            title: 'Tools within reach',
            blocks: [
              NoteBlock.text('Keep the tools familiar while you write.'),
              block.copyWith(
                table: block.table!
                    .setCell(0, 0, [
                      {'insert': 'First cell\n'},
                    ])
                    .setCell(0, 1, [
                      {'insert': 'Second cell\n'},
                    ]),
              ),
            ],
          ),
        );
    if (light) {
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
    }
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('pill-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Tools within reach'));
    await t.pumpAndSettle();
  }

  q.QuillEditor focused(WidgetTester t) => t
      .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
      .singleWhere((e) => e.focusNode.hasFocus);
  q.QuillEditor text(WidgetTester t) => t
      .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
      .firstWhere(
        (e) => e.controller.document.toPlainText().contains('Keep the tools'),
      );
  Future<void> selectCell(WidgetTester t) async {
    final data = container.read(notesProvider).single.blocks.last.table!;
    await t.tap(find.byKey(ValueKey('table-cell-${data.rows[0][0].id}')));
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
  }

  int hides(WidgetTester t) =>
      t.testTextInput.log.where((c) => c.method == 'TextInput.hide').length;

  testWidgetsAtFixedTime(
    'writing tools stay visible when table tools appear for a cell',
    (t) async {
      await open(t, width: 360);
      text(t).focusNode.requestFocus();
      await t.pumpAndSettle();
      final names = ['Add content to note'];
      void expectWritingTools() {
        for (final name in names) {
          final button = find.byTooltip(name);
          expect(button.hitTestable(), findsOneWidget, reason: name);
          expect(t.getSize(button).width, greaterThanOrEqualTo(48));
        }
        expect(find.byTooltip('Block actions'), findsNothing);
      }

      expectWritingTools();
      await selectCell(t);
      expectWritingTools();
      expect(find.byTooltip('Table tools').hitTestable(), findsOneWidget);
      text(t).focusNode.requestFocus();
      await t.pumpAndSettle();
      expect(find.byTooltip('Table tools'), findsNothing);
      expectWritingTools();
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'block groups fit two rows above the keyboard on a narrow display',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await open(t, width: 320);
      text(t).focusNode.requestFocus();
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await t.pumpAndSettle();
      final current = focused(t);
      final before = hides(t);
      await tapPill(t, 'Add content to note');

      for (final group in {
        'Writing': [
          'Text',
          'Quote',
          'Callout',
          'Heading 1',
          'Heading 2',
          'Heading 3',
        ],
        'Layout': [
          'Bullet list',
          'Numbered list',
          'Checklist',
          'Divider',
          'Code block',
          'Details',
        ],
        'Insert': [
          'Table',
          'Calendar',
          'Image',
          'Calculation',
          'Login details',
          'Templates',
        ],
      }.entries) {
        await t.tap(find.text(group.key));
        await t.pumpAndSettle();
        final rows = <double>{};
        for (final label in group.value) {
          final tool = find.byTooltip(label);
          expect(tool.hitTestable(), findsOneWidget, reason: label);
          final rect = t.getRect(tool);
          expect(rect.bottom, lessThanOrEqualTo(620));
          expect(rect.height, greaterThanOrEqualTo(48));
          rows.add(rect.top);
        }
        expect(rows.length, 2, reason: group.key);
        expect(focused(t).controller, same(current.controller));
      }
      expect(hides(t), before);
      await expectLater(
        find.byType(FormattingToolbar),
        matchesGoldenFile('goldens/block-picker-compact.png'),
      );
      await tapPill(t, 'Back to tools');
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Format and More commands fit two rows without losing keyboard focus',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await open(t, width: 320);
      text(t).focusNode.requestFocus();
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await t.pumpAndSettle();
      final current = focused(t);
      final hidden = hides(t);

      for (final entry in {
        'Text formatting': [
          'Bold',
          'Italic',
          'Underline',
          'Strike',
          'Highlight',
          'Inline code',
          'Link',
        ],
        'Block actions': [
          'Move block up',
          'Move block down',
          'Nesting and spacing',
          'Split block at cursor',
          'Merge blocks',
          'Copy and paste',
        ],
      }.entries) {
        await tapPill(t, entry.key);
        final rows = <double>{};
        for (final label in entry.value) {
          final tool = find.byTooltip(label);
          expect(tool.hitTestable(), findsOneWidget, reason: label);
          final rect = t.getRect(tool);
          expect(rect.bottom, lessThanOrEqualTo(620));
          expect(rect.height, greaterThanOrEqualTo(48));
          rows.add(rect.top);
        }
        expect(rows.length, 2);
        expect(focused(t).controller, same(current.controller));
        final menuName = entry.key == 'Text formatting' ? 'format' : 'more';
        await expectLater(
          find.byType(FormattingToolbar),
          matchesGoldenFile('goldens/editor-$menuName-compact.png'),
        );
        await tapPill(t, 'Back to tools');
      }
      expect(hides(t), hidden);
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'nested picker tools return to their previous panel and shrink into Insert on close',
    (t) async {
      await open(t, width: 320);
      text(t).focusNode.requestFocus();
      await t.pumpAndSettle();
      final surface = find.byKey(const ValueKey('insert-action-surface'));
      final original = t.getRect(surface);

      await tapPill(t, 'Add content to note');
      await t.tap(find.text('Layout'));
      await t.pumpAndSettle();
      await tapPill(t, 'Block actions');
      await tapPill(t, 'Text formatting');
      expect(find.byTooltip('Bold'), findsOneWidget);

      await tapPill(t, 'Back to tools');
      expect(find.text('Block actions'), findsOneWidget);
      await tapPill(t, 'Back to tools');
      expect(find.byTooltip('Bullet list'), findsOneWidget);
      await tapPill(t, 'Back to tools');
      expect(t.getRect(surface), original);

      for (final format in [false, true]) {
        await tapPill(t, 'Add content to note');
        await tapPill(t, 'Block actions');
        if (format) await tapPill(t, 'Text formatting');
        final expanded = t.getRect(surface);
        await t.tap(find.byTooltip('Close tools'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 45));
        final closing = t.getRect(surface);
        expect(closing.width, lessThan(expanded.width));
        expect(closing.width, greaterThan(original.width));
        expect(closing.bottomRight, original.bottomRight);
        await t.pumpAndSettle();
        expect(t.getRect(surface), original);
      }
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'table groups retain selection and keyboard and return to their own parent',
    (t) async {
      await open(t);
      await selectCell(t);
      final current = focused(t);
      final selection = current.controller.selection;
      final before = hides(t);
      await tapPill(t, 'Table tools');
      expect(find.byTooltip('Remove row'), findsNothing);
      expect(find.byTooltip('Align cell center'), findsNothing);
      await tapPill(t, 'Cell alignment');
      expect(focused(t).controller, same(current.controller));
      expect(focused(t).controller.selection, selection);
      await tapPill(t, 'Align cell center');
      expect(
        container
            .read(notesProvider)
            .single
            .blocks
            .last
            .table!
            .rows[0][0]
            .alignment,
        'center',
      );
      await tapPill(t, 'Back to tools');
      expect(find.byTooltip('Next cell'), findsOneWidget);
      await tapPill(t, 'Table structure');
      expect(find.byTooltip('Remove row'), findsOneWidget);
      await tapPill(t, 'Back to tools');
      await tapPill(t, 'Next cell');
      expect(
        focused(t).controller.document.toPlainText(),
        contains('Second cell'),
      );
      expect(
        focused(t).controller.selection.extentOffset,
        focused(t).controller.document.length - 1,
      );
      expect(hides(t), before);
      expect(t.testTextInput.isVisible, true);
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'narrow icon rails expose every group while fixed controls stay reachable',
    (t) async {
      await open(t, width: 320);
      await selectCell(t);
      final plus = t.getRect(find.byTooltip('Add content to note'));
      final context = t.getRect(find.byTooltip('Table tools'));
      for (final dx in [-600.0, 600.0]) {
        await t.drag(find.byKey(const ValueKey('pill-root')), Offset(dx, 0));
        await t.pumpAndSettle();
        expect(t.getRect(find.byTooltip('Add content to note')), plus);
        expect(t.getRect(find.byTooltip('Table tools')), context);
        expect(find.byTooltip('Table tools').hitTestable(), findsOneWidget);
      }
      await tapPill(t, 'Table structure');
      final back = t.getRect(find.byTooltip('Back to tools'));
      await t.ensureVisible(find.byTooltip('Remove column'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Remove column').hitTestable(), findsOneWidget);
      expect(t.getRect(find.byTooltip('Back to tools')), back);
      expect(
        find.descendant(
          of: find.byType(FormattingToolbar),
          matching: find.byType(Text),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(FormattingToolbar),
          matching: find.byType(Scrollbar),
        ),
        findsNothing,
      );
      await tapPill(t, 'Back to tools');
      await tapPill(t, 'Back to tools');
      await tapPill(t, 'Divider');
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'minimum table dimensions explain unavailable removal without changing content',
    (t) async {
      await open(t);
      await selectCell(t);
      await tapPill(t, 'Remove row');
      await tapPill(t, 'Remove column');
      final before = container.read(notesProvider).single.toJson();
      expect(
        container.read(notesProvider).single.blocks.last.table!.rowCount,
        1,
      );
      expect(
        container.read(notesProvider).single.blocks.last.table!.columnCount,
        1,
      );
      await t.tap(find.byTooltip('Remove row'));
      await t.pump(const Duration(milliseconds: 200));
      expect(
        find.text('Remove row: A table must keep at least one row.'),
        findsOneWidget,
      );
      expect(container.read(notesProvider).single.toJson(), before);
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'changing away from a table closes its nested tools safely',
    (t) async {
      await open(t);
      await selectCell(t);
      await tapPill(t, 'Cell alignment');
      text(t).focusNode.requestFocus();
      await t.pumpAndSettle();
      expect(find.byTooltip('Add content to note'), findsOneWidget);
      expect(find.byTooltip('Align cell left'), findsNothing);
      await tapPill(t, 'Bold');
      expect(
        focused(t).controller.document.toPlainText(),
        contains('Keep the tools'),
      );
      expect(t.takeException(), isNull);
    },
  );

  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'pill root and grouped table tools ${light ? 'light' : 'dark'}',
      (t) async {
        await open(t, light: light);
        await selectCell(t);
        await expectLater(
          find.byKey(const ValueKey('pill-capture')),
          matchesGoldenFile(
            'goldens/pill-table-root-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tapPill(t, 'Table structure');
        await expectLater(
          find.byKey(const ValueKey('pill-capture')),
          matchesGoldenFile(
            'goldens/pill-table-structure-${light ? 'light' : 'dark'}.png',
          ),
        );
      },
    );
  }
}
