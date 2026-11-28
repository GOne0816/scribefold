import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/features/sharing/data/share_inbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixed_time.dart';
import 'share_import_test.dart' show FakeShareInbox, receipt;
import 'ui_test.dart' show FailingMemoryStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late FakeShareInbox source;
  late FailingMemoryStore store;
  setUpAll(() async {
    for (final name in ['SpaceGrotesk', 'Roboto']) {
      await (FontLoader(name)..addFont(
            rootBundle.load(
              name == 'Roboto'
                  ? 'assets/fonts/Roboto-Regular.ttf'
                  : 'assets/fonts/SpaceGrotesk.ttf',
            ),
          ))
          .load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcomed': true});
    source = FakeShareInbox();
    store = FailingMemoryStore();
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        shareInboxProvider.overrideWithValue(source),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    await container.read(notesProvider.notifier).load();
  });
  tearDown(() => container.dispose());
  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('share-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgetsAtFixedTime(
    'cold share saves once and opens a normal editable note',
    (tester) async {
      source.send(
        receipt(text: 'https://example.com/ideas', subject: 'A useful read'),
      );
      await launch(tester);
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(source.items, isEmpty);
      expect(container.read(notesProvider).single.title, 'A useful read');
      expect((await store.read('guest')).pending, contains(receipt().noteId));
      await expectLater(
        find.byKey(const ValueKey('share-capture')),
        matchesGoldenFile('goldens/share-captured.png'),
      );
      source.changed?.call();
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor, skipOffstage: false), findsOneWidget);
      expect(container.read(notesProvider).length, 1);
    },
  );

  testWidgetsAtFixedTime(
    'warm share keeps the currently edited draft and opens above it',
    (tester) async {
      await container
          .read(notesProvider.notifier)
          .put(
            Note(
              title: 'My draft',
              blocks: [NoteBlock.text('Keep writing here.')],
            ),
          );
      await launch(tester);
      await tester.tap(find.text('My draft'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('note-title')),
        'My edited draft',
      );
      await tester.pumpAndSettle();
      source.send(
        receipt(
          text: 'A new thought from another app',
          subject: 'Shared thought',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor, skipOffstage: false), findsNWidgets(2));
      expect(container.read(notesProvider).length, 2);
      final title = tester.widget<TextField>(
        find.byKey(const ValueKey('note-title')),
      );
      expect(title.controller!.text, 'Shared thought');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('note-title')))
            .controller!
            .text,
        'My edited draft',
      );
      expect(
        container
            .read(notesProvider)
            .any(
              (n) =>
                  n.title == 'My edited draft' &&
                  n.blocks.single.text == 'Keep writing here.',
            ),
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'first-launch share waits for the local-only onboarding choice',
    (tester) async {
      await container.read(preferencesProvider).setBool('welcomed', false);
      source.send(receipt());
      await launch(tester);
      expect(find.byType(NoteEditor), findsNothing);
      expect(source.claims, 0);
      await tester.ensureVisible(find.text('Start on this device'));
      await tester.tap(find.text('Start on this device'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(container.read(notesProvider).single.preview, 'A shared thought');
      expect(source.items, isEmpty);
    },
  );

  testWidgetsAtFixedTime(
    'failed shared save offers Retry without discarding or duplicating content',
    (tester) async {
      store.failWrites = true;
      source.send(receipt());
      await launch(tester);
      expect(
        find.text('Shared text is waiting. Try saving it again.'),
        findsOneWidget,
      );
      expect(find.byType(NoteEditor), findsNothing);
      expect(source.acknowledged, 0);
      store.failWrites = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(container.read(notesProvider).length, 1);
      expect((await store.read('guest')).notes.length, 1);
      expect(source.items, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'clearing a shared note and leaving uses recoverable blank-note cleanup',
    (tester) async {
      source.send(receipt());
      await launch(tester);
      await tester.enterText(find.byKey(const ValueKey('note-title')), '');
      final editor = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor).first,
      );
      editor.controller.replaceText(
        1,
        editor.controller.document.length - 2,
        '',
        const TextSelection.collapsed(offset: 1),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.isDeleted, true);
      expect(container.read(notesProvider).single.isPurged, false);
      expect(tester.takeException(), isNull);
    },
  );
}
