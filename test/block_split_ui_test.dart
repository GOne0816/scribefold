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

import 'fixed_time.dart';

void main() {
  for (final kind in [
    BlockKind.paragraph,
    BlockKind.quote,
    BlockKind.callout,
    BlockKind.code,
  ]) {
    testWidgets(
      '$kind splits at caret, keeps formatting, saves and restores in one Undo',
      (tester) async {
        tester.view.physicalSize = const Size(420, 920);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({'welcomed': true});
        final container = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(MemoryLocalStore()),
            preferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
        );
        addTearDown(container.dispose);
        final notes = container.read(notesProvider.notifier);
        await notes.load();
        final source = NoteBlock(
          kind: kind,
          gapAfter: 24,
          delta: [
            {
              'insert': 'Alpha 😀',
              'attributes': {'bold': true},
            },
            {
              'insert': 'Beta',
              'attributes': {'italic': true},
            },
            {'insert': '\n'},
          ],
        );
        final note = Note(title: 'Split example', blocks: [source]);
        await notes.put(note);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const NexaApp(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(note.title));
        await tester.pumpAndSettle();
        final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
        editor.focusNode.requestFocus();
        editor.controller.updateSelection(
          const TextSelection(baseOffset: 1, extentOffset: 4),
          q.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Split block at cursor'), findsNothing);
        editor.controller.updateSelection(
          const TextSelection.collapsed(offset: 1),
          q.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await tapPill(tester, 'Block actions');
        void disabled() => expect(
          tester
              .widget<TextButton>(
                find.descendant(
                  of: find.byTooltip('Split block at cursor'),
                  matching: find.byType(TextButton),
                ),
              )
              .onPressed,
          isNull,
        );
        for (final edge in [1, editor.controller.document.length - 1]) {
          editor.controller.updateSelection(
            TextSelection.collapsed(offset: edge),
            q.ChangeSource.local,
          );
          await tester.pumpAndSettle();
          disabled(); // Don't create accidental empty blocks at either end.
        }
        editor.controller.updateSelection(
          const TextSelection.collapsed(offset: 9),
          q.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byTooltip('Split block at cursor'));
        await tester.tap(find.byTooltip('Split block at cursor'));
        await tester.pumpAndSettle();
        Note saved() => container.read(notesProvider).single;
        expect(saved().blocks.map((b) => b.copyText), ['Alpha 😀', 'Beta']);
        expect(saved().blocks.map((b) => b.kind), [kind, kind]);
        expect(saved().blocks.first.delta.first['attributes'], {'bold': true});
        expect(saved().blocks.last.delta.first['attributes'], {'italic': true});
        final secondId = saved().blocks.last.id;
        final tail = tester
            .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
            .last;
        expect(tail.focusNode.hasFocus, true);
        expect(
          tail.controller.selection,
          const TextSelection.collapsed(offset: 1),
        );
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(saved().blocks.single.toJson(), source.toJson());
        await tester.tap(find.byTooltip('Redo'));
        await tester.pumpAndSettle();
        expect(saved().blocks.last.id, secondId);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(note.title));
        await tester.pumpAndSettle();
        expect(
          tester.widgetList<q.QuillEditor>(find.byType(q.QuillEditor)).length,
          2,
        );
        expect(saved().blocks.map((b) => b.copyText), ['Alpha 😀', 'Beta']);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
