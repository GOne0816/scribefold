import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_backlinks.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/presentation/library_sheet_frame.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/help/domain/help_guides.dart';
import 'package:scribefold/features/help/presentation/help_center.dart';
import 'package:scribefold/features/help/presentation/support_sheet.dart';
import 'package:scribefold/features/help/application/app_support.dart';
import 'package:scribefold/features/settings/settings_sheet.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/features/settings/account_controller.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;
import 'visual_consistency_test.dart' show PreviewUser;

void main() {
  late ProviderContainer container;
  final copies = <String>[];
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
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      await (FontLoader(
        'Roboto',
      )..addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'))).load();
    }
  });
  setUp(() async {
    copies.clear();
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
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(supportChannel, (call) async {
      expect(call.method, 'appInfo');
      return {
        'version': '1.0.test',
        'build': '42',
        'device': 'Sample phone',
        'android': '36',
      };
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copies.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
  });
  tearDown(() {
    container.dispose();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(supportChannel, null);
    m.setMockMethodCallHandler(SystemChannels.platform, null);
  });
  Future<void> launch(
    WidgetTester t, {
    bool light = false,
    bool narrow = false,
  }) async {
    t.view.physicalSize = narrow ? const Size(320, 760) : const Size(420, 920);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetViewInsets);
    if (narrow) {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    }
    if (light) {
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
    }
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('help-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> help(WidgetTester t) async {
    await t.tap(find.byTooltip('Settings and account'));
    await t.pumpAndSettle();
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Help & guides'));
    await t.tap(find.text('Help & guides'));
    await t.pumpAndSettle();
  }

  test('practice notes have independent identities and only fictional, bounded content', () {
    for (final guide in helpGuides.where((g) => g.practice)) {
      final a = practiceNote(guide.id), b = practiceNote(guide.id);
      expect(a.id, isNot(b.id));
      expect(
        a.blocks
            .map((b) => b.id)
            .toSet()
            .intersection(b.blocks.map((b) => b.id).toSet()),
        isEmpty,
      );
      expect(a.isLocked, false);
      expect(a.isEmpty, false);
      expect(Note.fromJson(a.toJson()).toJson(), a.toJson());
    }
    expect(helpGuides.where((g) => g.matches('multiply')).single.id, 'tables');
    expect(helpTopicFor(BlockKind.table), 'tables');
    expect(helpTopicFor(BlockKind.login), 'details');
  });
  test('support uses an allowlist rather than raw error/account details', () {
    final account = AccountState(
      user: PreviewUser(),
      phase: SyncPhase.error,
      message: 'private password, writer@example.com, path /users/private [upload/data]',
    );
    final report = supportReport(
      const AppSupportInfo(
        version: '1.0',
        build: '42',
        device: 'Sample',
        android: '36',
      ),
      account,
    );
    expect(report, contains('upload/data'));
    expect(report, contains('Sync issue'));
    for (final secret in [
      'writer@example.com',
      'preview',
      'password',
      '/users/private',
    ]) {
      expect(report, isNot(contains(secret)));
    }
    expect(safeSyncCode('[token/private-secret]'), 'none');
    expect(safeSyncCode('[session/auth]'), 'session/auth');
    final stamp = AccountState(
      lastSyncedAt: 123,
      phase: SyncPhase.offline,
    ).withRetrying(true);
    expect(stamp.lastSyncedAt, 123);
    expect(
      AppSupportInfo.fromMap({
        'version': '\n1.0\t',
        'device': List.filled(200, 'x').join(),
      }).device.length,
      80,
    );
  });
  testWidgetsAtFixedTime(
    'Library keeps folders behind its menu and journal entries in Notes',
    (t) async {
      await launch(t, narrow: true);
      await container
          .read(notesProvider.notifier)
          .put(Note(title: 'Morning entry', labels: ['journal']));
      await t.pumpAndSettle();
      expect(find.text('Morning entry'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Journal'), findsNothing);
      for (final folder in ['Locked', 'Archive', 'Trash']) {
        expect(find.text(folder), findsNothing);
      }
      final search = find.byKey(const ValueKey('search'));
      final settings = find.byTooltip('Settings and account');
      final notesTitle = t.getTopLeft(find.text('My notes'));
      final searchPosition = t.getTopLeft(search);
      final settingsPosition = t.getCenter(settings);
      for (final (folder, title) in [
        ('Archive', 'Archive'),
        ('Locked', 'Locked notes'),
        ('Trash', 'Trash'),
      ]) {
        await openLibraryFolder(t, folder);
        expect(find.text('Morning entry'), findsNothing);
        expect(t.getTopLeft(find.text(title)), notesTitle);
        expect(t.getTopLeft(search), searchPosition);
        expect(t.getCenter(settings), settingsPosition);
        await t.tap(find.byTooltip('Back to notes'));
        await t.pumpAndSettle();
        expect(find.text('Morning entry'), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Folder tags follow all archived notes and untitled Archive cards stay compact',
    (t) async {
      final controller = container.read(notesProvider.notifier);
      final notes = List.generate(
        4,
        (index) => Note(
          labels: ['password'],
          blocks: [NoteBlock.text('Example reference ${index + 1}')],
        ),
      );
      await controller.put(Note(title: 'Active note', labels: ['current']));
      for (final note in notes) {
        await controller.put(note);
      }
      await launch(t);
      Finder chip(String name) => find.widgetWithText(ChoiceChip, name);
      expect(chip('password'), findsOneWidget);
      await t.tap(chip('password'));
      await t.pumpAndSettle();
      expect(find.text('Active note'), findsNothing);
      for (final note in notes) {
        await controller.put(note.copyWith(isArchived: true));
      }
      await t.pumpAndSettle();
      expect(chip('password'), findsNothing);
      expect(find.text('Active note'), findsOneWidget);
      await openLibraryFolder(t, 'Archive');
      expect(chip('password'), findsOneWidget);
      expect(chip('current'), findsNothing);
      expect(find.text('Untitled note'), findsNothing);
      expect(
        find.textContaining('Example reference', findRichText: true),
        findsWidgets,
      );
      for (final note in notes) {
        await controller.put(note.copyWith(isArchived: false));
      }
      await t.pumpAndSettle();
      expect(chip('password'), findsNothing);
      expect(chip('current'), findsNothing);
      expect(find.text('No archived notes'), findsOneWidget);
      await controller.put(Note(title: 'Unlabelled archive', isArchived: true));
      await t.pumpAndSettle();
      expect(find.text('Unlabelled archive'), findsOneWidget);
      expect(chip('current'), findsNothing);
      expect(chip('password'), findsNothing);
      await t.tap(find.byTooltip('Back to notes'));
      await t.pumpAndSettle();
      expect(chip('password'), findsOneWidget);
    },
  );

  testWidgetsAtFixedTime(
    'Saved view reopens combined pinned, tasks, labels and search filters',
    (t) async {
      final controller = container.read(notesProvider.notifier);
      for (final note in [
        Note(
          title: 'Exam Python',
          labels: ['Exam', 'Python'],
          isPinned: true,
          blocks: [NoteBlock.text('Solve example', kind: BlockKind.checklist)],
        ),
        Note(
          title: 'Exam unpinned',
          labels: ['Exam', 'Python'],
          blocks: [
            NoteBlock.text('Solve another example', kind: BlockKind.checklist),
          ],
        ),
        Note(
          title: 'Exam missing tag',
          labels: ['Exam'],
          isPinned: true,
          blocks: [
            NoteBlock.text('Solve this task', kind: BlockKind.checklist),
          ],
        ),
        Note(
          title: 'Exam missing task',
          labels: ['Exam', 'Python'],
          isPinned: true,
          blocks: [NoteBlock.text('Solve later')],
        ),
        Note(
          title: 'Unrelated schedule',
          labels: ['Exam', 'Python'],
          isPinned: true,
          blocks: [NoteBlock.text('Other work', kind: BlockKind.checklist)],
        ),
      ]) {
        await controller.put(note);
      }
      await launch(t);
      Future<void> chip(String name) async {
        final item = find.widgetWithText(ChoiceChip, name);
        await t.ensureVisible(item);
        await t.tap(item);
        await t.pumpAndSettle();
      }

      for (final name in ['Pinned', 'Tasks', 'Exam', 'Python']) {
        await chip(name);
      }
      final search = find.byKey(const ValueKey('search'));
      await t.enterText(search, 'Solve');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Library tools'));
      await t.pumpAndSettle();
      await t.tap(find.text('Saved views'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save current view'));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextField, 'View name'),
        'Exam prep',
      );
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Save'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Close saved views'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Clear search'));
      await t.pumpAndSettle();
      await chip('All');
      expect(find.text('Exam unpinned'), findsOneWidget);
      final view = find.widgetWithText(ChoiceChip, 'Exam prep');
      final tag = find.widgetWithText(ChoiceChip, 'Exam');
      final inactive = t.widget<ChoiceChip>(view);
      expect((inactive.avatar as Icon).icon, Icons.bookmark_border_rounded);
      expect(inactive.selected, isFalse);

      await chip('Exam prep');
      final viewChip = t.widget<ChoiceChip>(view);
      final tagChip = t.widget<ChoiceChip>(tag);
      expect(viewChip.selected && tagChip.selected, isTrue);
      expect((viewChip.avatar as Icon).icon, Icons.bookmark_rounded);
      expect((tagChip.avatar as Icon).icon, Icons.tag_rounded);
      final scheme = Theme.of(t.element(view)).colorScheme;
      expect(viewChip.color!.resolve({WidgetState.selected}), scheme.primary);
      expect(viewChip.labelStyle!.color, scheme.onPrimary);
      expect(
        tagChip.color!.resolve({WidgetState.selected}),
        scheme.surfaceContainerLow,
      );
      expect(tagChip.side!.color, scheme.primary);
      expect(t.getCenter(view).dy, t.getCenter(tag).dy);
      expect(t.widget<TextField>(search).controller!.text, 'Solve');
      expect(find.text('Exam Python'), findsOneWidget);
      expect(find.text('Exam unpinned'), findsNothing);
      expect(find.text('Exam missing tag'), findsNothing);
      expect(find.text('Exam missing task'), findsNothing);
      expect(find.text('Unrelated schedule'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  test('Backlinks preview a formatted link inside a table cell', () {
    final source = Note(
      id: 'source',
      blocks: [
        NoteBlock(
          kind: BlockKind.table,
          table: NoteTable(
            rows: [
              [
                NoteTableCell(
                  delta: [
                    {'insert': 'Reference\nCompare '},
                    {
                      'insert': 'plan ',
                      'attributes': {
                        'link': 'nexa://note/target',
                        'bold': true,
                      },
                    },
                    {
                      'insert': 'A',
                      'attributes': {'link': 'nexa://note/target'},
                    },
                    {'insert': ' with last week.\nNext line\n'},
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
    final match = noteBacklinks([source], 'target').single;
    expect(match.note.id, 'source');
    expect(match.preview, (
      before: 'Compare ',
      label: 'plan A',
      after: ' with last week.',
    ));
  });

  testWidgetsAtFixedTime(
    'Backlinks lists live incoming links and opens the referencing note',
    (t) async {
      final controller = container.read(notesProvider.notifier);
      final target = Note(id: 'target', title: 'Reference target');
      final link = NoteBlock(
        delta: [
          {'insert': 'Unrelated first line\nRead '},
          {
            'insert': 'the reference',
            'attributes': {'link': 'nexa://note/target'},
          },
          {'insert': ' before sending.\nUnrelated last line\n'},
        ],
      );
      await controller.put(target);
      await controller.put(
        Note(
          id: 'source',
          title: 'References it',
          isArchived: true,
          blocks: [link],
        ),
      );
      await controller.put(
        Note(title: 'Deleted source', isDeleted: true, blocks: [link]),
      );
      await controller.put(
        Note(
          title: 'Unlinked source',
          blocks: [NoteBlock.text('nexa://note/target')],
        ),
      );
      await launch(t);
      await t.tap(find.text('Reference target'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Note options'));
      await t.pumpAndSettle();
      await t.tap(find.text('Backlinks'));
      await t.pumpAndSettle();
      final sheet = find.byType(LibrarySheetFrame);
      expect(t.getSize(sheet).height, lessThan(170));
      expect(find.text('References it'), findsOneWidget);
      expect(
        find.text('Read the reference before sending.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Unrelated first line'), findsNothing);
      expect(find.text('Deleted source'), findsNothing);
      expect(find.text('Unlinked source'), findsNothing);
      await t.tap(find.text('References it'));
      await t.pumpAndSettle();
      expect(t.widget<NoteEditor>(find.byType(NoteEditor)).noteId, 'source');
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Selected accent persists and tints paper without losing AMOLED black',
    (t) async {
      await launch(t, narrow: true);
      await t.tap(find.byTooltip('Settings and account'));
      await t.pumpAndSettle();
      final menu = find.byKey(const ValueKey('accent-color'));
      await t.ensureVisible(menu);
      await t.tap(menu);
      await t.pumpAndSettle();
      await t.tap(find.text('Mint').last);
      await t.pumpAndSettle();

      final prefs = container.read(preferencesProvider);
      expect(prefs.getString('app_accent'), 'mint');
      expect(container.read(accentColorProvider), 'mint');
      final accentReload = AccentColorController(prefs);
      addTearDown(accentReload.dispose);
      expect(accentReload.state, 'mint');
      final library = nexaTheme(Brightness.dark, accent: 'mint');
      final paper = notePaperTheme(
        'violet',
        brightness: Brightness.dark,
        appAccent: 'mint',
      );
      expect(library.colorScheme.primary, accents['mint']);
      expect(paper.colorScheme.primary, accents['violet']);
      final amber = notePaperTheme(
        'amber',
        brightness: Brightness.dark,
        appAccent: 'mint',
      );
      expect(amber.colorScheme.primary, accents['amber']);
      expect(
        amber.colorScheme.primaryContainer,
        nexaTheme(
          Brightness.dark,
          accent: 'amber',
        ).colorScheme.primaryContainer,
      );
      expect(amber.textSelectionTheme.cursorColor, amber.colorScheme.primary);
      expect(
        library.scaffoldBackgroundColor,
        isNot(nexaTheme(Brightness.dark).scaffoldBackgroundColor),
      );
      expect(
        paper.scaffoldBackgroundColor,
        isNot(library.scaffoldBackgroundColor),
      );
      expect(
        notePaperTheme(
          'violet',
          brightness: Brightness.dark,
          amoled: true,
          appAccent: 'mint',
        ).scaffoldBackgroundColor,
        Colors.black,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Library folders remain selectable with the existing journal notes',
    (t) async {
      final entry = Note(
        title: 'Past entry',
        labels: ['journal'],
        blocks: [NoteBlock.text('A saved note')],
      );
      await container.read(notesProvider.notifier).put(entry);
      await launch(t, narrow: true);
      await t.tap(find.byTooltip('Library tools'));
      await t.pumpAndSettle();
      expect(find.text('New journal entry'), findsNothing);
      expect(find.text('Templates').hitTestable(), findsOneWidget);
      expect(find.text('Manage labels').hitTestable(), findsOneWidget);
      await t.tap(find.text('Archive').last);
      await t.pumpAndSettle();
      expect(find.text('No archived notes'), findsOneWidget);
      await t.tap(find.byTooltip('Library tools'));
      await t.pumpAndSettle();
      final activeFolder = find.widgetWithText(
        PopupMenuItem<String>,
        'Archive',
      );
      expect(
        find.descendant(
          of: activeFolder,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.selected == true,
          ),
        ),
        findsOneWidget,
      );
      await t.tap(find.text('Notes').last);
      await t.pumpAndSettle();
      expect(find.text(entry.title), findsOneWidget);
      expect(container.read(notesProvider).single.labels, ['journal']);
      expect(t.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'Home exposes Library inside search, makes sync actionable and keeps empty capture one tap',
    (t) async {
      await launch(t, narrow: true);
      expect(find.text('My notes'), findsOneWidget);
      final libraryButton = find.byTooltip('Library tools');
      expect(libraryButton.hitTestable(), findsOneWidget);
      final search = find.byKey(const ValueKey('search'));
      final searchBounds = t.getRect(search);
      final buttonCenter = t.getCenter(libraryButton);
      expect(searchBounds.contains(buttonCenter), isTrue);
      expect(buttonCenter.dx, greaterThan(searchBounds.right - 48));
      expect(buttonCenter.dy, closeTo(searchBounds.center.dy, 1));
      expect(t.getSize(libraryButton), const Size(44, 44));
      expect(
        t.getSize(find.byIcon(Icons.menu_book_rounded)),
        const Size(20, 20),
      );
      final settings = find.byTooltip('Settings and account');
      expect(t.getSize(settings), const Size(44, 44));
      expect(
        t.getSize(find.descendant(of: settings, matching: find.byType(Icon))),
        const Size(20, 20),
      );
      await t.tap(libraryButton);
      await t.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsNWidgets(7));
      expect(find.text('Saved views').hitTestable(), findsOneWidget);
      expect(find.text('Create & organize'), findsNothing);
      expect(find.text('Templates').hitTestable(), findsOneWidget);
      expect(find.text('Manage labels').hitTestable(), findsOneWidget);
      expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
      final anchor = t.getRect(libraryButton);
      final templates = t.getRect(find.text('Templates'));
      final labels = t.getRect(find.text('Manage labels'));
      expect(templates.top, greaterThan(anchor.bottom));
      expect(labels.top - anchor.bottom, lessThan(90));
      for (final folder in ['Notes', 'Archive', 'Locked', 'Trash']) {
        expect(find.text(folder).hitTestable(), findsOneWidget);
      }
      expect(find.text('Help & guides'), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('help-capture')),
        matchesGoldenFile('goldens/library-menu-compact.png'),
      );
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      await t.enterText(search, 'Something');
      await t.pumpAndSettle();
      final clear = find.byTooltip('Clear search');
      expect(clear.hitTestable(), findsOneWidget);
      expect(t.getCenter(clear).dx, lessThan(t.getCenter(libraryButton).dx));
      expect(t.getSize(clear), const Size(44, 44));
      expect(
        t.getSize(find.descendant(of: clear, matching: find.byType(Icon))),
        const Size(20, 20),
      );
      await t.tap(clear);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(search).controller!.text, isEmpty);
      expect(libraryButton.hitTestable(), findsOneWidget);
      await t.tap(find.text('Local'));
      await t.pumpAndSettle();
      expect(find.byType(SettingsSheet), findsOneWidget);
      expect(find.text('Account & backup'), findsOneWidget);
      expect(find.text('Appearance'), findsNothing);
      await t.tap(find.byTooltip('Close settings'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Create a note'));
      await t.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(t.testTextInput.isVisible, true);
      expect(t.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'Settings search finds existing controls and survives keyboard/theme changes',
    (t) async {
      await launch(t, narrow: true);
      await t.tap(find.byTooltip('Settings and account'));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('settings-search')),
        'AMOLED',
      );
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      expect(find.text('Master PIN & fingerprint'), findsNothing);
      expect(find.text('AMOLED black'), findsOneWidget);
      await t.ensureVisible(find.byKey(const ValueKey('amoled-toggle')));
      await t.tap(find.byKey(const ValueKey('amoled-toggle')));
      await t.pumpAndSettle();
      expect(container.read(amoledProvider), true);
      await t.enterText(
        find.byKey(const ValueKey('settings-search')),
        'fingerprint',
      );
      await t.pumpAndSettle();
      expect(find.text('Master PIN & fingerprint'), findsOneWidget);
      expect(find.text('AMOLED black'), findsNothing);
      await t.enterText(
        find.byKey(const ValueKey('settings-search')),
        'unmatched query',
      );
      await t.pumpAndSettle();
      expect(find.text('No settings found'), findsOneWidget);
      await t.tap(find.byTooltip('Clear settings search'));
      await t.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Account & backup'), findsNothing);
      await t.tap(find.text('Account'));
      await t.pumpAndSettle();
      expect(find.text('Account & backup'), findsOneWidget);
      expect(find.text('Master PIN & fingerprint'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'Guide search opens a table practice note without modifying existing notes',
    (t) async {
      final original = Note(
        title: 'My existing note',
        blocks: [NoteBlock.text('Keep this unchanged')],
      );
      await container.read(notesProvider.notifier).put(original);
      final saved = container.read(notesProvider).single.toJson();
      await launch(t);
      await help(t);
      await t.enterText(find.byKey(const ValueKey('help-search')), 'multiply');
      await t.pumpAndSettle();
      await t.tap(find.text('Tables & calculations'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Try it in a sample note'));
      await t.tap(find.text('Try it in a sample note'));
      await t.pumpAndSettle();
      expect(find.byType(NoteEditor), findsOneWidget);
      expect(container.read(notesProvider).length, 2);
      expect(
        container
            .read(notesProvider)
            .firstWhere((n) => n.id == original.id)
            .toJson(),
        saved,
      );
      expect(
        container
            .read(notesProvider)
            .singleWhere((n) => n.id != original.id)
            .blocks
            .any((b) => b.kind == BlockKind.table),
        true,
      );
      await t.tap(find.byTooltip('Back').last);
      await t.pumpAndSettle();
      expect(find.byType(HelpCenter), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'Help closes its own route when the workspace changes',
    (t) async {
      await launch(t);
      await help(t);
      await container.read(notesProvider.notifier).load('another-workspace');
      await t.pumpAndSettle();
      expect(find.byType(HelpCenter), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'Context help and disabled tools remain discoverable without entering an edit mode',
    (t) async {
      final sample = practiceNote('details');
      await container.read(notesProvider.notifier).put(sample);
      await launch(t);
      await t.tap(find.text(sample.title));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Note options'));
      await t.pumpAndSettle();
      await t.tap(find.text('Help with this note'));
      await t.pumpAndSettle();
      expect(find.byType(HelpCenter), findsOneWidget);
      expect(find.text('Details & login cards'), findsOneWidget);
      await t.tap(find.byTooltip('Close help'));
      await t.pumpAndSettle();
      final before = container.read(notesProvider).single.toJson();
      expect(find.byTooltip('Text formatting'), findsNothing);
      expect(
        find.byTooltip('Add content to note').hitTestable(),
        findsOneWidget,
      );
      expect(t.testTextInput.isVisible, false);
      expect(container.read(notesProvider).single.toJson(), before);
      expect(t.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'Narrow help keeps practice visible above the keyboard and guides scroll independently',
    (t) async {
      await launch(t, narrow: true);
      await help(t);
      await t.enterText(find.byKey(const ValueKey('help-search')), 'multiply');
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      await t.tap(find.text('Tables & calculations'));
      await t.pumpAndSettle();
      final button = find.widgetWithText(
        FilledButton,
        'Try it in a sample note',
      );
      expect(t.getBottomRight(button).dy, lessThanOrEqualTo(480));
      expect(t.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'Problem report copies app metadata and user-entered steps without sending anything',
    (t) async {
      await launch(t, narrow: true);
      await t.tap(find.byTooltip('Settings and account'));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('settings-search')),
        'report',
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Report a problem'));
      await t.tap(find.text('Report a problem'));
      await t.pumpAndSettle();
      expect(find.byType(SupportSheet), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('problem-steps')),
        'Tap a cell then Next',
      );
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Copy report'));
      await t.pumpAndSettle();
      expect(copies.single, contains('App: 1.0.test (42)'));
      expect(copies.single, contains('Tap a cell then Next'));
      expect(copies.single, isNot(contains('guest')));
      expect(t.takeException(), isNull);
    },
  );
  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'Help and guide detail remain readable ${light ? 'light' : 'dark'}',
      (t) async {
        await launch(t, light: light);
        await help(t);
        await expectLater(
          find.byKey(const ValueKey('help-capture')),
          matchesGoldenFile('goldens/help-${light ? 'light' : 'dark'}.png'),
        );
        await t.tap(find.text('Tables & calculations'));
        await t.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('help-capture')),
          matchesGoldenFile(
            'goldens/help-table-${light ? 'light' : 'dark'}.png',
          ),
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
