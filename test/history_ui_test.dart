import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/history/data/version_remote_store.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';
import 'package:scribefold/features/history/presentation/history_sheet.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show FailingMemoryStore;

class HistorySource implements VersionRemoteStore {
  final streams = <StreamController<VersionSnapshot>>[];
  @override
  Stream<VersionSnapshot> watchVersions(String id) {
    final stream = StreamController<VersionSnapshot>.broadcast();
    streams.add(stream);
    return stream.stream;
  }

  @override
  Future<bool> uploadVersion(NoteRevision revision) async => true;
  @override
  Future<void> purgeVersions(String noteId) async {}
  Future<void> close() async {
    for (final stream in streams) {
      await stream.close();
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late FailingMemoryStore store;
  late NotesController notes;
  HistorySource? source;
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
    final font = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await font.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcomed': true});
    store = FailingMemoryStore();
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
  });
  tearDown(() async {
    await source?.close();
    source = null;
    container.dispose();
  });
  Future<void> seed() async {
    final old = Note(
      id: 'note',
      title: 'Earlier draft',
      labels: ['ideas'],
      blocks: [
        NoteBlock(
          kind: BlockKind.heading2,
          delta: [
            {'insert': 'Make room for ideas\n'},
          ],
        ),
        NoteBlock(
          delta: [
            {
              'insert': 'Keep it simple. ',
              'attributes': {'bold': true},
            },
            {'insert': 'One thought at a time.\n'},
          ],
        ),
        NoteBlock.text('A small step', kind: BlockKind.numbered),
        NoteBlock.text('Nested detail', kind: BlockKind.bullet, depth: 1),
        NoteBlock.text('The quiet matters.', kind: BlockKind.quote),
        NoteBlock.text('final idea = "begin";', kind: BlockKind.code),
      ],
    );
    await notes.put(old);
    notes.beginEditing(old.id);
    await notes.put(
      old.copyWith(
        title: 'Current draft',
        blocks: [NoteBlock.text('Today’s writing stays safe, too.')],
      ),
    );
  }

  Future<void> launch(
    WidgetTester tester, {
    bool light = false,
    Size size = const Size(420, 920),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (light) {
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: const RepaintBoundary(
            key: ValueKey('history-capture'),
            child: NexaApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Current draft'));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {bool settle = true}) async {
    await tester.tap(find.byTooltip('Note options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version history'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'history preview and Restore preserve the current draft; Undo still works ${light ? 'light' : 'dark'}',
      (tester) async {
        await seed();
        await launch(tester, light: light);
        await open(tester);
        await expectLater(
          find.byKey(const ValueKey('history-capture')),
          matchesGoldenFile('goldens/history-${light ? 'light' : 'dark'}.png'),
        );
        await tester.tap(find.text('Earlier draft'));
        await tester.pumpAndSettle();
        expect(find.byType(RevisionPreview), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(RevisionPreview),
            matching: find.byType(q.QuillEditor),
          ),
          findsNothing,
        );
        await expectLater(
          find.byKey(const ValueKey('history-capture')),
          matchesGoldenFile(
            'goldens/history-preview-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.text('Restore this version'));
        await tester.pumpAndSettle();
        expect(find.byType(HistorySheet), findsNothing);
        expect(notes.notes.single.title, 'Earlier draft');
        expect(
          notes.history
              .versions('note')
              .any((r) => r.reason == RevisionReason.beforeRestore),
          true,
        );
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(notes.notes.single.title, 'Current draft');
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgetsAtFixedTime(
    'cloud loading, cached history, error and Retry keep local versions available',
    (tester) async {
      await notes.load('alice');
      await seed();
      await launch(tester);
      source = HistorySource();
      notes.historyRemote = source;
      await open(tester, settle: false);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      final version = notes.history.versions('note').single;
      source!.streams.last.add(VersionSnapshot([version], fromCache: true));
      await tester.pumpAndSettle();
      expect(find.text('Offline · Showing saved versions'), findsOneWidget);
      source!.streams.last.addError(StateError('unavailable'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Cloud history is unavailable'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(source!.streams, hasLength(2));
      source!.streams.last.add(VersionSnapshot([version]));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cloud history is unavailable'), findsNothing);
      expect(find.text('Earlier draft'), findsOneWidget);
      await tester.tap(find.byTooltip('Close history'));
      await tester.pumpAndSettle();
    },
  );
  testWidgetsAtFixedTime(
    'failed restore stays visible and can retry without losing the current checkpoint',
    (tester) async {
      await seed();
      await launch(tester);
      await open(tester);
      await tester.tap(find.text('Earlier draft'));
      await tester.pumpAndSettle();
      store.failWrites = true;
      await tester.tap(find.text('Restore this version'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not restore'), findsOneWidget);
      expect(
        notes.history
            .versions('note')
            .any((r) => r.applyTo(notes.notes.single).title == 'Current draft'),
        true,
      );
      store.failWrites = false;
      await tester.tap(find.text('Restore this version'));
      await tester.pumpAndSettle();
      expect(find.byType(HistorySheet), findsNothing);
      expect(notes.error, isNull);
    },
  );
  testWidgetsAtFixedTime(
    'account change dismisses both history and its stale editor',
    (tester) async {
      await seed();
      await launch(tester);
      await open(tester);
      await notes.load('other-account');
      await tester.pumpAndSettle();
      expect(find.byType(HistorySheet, skipOffstage: false), findsNothing);
      expect(find.byType(NoteEditor, skipOffstage: false), findsNothing);
      expect(find.text('Earlier draft'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'empty history and narrow large text layout stay usable',
    (tester) async {
      await notes.put(
        Note(
          id: 'note',
          title: 'Current draft',
          blocks: [NoteBlock.text('No edits yet')],
        ),
      );
      await launch(tester, size: const Size(320, 690), scale: 1.5);
      await open(tester);
      expect(find.textContaining('No earlier versions yet.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close history'));
      await tester.pumpAndSettle();
    },
  );
}
