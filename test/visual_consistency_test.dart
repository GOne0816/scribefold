import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/settings/settings_sheet.dart';
import 'package:scribefold/features/settings/account_controller.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

class PreviewUser extends Fake implements User {
  @override
  String get uid => 'preview';
  @override
  String get displayName => 'Sample writer';
  @override
  String get email => 'writer@example.com';
}

class PreviewAccount extends AccountController {
  int retries = 0, signOuts = 0;
  PreviewAccount(super.notes, super.ready, super.preferences);
  void show(AccountState value) => state = value;
  @override
  Future<void> retry() async {
    retries++;
    state = AccountState(
      configured: true,
      user: PreviewUser(),
      phase: SyncPhase.synced,
    );
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    state = const AccountState(configured: true);
  }
}

class SettingsHarness extends ConsumerWidget {
  final VoidCallback onExport;
  const SettingsHarness({super.key, required this.onExport});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: nexaTheme(Brightness.light),
    darkTheme: nexaTheme(Brightness.dark, amoled: ref.watch(amoledProvider)),
    themeMode: ref.watch(themeModeProvider),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => SettingsSheet(onExport: onExport),
            ),
            child: const Text('Open settings'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final name in ['SpaceGrotesk', 'JetBrainsMono', 'MaterialIcons']) {
      await (FontLoader(name)..addFont(
            rootBundle.load(
              name == 'MaterialIcons'
                  ? 'fonts/MaterialIcons-Regular.otf'
                  : 'assets/fonts/$name.ttf',
            ),
          ))
          .load();
    }
    final doc = FontLoader('Roboto');
    for (final face in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
      doc.addFont(rootBundle.load('assets/fonts/Roboto-$face.ttf'));
    }
    await doc.load();
  });
  late ProviderContainer container;
  late PreviewAccount account;
  var exports = 0;
  setUp(() async {
    exports = 0;
    SharedPreferences.setMockInitialValues({'welcomed': true});
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        accountProvider.overrideWith(
          (ref) => account = PreviewAccount(
            ref.read(notesProvider.notifier),
            false,
            ref.read(preferencesProvider),
          ),
        ),
      ],
    );
    await container.read(notesProvider.notifier).load();
    container.read(accountProvider);
  });
  tearDown(() => container.dispose());
  Future<void> launch(
    WidgetTester tester, {
    bool light = false,
    bool app = false,
  }) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (light) {
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(
          key: const ValueKey('visual-capture'),
          child: app
              ? const NexaApp()
              : SettingsHarness(onExport: () => exports++),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
  }

  test('body, metadata, inline-code and button text contrast remains readable for every accent', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
    }

    for (final brightness in Brightness.values) {
      for (final accent in accents.keys) {
        final colors = notePaperTheme(
          accent,
          brightness: brightness,
        ).colorScheme;
        for (final surface in [
          colors.surface,
          colors.surfaceContainerLow,
          colors.surfaceContainer,
          colors.surfaceContainerHigh,
          colors.surfaceContainerHighest,
        ]) {
          expect(
            contrast(colors.onSurface, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$brightness $accent body',
          );
          expect(
            contrast(colors.onSurfaceVariant, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$brightness $accent metadata',
          );
        }
        expect(
          contrast(colors.onPrimary, colors.primary),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness $accent primary',
        );
      }
    }
  });
  for (final light in [false, true]) {
    testWidgetsAtFixedTime(
      'settings panels support appearance switching closing and export ${light ? 'light' : 'dark'}',
      (tester) async {
        await launch(tester, light: light);
        await open(tester);
        expect(find.text('Appearance'), findsOneWidget);
        expect(find.text('Account & backup'), findsNothing);
        await expectLater(
          find.byKey(const ValueKey('visual-capture')),
          matchesGoldenFile('goldens/settings-${light ? 'light' : 'dark'}.png'),
        );
        final mode = light ? 'Dark' : 'Light';
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, mode));
        await tester.tap(find.widgetWithText(ChoiceChip, mode));
        await tester.pumpAndSettle();
        expect(
          container.read(themeModeProvider),
          light ? ThemeMode.dark : ThemeMode.light,
        );
        await tester.ensureVisible(find.byTooltip('Close settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Close settings'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsSheet), findsNothing);
        await open(tester);
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Export all notes as Markdown'));
        await tester.tap(find.text('Export all notes as Markdown'));
        await tester.pumpAndSettle();
        expect(exports, 1);
        expect(find.byType(SettingsSheet), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgetsAtFixedTime(
      'editor overflow and label dialog share the note accent ${light ? 'light' : 'dark'}',
      (tester) async {
        await container
            .read(notesProvider.notifier)
            .put(
              Note(
                title: 'A consistent space',
                color: 'cyan',
                blocks: [NoteBlock.text('Keep the writing quiet.')],
              ),
            );
        await launch(tester, light: light, app: true);
        await tester.tap(find.text('A consistent space'));
        await tester.pumpAndSettle();
        final options = find.byTooltip('Note options');
        await tester.tap(options);
        await tester.pumpAndSettle();
        expect(find.byType(PopupMenuDivider), findsNWidgets(2));
        final grid = find.byKey(const ValueKey('note-options-shortcuts'));
        expect(grid, findsOneWidget);
        final findNote = tester.getCenter(find.text('Find in note'));
        final labels = tester.getCenter(find.text('Edit labels'));
        final reminders = tester.getCenter(find.text('Reminders'));
        final backlinks = tester.getCenter(find.text('Backlinks'));
        expect(findNote.dy, labels.dy);
        expect(reminders.dy, backlinks.dy);
        expect(reminders.dx, findNote.dx);
        expect(backlinks.dx, labels.dx);
        expect(reminders.dy, greaterThan(findNote.dy));
        expect(
          tester.getTopLeft(grid).dy,
          greaterThan(tester.getBottomLeft(options).dy),
        );
        expect(
          tester.getTopLeft(find.text('Version history')).dy,
          greaterThan(tester.getBottomLeft(grid).dy),
        );
        expect(
          tester.getTopLeft(find.text('Version history')).dy,
          lessThan(tester.getTopLeft(find.text('Lock & encrypt')).dy),
        );
        await expectLater(
          find.byKey(const ValueKey('visual-capture')),
          matchesGoldenFile(
            'goldens/note-options-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.text('Edit labels'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('visual-capture')),
          matchesGoldenFile(
            'goldens/labels-dialog-${light ? 'light' : 'dark'}.png',
          ),
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(container.read(notesProvider).single.labels, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgetsAtFixedTime(
    'editor keeps routine sync quiet and exposes errors with retry',
    (tester) async {
      const message = 'The cloud connection was interrupted.';
      await container
          .read(notesProvider.notifier)
          .put(
            Note(
              title: 'A quiet editor',
              labels: ['Studio'],
              blocks: [NoteBlock.text('This is still saved locally.')],
            ),
          );
      await launch(tester, app: true);
      await tester.tap(find.text('A quiet editor'));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(320, 720);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final phase in [
        SyncPhase.syncing,
        SyncPhase.synced,
        SyncPhase.offline,
      ]) {
        account.show(AccountState(phase: phase));
        await tester.pump();
        expect(find.text('Saved'), findsOneWidget);
        expect(find.textContaining('Saved ·'), findsNothing);
        expect(find.text('Sync issue'), findsNothing);
      }

      final title = find.byKey(const ValueKey('note-title'));
      final timestamp = find.byKey(const ValueKey('note-timestamps'));
      final label = find.text('# Studio');
      expect(
        tester.getTopLeft(timestamp).dy - tester.getBottomLeft(title).dy,
        8,
      );
      expect(
        tester.getTopLeft(label).dy,
        greaterThan(tester.getBottomLeft(timestamp).dy),
      );

      account.show(
        const AccountState(phase: SyncPhase.error, message: message),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Sync issue'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      await tester.tap(find.text('Retry sync'));
      await tester.pumpAndSettle();
      expect(account.retries, 1);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Sync issue'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'offline settings expose Retry sync and disable duplicate retry while connecting',
    (tester) async {
      account.show(
        AccountState(
          configured: true,
          user: PreviewUser(),
          phase: SyncPhase.offline,
          message: 'Cloud connection is not confirmed. Notes stay on this device. Tap Retry sync to reconnect.',
        ),
      );
      await launch(tester);
      await open(tester);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Retry sync'), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('visual-capture')),
        matchesGoldenFile('goldens/settings-offline-dark.png'),
      );
      account.show(
        AccountState(
          configured: true,
          user: PreviewUser(),
          phase: SyncPhase.offline,
          retrying: true,
        ),
      );
      await tester.pump();
      expect(find.text('Connecting…'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Connecting…'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Sign out'))
            .onPressed,
        isNull,
      );
      account.show(
        AccountState(
          configured: true,
          user: PreviewUser(),
          phase: SyncPhase.synced,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synced'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'account errors retry and sign-out confirmation remain usable at large text sizes',
    (tester) async {
      account.show(
        AccountState(
          configured: true,
          user: PreviewUser(),
          phase: SyncPhase.error,
          message: 'Cloud updates stopped. Your notes are saved on this device. Retry sync when connected.',
        ),
      );
      await launch(tester);
      await open(tester);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('visual-capture')),
        matchesGoldenFile('goldens/settings-account-dark.png'),
      );
      tester.view.physicalSize = const Size(320, 720);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Retry sync'));
      await tester.tap(find.text('Retry sync'));
      await tester.pumpAndSettle();
      expect(account.retries, 1);
      expect(find.text('Synced'), findsOneWidget);
      await tester.ensureVisible(find.text('Sign out'));
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(account.signOuts, 0);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(account.signOuts, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'system appearance follows platform brightness and onboarding remains scrollable',
    (tester) async {
      await container.read(themeModeProvider.notifier).set(ThemeMode.system);
      await container.read(preferencesProvider).setBool('welcomed', false);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await launch(tester, app: true);
      await expectLater(
        find.byKey(const ValueKey('visual-capture')),
        matchesGoldenFile('goldens/welcome-dark.png'),
      );
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('visual-capture')),
        matchesGoldenFile('goldens/welcome-light.png'),
      );
      tester.view.physicalSize = const Size(320, 720);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start on this device'));
      await tester.tap(find.text('Start on this device'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('search')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
