import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  for (final kind in [
    BlockKind.paragraph,
    BlockKind.quote,
    BlockKind.callout,
    BlockKind.code,
  ]) {
    for (final direction in [
      'previous',
      'next',
      if (kind == BlockKind.paragraph) 'range',
    ]) {
      final previous = direction == 'previous';
      final range = direction == 'range';
      testWidgets('$kind merge $direction autosaves and is one Undo', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(420, 920);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'welcomed': true});
        final store = MemoryLocalStore();
        final container = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            preferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
        );
        addTearDown(container.dispose);
        final controller = container.read(notesProvider.notifier);
        await controller.load();
        final upper = NoteBlock(
          kind: kind,
          delta: [
            {
              'insert': 'Alpha 😀',
              'attributes': {'bold': true},
            },
            {'insert': '\n'},
          ],
        );
        final lower = NoteBlock(
          kind: kind,
          gapAfter: 24,
          delta: [
            {
              'insert': 'Beta',
              'attributes': {'italic': true},
            },
            {'insert': '\n'},
          ],
        );
        final third = NoteBlock.text('Gamma', gapAfter: 24);
        final original = [upper, lower, if (range) third];
        final expectedText = range ? 'Alpha 😀\nBeta\nGamma' : 'Alpha 😀\nBeta';
        final note = Note(title: 'Merge example', blocks: original);
        await controller.put(note);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const NexaApp(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(note.title));
        await tester.pumpAndSettle();
        final editors = tester
            .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
            .toList();
        final editor = editors[previous ? 1 : 0];
        editor.focusNode.requestFocus();
        editor.controller.updateSelection(
          const TextSelection(baseOffset: 1, extentOffset: 3),
          q.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Block actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Merge blocks'));
        await tester.pumpAndSettle();

        final unavailable = previous ? 'next' : 'previous';
        expect(
          tester
              .widget<TextButton>(
                find.descendant(
                  of: find.byTooltip('Merge with $unavailable block'),
                  matching: find.byType(TextButton),
                ),
              )
              .onPressed,
          isNull,
        );
        if (range) {
          await tester.tap(find.byTooltip('Merge through block'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('3 blocks'));
        } else {
          await tester.tap(find.byTooltip('Merge with $direction block'));
        }
        await tester.pumpAndSettle();
        Note saved() => container.read(notesProvider).single;
        final merged = saved().blocks.single;
        expect(merged.id, upper.id);
        expect(merged.kind, kind);
        expect(merged.copyText, expectedText);
        expect(merged.gapAfter, 24);
        expect(merged.delta.first['attributes'], {'bold': true});
        expect(
          merged.delta.any((op) => op['attributes']?['italic'] == true),
          isTrue,
        );
        expect(
          tester
              .widget<q.QuillEditor>(find.byType(q.QuillEditor))
              .controller
              .selection
              .isCollapsed,
          isTrue,
        );
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(saved().blocks.map((b) => b.toJson()).toList(), [
          upper.toJson(),
          lower.toJson(),
          if (range) third.toJson(),
        ]);
        await tester.tap(find.byTooltip('Redo'));
        await tester.pumpAndSettle();
        expect(saved().blocks.single.copyText, expectedText);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(note.title));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<q.QuillEditor>(find.byType(q.QuillEditor))
              .controller
              .document
              .toPlainText(),
          contains(expectedText),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
