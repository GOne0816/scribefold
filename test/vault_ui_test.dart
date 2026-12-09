import 'dart:io';
import 'dart:convert';

import 'package:scribefold/features/security/domain/sealed_note.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/security/application/vault_crypto.dart';
import 'package:scribefold/features/security/presentation/access_dialog.dart';
import 'package:scribefold/features/security/presentation/master_lock.dart';
import 'package:scribefold/features/security/application/vault_account.dart';
import 'package:scribefold/features/security/application/vault_remote.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:scribefold/features/settings/account_controller.dart';
import 'package:scribefold/features/security/application/vault_manager.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/images/data/image_files.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;
import 'vault_fixture.dart';

class _Store extends MemoryLocalStore {
  final Directory root;
  _Store(this.root);
  @override
  Directory get directory => root;
  late final _images = ImageFiles(root);
  @override
  ImageFiles get images => _images;
}

void main() {
  late Directory directory;
  late ProviderContainer container;
  late FixtureVaultCrypto crypto;
  late FixtureVaultHistory history;
  const password = 'a private fixture password';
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
    directory = await Directory.systemTemp.createTemp('nexa-vault-ui');
    SharedPreferences.setMockInitialValues({'welcomed': true});
    crypto = FixtureVaultCrypto();
    history = FixtureVaultHistory();
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(_Store(directory)),
        vaultCryptoProvider.overrideWithValue(crypto),
        vaultHistoryProvider.overrideWithValue(() => history),
        vaultAccountProvider.overrideWith(
          (ref) => FixtureVaultAccount(ref.read(accountProvider.notifier)),
        ),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    await container.read(notesProvider.notifier).load('signed-in-fixture');
  });
  tearDown(() async {
    container.dispose();
    if (await directory.exists()) await directory.delete(recursive: true);
  });
  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('vault-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settleIO(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      if (i >= 4 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
  }

  Future<void> reopen(WidgetTester tester) async {
    await tester.tap(find.byType(NoteCard));
    await tester.pumpAndSettle();
    expect(find.text('Unlock note'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      container.read(notesProvider).single.sealed!.version == 2
          ? '2468'
          : password,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await settleIO(tester);
  }

  testWidgetsAtFixedTime(
    'master fingerprint cancellation falls back to PIN without another scan',
    (tester) async {
      crypto.biometricsAvailable = true;
      final note = Note(title: 'Fallback', blocks: [NoteBlock.text('private')]);
      final manager = container.read(vaultManagerProvider);
      await tester.runAsync(() async {
        await container.read(notesProvider.notifier).put(note);
        final grant = await manager.createMaster('2468', true);
        await manager.close(await manager.protectWithMaster(note, grant));
        await grant.close();
      });
      await launch(tester);
      crypto.cancelMasterScan = true;
      await tester.tap(find.byType(NoteCard));
      await settleIO(tester);
      expect(crypto.masterScans, 1);
      expect(find.byKey(const ValueKey('master-pin-input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('master-pin-input')),
        '2468',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      for (var frame = 0; frame < 16; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          find.text('Could not open note', skipOffstage: false),
          findsNothing,
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      await settleIO(tester);
      expect(find.widgetWithText(TextField, note.title), findsOneWidget);
      expect(crypto.masterScans, 1);
      expect(
        crypto.keys.length,
        1,
      ); // Only the note session, no retained master.
      await tester.tap(find.byTooltip('Back'));
      await settleIO(tester);
      expect(crypto.keys, isEmpty);
    },
  );

  testWidgetsAtFixedTime(
    'home selection locks several notes with a single master PIN entry',
    (tester) async {
      final manager = container.read(vaultManagerProvider);
      await tester.runAsync(() async {
        await container
            .read(notesProvider.notifier)
            .put(
              Note(
                title: 'First selection',
                labels: ['Locked group'],
                blocks: [NoteBlock.text('one')],
              ),
            );
        await container
            .read(notesProvider.notifier)
            .put(
              Note(title: 'Second selection', blocks: [NoteBlock.text('two')]),
            );
        final grant = await manager.createMaster('2468', false);
        await grant.close();
      });
      await launch(tester);
      await tester.longPress(find.text('First selection'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second selection'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More selection actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lock notes'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('master-pin-input')),
        '2468',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await settleIO(tester);
      expect(container.read(notesProvider).every((n) => n.isLocked), true);
      expect(find.text('First selection'), findsOneWidget);
      expect(find.text('Second selection'), findsOneWidget);
      final tag = find.widgetWithText(ChoiceChip, 'Locked group');
      await tester.ensureVisible(tag);
      await tester.tap(tag);
      await tester.pumpAndSettle();
      expect(find.text('First selection'), findsOneWidget);
      expect(find.text('Second selection'), findsNothing);
      expect(manager.sessions, isEmpty);
      expect(crypto.keys, isEmpty);
      expect(find.byKey(const ValueKey('home-selection-pill')), findsNothing);
      expect(find.text('Show locked tags'), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'existing device PIN can connect an older note when Google is unavailable',
    (tester) async {
      final manager = container.read(vaultManagerProvider);
      final note = Note(
        title: 'Offline migration',
        labels: ['Offline tag'],
        blocks: [NoteBlock.text('preserved')],
      );
      await tester.runAsync(() async {
        await container.read(notesProvider.notifier).put(note);
        await manager.close(await manager.protectWithPin(note, '1357', false));
        await crypto.forgetCardTags(manager.owner, note.id);
        final master = await manager.createMaster('2468', false);
        await master.close();
      });
      (container.read(vaultAccountProvider) as FixtureVaultAccount).fail = true;
      await launch(tester);
      expect(find.widgetWithText(ChoiceChip, 'Offline tag'), findsNothing);
      await tester.tap(find.byType(NoteCard));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('master-pin-input')),
        '2468',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await settleIO(tester);
      await tester.tap(find.text('Use previous note access'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('unlock-note-secret')),
        '1357',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await settleIO(tester);
      expect(find.widgetWithText(TextField, note.title), findsOneWidget);
      expect(crypto.accesses, isEmpty);
      await tester.tap(find.byTooltip('Back'));
      await settleIO(tester);
      final tag = find.widgetWithText(ChoiceChip, 'Offline tag');
      await tester.ensureVisible(tag);
      await tester.tap(tag);
      await tester.pumpAndSettle();
      expect(tester.widget<NoteCard>(find.byType(NoteCard)).note.id, note.id);
      expect(find.text('# Offline tag'), findsOneWidget);
      expect(container.read(notesProvider).single.labels, isEmpty);
      expect(find.text('Show locked tags'), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(crypto.keys, isEmpty);
    },
  );

  testWidgetsAtFixedTime(
    'master settings keep credential controls in one page',
    (tester) async {
      final manager = container.read(vaultManagerProvider);
      final grant = await manager.createMaster('2468', true);
      await grant.close();
      await launch(tester);
      await tester.tap(find.byTooltip('Settings and account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Master PIN & fingerprint'));
      await tester.tap(find.text('Master PIN & fingerprint'));
      await tester.pumpAndSettle();
      expect(find.text('Change master PIN'), findsOneWidget);
      expect(find.text('Fingerprints'), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('vault-capture')),
        matchesGoldenFile('goldens/master-lock-settings.png'),
      );
      expect(tester.widget<Switch>(find.byType(Switch).last).value, true);
      expect(find.byType(MasterLockSettings), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'fingerprint result waits for app resume before publishing a private session',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      crypto.biometricsAvailable = true;
      final note = Note(
        title: 'Resume fixture',
        blocks: [NoteBlock.text('Private fixture')],
      );
      final manager = container.read(vaultManagerProvider);
      await tester.runAsync(() async {
        await container.read(notesProvider.notifier).put(note);
        final grant = await manager.createMaster('2468', true);
        final session = await manager.protectWithMaster(note, grant);
        await manager.close(session);
        await grant.close();
      });
      await launch(tester);
      crypto.biometricAuthorized = () => tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.tap(find.byType(NoteCard));
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(manager.sessions, isEmpty);
      expect(find.text('Waiting for verification…'), findsOneWidget);
      expect(find.textContaining('Use your fingerprint'), findsNothing);
      expect(find.text('Use PIN'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleIO(tester);
      expect(find.widgetWithText(TextField, note.title), findsOneWidget);
      expect(manager.sessions.values.single.open, true);
      await tester.tap(find.byTooltip('Back'));
      await settleIO(tester);
      await tester.tap(find.text(note.title));
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleIO(tester);
      expect(manager.sessions, isEmpty);
      expect(crypto.keys, isEmpty);
      expect(
        find.text('Unlock interrupted. Keep Scribefold open and try again.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, note.title), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'saved fingerprint option survives temporary unavailability when saving device access',
    (tester) async {
      AccessOptions? options;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  options = await noteAccessOptions(
                    context,
                    status: const VaultAccessStatus(pin: true, biometric: true),
                  );
                },
                child: const Text('Configure'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Configure'));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, true);
      expect(
        find.text('Temporarily unavailable. Use PIN and try again.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('new-note-pin')),
        '2468',
      );
      await tester.enterText(
        find.byKey(const ValueKey('confirm-note-pin')),
        '2468',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save unlock'));
      await tester.pumpAndSettle();
      expect(options!.biometric, true);
    },
  );
  testWidgetsAtFixedTime(
    'configured fingerprint can open a note even when readiness changed after setup',
    (tester) async {
      crypto.biometricsAvailable = true;
      final note = Note(
        title: 'Biometric fixture',
        blocks: [NoteBlock.text('Private fixture')],
      );
      final manager = container.read(vaultManagerProvider);
      await tester.runAsync(() async {
        await container.read(notesProvider.notifier).put(note);
        final grant = await manager.createMaster('2468', true);
        final session = await manager.protectWithMaster(note, grant);
        await manager.close(session);
        await grant.close();
      });
      crypto.biometricsAvailable = false;
      await launch(tester);
      await tester.tap(find.byType(NoteCard));
      await settleIO(tester);
      expect(crypto.masterScans, 1);
      expect(find.widgetWithText(TextField, note.title), findsOneWidget);
      expect(find.text('Unlock note'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await settleIO(tester);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'offline setup keeps the readable note and shows a temporary connection-specific error',
    (tester) async {
      final note = Note(
        title: 'Keep readable',
        blocks: [NoteBlock.text('Original body')],
      );
      await container.read(notesProvider.notifier).put(note);
      history.connectionFailure = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
      );
      final account =
          container.read(vaultAccountProvider) as FixtureVaultAccount;
      await launch(tester);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lock & encrypt'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('new-note-pin')),
        '2468',
      );
      await tester.enterText(
        find.byKey(const ValueKey('confirm-note-pin')),
        '2468',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create master lock'));
      await settleIO(tester);
      expect(find.textContaining('[connection/offline]'), findsOneWidget);
      expect(container.read(notesProvider).single.isLocked, false);
      expect(find.text(note.title), findsOneWidget);
      expect(account.authentications, 0);
      expect(crypto.keys, isEmpty);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.textContaining('[connection/offline]'), findsNothing);
    },
  );
  testWidgetsAtFixedTime(
    'PIN setup validates, hides data, wrong PIN stays closed, Google recovery resets a forgotten PIN',
    (tester) async {
      final note = Note(
        title: 'Private journal',
        color: 'cyan',
        blocks: [NoteBlock.text('A private thought worth keeping.')],
      );
      await container.read(notesProvider.notifier).put(note);
      await launch(tester);
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lock & encrypt'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '12');
      await tester.tap(find.widgetWithText(FilledButton, 'Create master lock'));
      await tester.pumpAndSettle();
      expect(find.text('Enter exactly 4 digits'), findsAtLeastNWidgets(1));
      await tester.enterText(find.byType(TextFormField).first, '2468');
      await tester.enterText(find.byType(TextFormField).last, '2468');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('vault-capture')),
        matchesGoldenFile('goldens/vault-password.png'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create master lock'));
      await settleIO(tester);
      expect(container.read(notesProvider).single.isLocked, true);
      expect(find.text('Encrypted'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text(note.title), findsOneWidget);
      expect(find.widgetWithText(TextField, note.title), findsNothing);
      await expectLater(
        find.byKey(const ValueKey('vault-capture')),
        matchesGoldenFile('goldens/vault-home.png'),
      );
      await tester.tap(find.text(note.title));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '0000');
      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await settleIO(tester);
      expect(
        find.text(
          'Could not verify master PIN. Check the PIN, wait if needed, or recover with Google.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, note.title), findsNothing);
      await tester.tap(find.text('Forgot PIN? Recover with Google'));
      await settleIO(tester);
      expect(find.text('Create master PIN'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('new-note-pin')),
        '8642',
      );
      await tester.enterText(
        find.byKey(const ValueKey('confirm-note-pin')),
        '8642',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create master lock'));
      await settleIO(tester);
      expect(find.widgetWithText(TextField, note.title), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgetsAtFixedTime(
    'background relocks note and dismisses private history above editor',
    (tester) async {
      final note = Note(
        title: 'Private background',
        blocks: [NoteBlock.text('Secret content')],
      );
      await container.read(notesProvider.notifier).put(note);
      final manager = container.read(vaultManagerProvider);
      VaultSession? protected;
      Object? failure;
      manager
          .protect(note, password)
          .then(
            (value) {
              protected = value;
            },
            onError: (Object e) {
              failure = e;
            },
          );
      for (var i = 0; i < 200 && protected == null && failure == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(failure, isNull);
      expect(protected, isNotNull);
      var closed = false;
      manager
          .close(protected!)
          .then<void>(
            (_) {
              closed = true;
            },
            onError: (Object e) {
              failure = e;
            },
          );
      for (var i = 0; i < 200 && !closed && failure == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(failure, isNull);
      expect(closed, true);
      await launch(tester);
      await reopen(tester);
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Version history'));
      await tester.pumpAndSettle();
      expect(find.text('Encrypted version history'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(manager.obscured, true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      for (var i = 0; i < 100 && manager.obscured; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(manager.sessions, isEmpty);
      expect(find.text('Encrypted version history'), findsNothing);
      expect(find.text(note.title), findsOneWidget);
      expect(find.widgetWithText(TextField, note.title), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgetsAtFixedTime(
      'Locked folder shows active and archived protected notes only ${mode.name}',
      (tester) async {
        await container.read(themeModeProvider.notifier).set(mode);
        final sealed = SealedNote(
          salt: base64Encode(List.filled(16, 1)),
          payload: base64Encode(List.filled(28, 2)),
        );
        final controller = container.read(notesProvider.notifier);
        final active = Note(
          id: 'locked-active',
          sealed: sealed.withLabel('Union Bank card'),
          isPinned: true,
          blocks: [],
        );
        final archived = Note(
          id: 'locked-archived',
          sealed: sealed.withLabel('Travel documents'),
          isArchived: true,
          blocks: [],
        );
        await controller.put(active);
        await controller.put(archived);
        await controller.put(
          Note(id: 'locked-trash', sealed: sealed, isDeleted: true, blocks: []),
        );
        await controller.put(
          Note(
            title: 'Visible normal note',
            blocks: [NoteBlock.text('Public text')],
          ),
        );
        await launch(tester);
        await openLibraryFolder(tester, 'Locked');
        await tester.pumpAndSettle();
        expect(find.text('Locked notes'), findsWidgets);
        final cards = tester
            .widgetList<NoteCard>(find.byType(NoteCard))
            .toList();
        expect(cards.map((c) => c.note.id).toSet(), {
          'locked-active',
          'locked-archived',
        });
        expect(find.byTooltip('Create a note'), findsNothing);
        expect(find.text('Public text'), findsNothing);
        await expectLater(
          find.byKey(const ValueKey('vault-capture')),
          matchesGoldenFile('goldens/locked-folder-${mode.name}.png'),
        );
        tester.view.physicalSize = const Size(320, 820);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const ValueKey('vault-capture')),
          matchesGoldenFile('goldens/locked-names-small-${mode.name}.png'),
        );
        expect(tester.takeException(), isNull);
        tester.view.physicalSize = const Size(420, 920);
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        await tester.pumpAndSettle();
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is NoteCard && w.note.id == active.id,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Unlock note'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        await tester.longPress(
          find.byWidgetPredicate(
            (w) => w is NoteCard && w.note.id == archived.id,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('More selection actions'));
        await tester.pumpAndSettle();
        expect(find.text('Lock notes'), findsNothing);
        expect(find.text('Labels'), findsNothing);
        expect(find.text('Resize cards'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Unarchive'));
        await tester.pumpAndSettle();
        expect(
          controller.notes.firstWhere((n) => n.id == archived.id).isArchived,
          false,
        );
        expect(
          controller.notes.firstWhere((n) => n.id == archived.id).isLocked,
          true,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgetsAtFixedTime(
    'Locked names are visible and searchable without decrypting contents',
    (tester) async {
      final sealed = SealedNote(
        salt: base64Encode(List.filled(16, 1)),
        payload: base64Encode(List.filled(28, 2)),
      );
      final notes = container.read(notesProvider.notifier);
      await notes.put(
        Note(
          id: 'bank-name',
          sealed: sealed.withLabel('Union Bank card'),
          blocks: [],
        ),
      );
      await notes.put(
        Note(
          id: 'travel-name',
          sealed: sealed.withLabel('Travel documents'),
          blocks: [],
        ),
      );
      await launch(tester);
      await openLibraryFolder(tester, 'Locked');
      await tester.pumpAndSettle();
      expect(find.text('Union Bank card'), findsOneWidget);
      expect(find.text('Travel documents'), findsOneWidget);
      final search = find.byKey(const ValueKey('search'));
      expect(tester.widget<TextField>(search).readOnly, false);
      await tester.enterText(search, 'union bank');
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<NoteCard>(find.byType(NoteCard))
            .map((c) => c.note.id),
        ['bank-name'],
      );
      expect(container.read(vaultManagerProvider).sessions, isEmpty);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteCard), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'Locked tags are visible and filter automatically across folders and app resume',
    (tester) async {
      final notes = container.read(notesProvider.notifier);
      final manager = container.read(vaultManagerProvider);
      final first = Note(
        id: 'locked-tag-first',
        labels: ['Travel'],
        blocks: [NoteBlock.text('Private first body')],
      );
      final second = Note(
        id: 'locked-tag-second',
        title: 'Account reference',
        labels: ['Accounts'],
        isArchived: true,
        blocks: [NoteBlock.text('Private second body')],
      );
      await tester.runAsync(() async {
        final grant = await manager.createMaster('2468', false);
        try {
          for (final note in [first, second]) {
            await notes.put(note);
            await manager.close(
              await manager.protectWithMaster(note, grant, showLabel: true),
            );
          }
        } finally {
          await grant.close();
        }
        final untitled = notes.notes.firstWhere((note) => note.id == first.id);
        expect(untitled.sealed!.label, isNull);
        await notes.put(
          untitled.copyWith(
            sealed: untitled.sealed!.withLabel('Untitled note'),
          ),
        );
      });
      await launch(tester);
      await openLibraryFolder(tester, 'Locked');
      expect(find.text('Untitled note'), findsNothing);
      expect(find.text('Locked note'), findsNothing);
      expect(find.text('Account reference'), findsOneWidget);
      expect(find.text('Show tags'), findsNothing);
      expect(find.byKey(const ValueKey('master-pin-input')), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Travel'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Accounts'), findsOneWidget);
      expect(find.text('# Travel'), findsOneWidget);
      expect(find.text('# Accounts'), findsOneWidget);
      expect(find.text('Private first body'), findsNothing);
      expect(manager.sessions, isEmpty);
      expect(
        notes.notes.every((note) => (note.toJson()['labels'] as List).isEmpty),
        isTrue,
      );
      final accounts = find.widgetWithText(ChoiceChip, 'Accounts');
      await tester.ensureVisible(accounts);
      await tester.tap(accounts);
      await tester.pumpAndSettle();
      expect(tester.widget<NoteCard>(find.byType(NoteCard)).note.id, second.id);
      await openLibraryFolder(tester, 'Archive');
      expect(find.widgetWithText(ChoiceChip, 'Travel'), findsNothing);
      expect(accounts, findsOneWidget);
      await tester.tap(accounts);
      await tester.pumpAndSettle();
      expect(tester.widget<NoteCard>(find.byType(NoteCard)).note.id, second.id);
      await tester.tap(find.byTooltip('Back to notes'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'Travel'), findsOneWidget);
      expect(accounts, findsNothing);
      await openLibraryFolder(tester, 'Locked');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(accounts, findsOneWidget);
      expect(find.text('# Travel'), findsOneWidget);
      expect(find.byType(NoteCard), findsNWidgets(2));
      expect(find.text('Show tags'), findsNothing);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      expect(crypto.secure, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgetsAtFixedTime(
    'empty Locked folder gives lock guidance without creating a plain note',
    (tester) async {
      await launch(tester);
      tester.view.physicalSize = const Size(320, 720);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openLibraryFolder(tester, 'Locked');
      await tester.pumpAndSettle();
      expect(find.text('No locked notes yet'), findsOneWidget);
      expect(find.byTooltip('Create a note'), findsNothing);
      expect(container.read(notesProvider), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
