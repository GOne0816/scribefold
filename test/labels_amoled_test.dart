import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_labels.dart';
import 'package:scribefold/features/notes/presentation/home_screen.dart';
import 'package:scribefold/features/notes/presentation/note_labels_sheet.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  late MemoryLocalStore store;
  setUpAll(() async {
    for (final family in ['SpaceGrotesk', 'JetBrainsMono']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
    final doc = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      doc.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await doc.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcomed': true});
    store = MemoryLocalStore();
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    await container.read(notesProvider.notifier).load();
  });
  tearDown(() => container.dispose());
  Future<void> launch(
    WidgetTester tester,
    List<Note> notes, {
    double width = 420,
    double height = 920,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final note in notes) {
      await container.read(notesProvider.notifier).put(note, markEdited: false);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('labels-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Note saved(String id) =>
      container.read(notesProvider).firstWhere((n) => n.id == id);
  Future<void> openLabels(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Note options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit labels'));
    await tester.pumpAndSettle();
  }

  Future<void> choice(WidgetTester tester, String label) async {
    final row = find.byKey(ValueKey('label-choice-$label'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  test('label deltas preserve unrelated and newly synced labels', () {
    final edits = LabelEdits({'work': true, 'old': false});
    expect(edits.apply(['personal', 'old', 'arrived from sync']), [
      'personal',
      'arrived from sync',
      'work',
    ]);
    expect(edits.apply(['work', 'old']), ['work']);
    expect(
      knownNoteLabels([
        Note(labels: ['work', 'work']),
        Note(labels: ['archive'], isArchived: true),
        Note(labels: ['trash'], isDeleted: true),
      ]),
      ['archive', 'work'],
    );
  });

  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'existing labels can be picked created cancelled and undone ${light ? 'light' : 'dark'}',
      (tester) async {
        final source = Note(
          title: 'Earlier ideas',
          labels: ['ideas', 'work'],
          blocks: [NoteBlock.text('Keep this collection.')],
        );
        final target = Note(
          title: 'A new connection',
          color: 'cyan',
          labels: ['personal'],
          blocks: [NoteBlock.text('Keep this text unchanged.')],
        );
        if (light) {
          await container.read(themeModeProvider.notifier).set(ThemeMode.light);
        }
        await launch(tester, [source, target]);
        await tester.tap(find.text(target.title));
        await tester.pumpAndSettle();
        await openLabels(tester);
        expect(
          tester
              .widget<CheckboxListTile>(
                find.byKey(const ValueKey('label-choice-personal')),
              )
              .value,
          true,
        );
        await choice(tester, 'work');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(saved(target.id).labels, ['personal']);
        await openLabels(tester);
        await choice(tester, 'work');
        await tester.enterText(
          find.byKey(const ValueKey('label-search')),
          'reading, someday',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('create-label')));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('labels-capture')),
          matchesGoldenFile(
            'goldens/labels-picker-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();
        await container.read(notesProvider.notifier).flush();
        expect(saved(target.id).labels.toSet(), {
          'personal',
          'work',
          'reading',
          'someday',
        });
        expect(
          saved(target.id).blocks.single.delta,
          target.blocks.single.delta,
        );
        expect(
          (await store.read('guest')).notes
              .firstWhere((n) => n.id == target.id)
              .labels
              .toSet(),
          saved(target.id).labels.toSet(),
        );
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(saved(target.id).labels, ['personal']);
        expect(saved(source.id).labels, source.labels);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgetsAtFixedTime(
    'home bulk labels preserve mixed membership and remove only chosen labels',
    (tester) async {
      final a = Note(
        title: 'First note',
        labels: ['work', 'shared', 'alpha'],
        blocks: [NoteBlock.text('First body')],
      );
      final b = Note(
        title: 'Second note',
        labels: ['personal', 'shared'],
        blocks: [NoteBlock.text('Second body')],
      );
      final archived = Note(
        title: 'Archived seed',
        isArchived: true,
        labels: ['ideas'],
        blocks: [NoteBlock.text('A saved idea')],
      );
      await launch(tester, [a, b, archived], width: 320, scale: 1.3);
      await tester.longPress(find.text(a.title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(b.title));
      await tester.pumpAndSettle();
      expect(find.byType(NoteLabelsSheet), findsNothing);
      await tester.tap(find.byTooltip('More selection actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Labels'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('label-choice-work')),
            )
            .value,
        isNull,
      );
      await expectLater(
        find.byKey(const ValueKey('labels-capture')),
        matchesGoldenFile('goldens/labels-bulk.png'),
      );
      await choice(tester, 'work');
      await choice(tester, 'ideas');
      await choice(tester, 'shared');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(saved(a.id).labels.toSet(), {'alpha', 'work', 'ideas'});
      expect(saved(b.id).labels.toSet(), {'personal', 'work', 'ideas'});
      expect(saved(archived.id).toJson(), archived.toJson());
      expect(find.byTooltip('Create a note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'new notes inherit the selected label before the first edit',
    (tester) async {
      final seed = Note(
        title: 'Work seed',
        labels: ['work'],
        blocks: [NoteBlock.text('A work note')],
      );
      await launch(tester, [seed]);
      await tester.tap(find.widgetWithText(ChoiceChip, 'work'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Create a note'));
      await tester.pumpAndSettle();
      final draft = container
          .read(notesProvider)
          .singleWhere((n) => n.id != seed.id);
      expect(draft.labels, ['work']);
      expect(draft.updatedAt, draft.createdAt);
      final editor = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor).first,
      );
      editor.controller.replaceText(
        1,
        0,
        'Fresh thought',
        const TextSelection.collapsed(offset: 14),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(saved(draft.id).labels, ['work']);
      expect(saved(draft.id).blocks.single.text, 'Fresh thought');
      expect(find.text('Fresh thought', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'label sheet keeps Apply above a landscape keyboard and closes on account change',
    (tester) async {
      final note = Note(
        title: 'Private labels',
        labels: ['private'],
        blocks: [NoteBlock.text('A private note')],
      );
      await launch(tester, [note]);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      await openLabels(tester);
      tester.view.physicalSize = const Size(800, 440);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text('Apply')).dy, lessThan(240));
      expect(tester.takeException(), isNull);
      await container.read(notesProvider.notifier).load('other-account');
      await tester.pumpAndSettle();
      expect(find.byType(NoteLabelsSheet), findsNothing);
      expect(container.read(notesProvider), isEmpty);
      expect((await store.read('guest')).notes.single.labels, ['private']);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'AMOLED preference persists separately from dark light and system mode',
    () async {
      await container.read(amoledProvider.notifier).set(true);
      await container.read(themeModeProvider.notifier).set(ThemeMode.system);
      final reloaded = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(
            container.read(preferencesProvider),
          ),
        ],
      );
      expect(reloaded.read(amoledProvider), true);
      expect(reloaded.read(themeModeProvider), ThemeMode.system);
      reloaded.dispose();
      for (final color in accents.keys) {
        final dark = notePaperTheme(
          color,
          brightness: Brightness.dark,
          amoled: true,
        );
        expect(dark.scaffoldBackgroundColor, Colors.black);
        expect(dark.colorScheme.surfaceContainerLowest, Colors.black);
        expect(dark.colorScheme.primary, accents[color]);
        for (final surface in [
          dark.colorScheme.surface,
          dark.colorScheme.surfaceContainerLow,
          dark.colorScheme.surfaceContainer,
          dark.colorScheme.surfaceContainerHigh,
          dark.colorScheme.surfaceContainerHighest,
        ]) {
          for (final ink in [
            dark.colorScheme.onSurface,
            dark.colorScheme.onSurfaceVariant,
          ]) {
            final a = ink.computeLuminance(), b = surface.computeLuminance();
            expect(
              (a + .05) / (b + .05),
              greaterThanOrEqualTo(4.5),
              reason: '$color AMOLED text',
            );
          }
        }
        final light = notePaperTheme(
          color,
          brightness: Brightness.light,
          amoled: true,
        );
        expect(
          light.scaffoldBackgroundColor,
          notePaperTheme(
            color,
            brightness: Brightness.light,
          ).scaffoldBackgroundColor,
        );
        expect(light.extension<NexaAppearance>()!.amoled, false);
      }
    },
  );

  testWidgetsAtFixedTime(
    'AMOLED toggle follows Dark and System without affecting Light',
    (tester) async {
      final note = Note(
        title: 'An open space',
        color: 'cyan',
        labels: const ['ideas'],
        blocks: [NoteBlock.text('A quieter canvas.')],
      );
      await launch(tester, [note]);
      await tester.tap(find.byTooltip('Settings and account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('amoled-toggle')));
      await tester.tap(find.byKey(const ValueKey('amoled-toggle')));
      await tester.pumpAndSettle();
      expect(container.read(amoledProvider), true);
      await tester.ensureVisible(find.byTooltip('Close settings'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('labels-capture')),
        matchesGoldenFile('goldens/settings-amoled.png'),
      );
      await tester.ensureVisible(find.byTooltip('Close settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close settings'));
      await tester.pumpAndSettle();
      Color canvas() =>
          Theme.of(tester.element(find.byType(HomeScreen)))
              .scaffoldBackgroundColor;
      expect(canvas(), Colors.black);
      final card = find.byType(NoteCard);
      final surface = tester.widget<Material>(
        find.descendant(of: card, matching: find.byType(Material)).first,
      );
      expect(surface.color, const Color(0xff18181b));
      final title = tester.widget<Text>(
        find.descendant(of: card, matching: find.text(note.title)),
      );
      final footer = tester.widget<Text>(
        find.descendant(of: card, matching: find.text('# ideas')),
      );
      expect(title.style!.fontWeight, FontWeight.w700);
      expect(title.style!.fontSize!, greaterThan(footer.style!.fontSize!));
      expect(
        title.style!.color!.computeLuminance(),
        greaterThan(footer.style!.color!.computeLuminance()),
      );
      await expectLater(
        find.byKey(const ValueKey('labels-capture')),
        matchesGoldenFile('goldens/home-amoled.png'),
      );
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      final editor = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor).first,
      );
      expect(
        Theme.of(tester.element(find.byType(q.QuillEditor).first))
            .scaffoldBackgroundColor,
        Colors.black,
      );
      expect(
        editor.config.customStyles!.paragraph!.style.color,
        nexaTheme(Brightness.dark).colorScheme.onSurface,
      );
      final centers = <double>{};
      for (final tooltip in [
        'Back',
        'Undo',
        'Redo',
        'Share note',
        'Note options',
      ]) {
        final control = find.byTooltip(tooltip);
        expect(tester.getSize(control), const Size(44, 44));
        final icon = find.descendant(of: control, matching: find.byType(Icon));
        expect(tester.getSize(icon), const Size(20, 20));
        centers.add(tester.getCenter(control).dy);
      }
      expect(centers, hasLength(1));
      await expectLater(
        find.byKey(const ValueKey('labels-capture')),
        matchesGoldenFile('goldens/editor-amoled.png'),
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(canvas(), isNot(Colors.black));
      expect(container.read(amoledProvider), true);
      await container.read(themeModeProvider.notifier).set(ThemeMode.system);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpAndSettle();
      expect(canvas(), Colors.black);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(canvas(), isNot(Colors.black));
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in ['dark', 'light', 'amoled']) {
    testWidgetsAtFixedTime(
      'opening colored notes keeps the native page and correct canvas from frame one $mode',
      (tester) async {
        if (mode == 'light') {
          await container.read(themeModeProvider.notifier).set(ThemeMode.light);
        }
        if (mode == 'amoled') {
          await container.read(amoledProvider.notifier).set(true);
        }
        final notes = [
          for (final color in ['cyan', 'pink', 'amber'])
            Note(
              title: '$color note',
              color: color,
              blocks: [NoteBlock.text('Read without a color flash.')],
            ),
        ];
        await launch(tester, notes);
        for (final note in notes) {
          await tester.tap(find.text(note.title));
          var sawPage = false;
          for (final delay in [0, 1, 16, 70, 120]) {
            await tester.pump(Duration(milliseconds: delay));
            final expected = notePaperTheme(
              note.color,
              brightness: mode == 'light' ? Brightness.light : Brightness.dark,
              amoled: mode == 'amoled',
            );
            final background = tester.widget<ColoredBox>(
              find.byKey(
                ValueKey('note-transition-${note.id}'),
                skipOffstage: false,
              ),
            );
            expect(background.color, expected.scaffoldBackgroundColor);
            final page = find.byKey(const ValueKey('note-title'));
            if (page.evaluate().isNotEmpty) {
              sawPage = true;
              final theme = Theme.of(tester.element(page));
              expect(theme.colorScheme.primary, expected.colorScheme.primary);
              expect(
                theme.scaffoldBackgroundColor,
                expected.scaffoldBackgroundColor,
              );
              final transform = tester.renderObject(page).getTransformTo(null);
              expect(transform.storage[0], 1);
              expect(transform.storage[5], 1);
            }
            expect(
              find.byWidgetPredicate(
                (w) => w is Hero && w.tag == 'note-${note.id}',
              ),
              findsNothing,
            );
            if (note.color == 'cyan' && delay == 70) {
              await expectLater(
                find.byKey(const ValueKey('labels-capture')),
                matchesGoldenFile('goldens/note-opening-$mode.png'),
              );
            }
            expect(tester.takeException(), isNull);
          }
          expect(sawPage, true);
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Back'));
          await tester.pumpAndSettle();
          expect(saved(note.id).toJson(), note.toJson());
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
