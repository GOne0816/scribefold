import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  testWidgets('import system clipboard into an empty note and Undo', (
    tester,
  ) async {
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
    final controller = container.read(notesProvider.notifier);
    await controller.load();
    await controller.put(Note(title: 'Import here'));
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? {'text': '## Plan\n\n- [x] Check'}
          : null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const NexaApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import here'));
    await tester.pumpAndSettle();
    for (final label in [
      'Block actions',
      'Copy and paste',
      'Paste formatted text',
    ]) {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
    }
    final blocks = container.read(notesProvider).single.blocks;
    expect(blocks.map((b) => b.kind), [
      BlockKind.heading2,
      BlockKind.checklist,
    ]);
    expect(blocks.last.checked, isTrue);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(container.read(notesProvider).single.blocks.single.text, isEmpty);
  });
}
