import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:scribefold/features/security/application/vault_foreground.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/features/security/application/vault_crypto.dart';
import 'package:scribefold/features/security/application/vault_account.dart';
import 'package:scribefold/features/security/application/vault_remote.dart';
import 'package:scribefold/features/security/application/vault_failure.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:scribefold/features/settings/account_controller.dart';
import 'package:scribefold/features/security/application/vault_manager.dart';
import 'package:scribefold/features/security/domain/sealed_note.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/firestore_note_codec.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_template.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/images/domain/note_image.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'vault_fixture.dart';
import 'note_details_test.dart' show sampleDetails;
import 'table_calculations_test.dart' show calculationTable;

import 'package:scribefold/features/notes/domain/table_calculations.dart';

class _Store extends LocalStore {
  bool fail = false;
  _Store(super.directory);
  @override
  Future<void> write(String owner, Iterable<Note> notes, Set<String> pending) {
    if (fail) throw const FileSystemException('Disk full');
    return super.write(owner, notes, pending);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late _Store store;
  late ProviderContainer container;
  late FixtureVaultCrypto crypto;
  late FixtureVaultHistory history;
  late VaultManager manager;
  late NoteImage photo;
  late Uint8List bytes;
  const password = 'a private fixture password';
  Future<ProviderContainer> open(_Store store) async {
    final value = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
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
    await value.read(notesProvider.notifier).load();
    return value;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcomed': true});
    directory = await Directory.systemTemp.createTemp('nexa-vault');
    store = _Store(directory);
    crypto = FixtureVaultCrypto();
    history = FixtureVaultHistory();
    container = await open(store);
    manager = container.read(vaultManagerProvider);
    bytes = await File('test/fixtures/image-block.jpg').readAsBytes();
    photo = NoteImage(
      id: sha256.convert(bytes).toString(),
      width: 600,
      height: 340,
      byteLength: bytes.length,
    );
  });
  tearDown(() async {
    container.dispose();
    if (await directory.exists()) await directory.delete(recursive: true);
  });
  Note fixture() => Note(
    title: 'Private banking ideas',
    labels: ['secret-label'],
    color: 'cyan',
    blocks: [
      NoteBlock.text('private body words'),
      NoteBlock(
        kind: BlockKind.login,
        login: const LoginDetails(
          platform: 'Secret platform',
          account: 'fixture@example.com',
          password: 'test-secret-value',
        ),
      ),
      NoteBlock(kind: BlockKind.image, image: photo),
    ],
  );
  Future<void> seed(Note note) async {
    await store.images.write('guest', photo, bytes);
    await container.read(notesProvider.notifier).put(note);
  }

  test(
    'visible locked names round-trip while body and tags remain encrypted',
    () async {
      final note = fixture();
      await seed(note);
      final session = await manager.protect(note, password, showLabel: true);
      final locked = container.read(notesProvider).single;
      expect(locked.displayTitle, note.title);
      expect(locked.title, isEmpty);
      expect(locked.labels, isEmpty);
      final wire = firestoreNoteData(locked);
      expect(Note.fromJson(wire).displayTitle, note.title);
      final disk = await File('${directory.path}/notes_guest.json')
          .readAsString();
      expect(disk, contains(note.title));
      for (final secret in [
        'private body words',
        'secret-label',
        'test-secret-value',
        'fixture@example.com',
      ]) {
        expect(disk, isNot(contains(secret)));
      }
      await manager.close(session);
      final reopened = await manager.unlock(locked, password);
      await reopened.save(
        reopened.current.copyWith(title: 'Updated card name'),
      );
      expect(
        container.read(notesProvider).single.displayTitle,
        'Updated card name',
      );
      await manager.close(reopened);
      container.dispose();
      container = await open(store);
      manager = container.read(vaultManagerProvider);
      expect(
        container.read(notesProvider).single.displayTitle,
        'Updated card name',
      );
      final restored = await manager.unlock(
        container.read(notesProvider).single,
        password,
      );
      expect(restored.current.labels, note.labels);
      expect(restored.current.blocks[1].login!.password, 'test-secret-value');
      await manager.close(restored);
    },
  );

  test('legacy name publication keeps ciphertext unchanged and skips stale envelopes', () async {
    final note = fixture();
    await seed(note);
    final protected = await manager.protect(note, password);
    await manager.close(protected);
    final notes = container.read(notesProvider.notifier);
    final locked = notes.notes.single;
    expect(locked.displayTitle, 'Locked note');
    final opened = await manager.unlock(locked, password);
    await opened.revealCardName();
    expect(notes.notes.single.displayTitle, note.title);
    expect(notes.notes.single.sealed!.payload, locked.sealed!.payload);
    expect(notes.notes.single.sealed!.salt, locked.sealed!.salt);
    expect(notes.history.versions(note.id), isEmpty);
    final stamp = notes.notes.single.updatedAt;
    await opened.revealCardName();
    expect(notes.notes.single.updatedAt, stamp);
    await manager.close(opened);
    final fresh = await manager.unlock(notes.notes.single, password);
    final replacement = notes.notes.single.copyWith(
      sealed: SealedNote(
        salt: locked.sealed!.salt,
        payload: base64Encode(List.filled(28, 3)),
      ),
    );
    await notes.put(replacement);
    await fresh.revealCardName();
    expect(notes.notes.single.sealed!.payload, replacement.sealed!.payload);
    expect(notes.notes.single.sealed!.label, isNull);
    await manager.close(fresh);
  });

  test('one master protects multiple independent notes and PIN changes preserve every wrapper', () async {
    await container.read(notesProvider.notifier).load('master-owner');
    final grant = await manager.createMaster('2468', true);
    final notes = [
      Note(title: 'One', blocks: [NoteBlock.text('first secret')]),
      Note(title: 'Two', blocks: [NoteBlock.text('second secret')]),
    ];
    for (final n in notes) {
      await container.read(notesProvider.notifier).put(n);
      await manager.close(await manager.protectWithMaster(n, grant));
    }
    final locked = container.read(notesProvider).toList();
    final payloads = locked.map((n) => n.sealed!.payload).toList();
    await manager.changeMaster(grant, '8642', true);
    await grant.close();
    await expectLater(manager.masterPin('2468'), throwsStateError);
    final changed = await manager.masterPin('8642');
    for (final n in locked) {
      final session = await manager.unlockWithMaster(n, changed);
      expect(
        session.current.title,
        notes.firstWhere((v) => v.id == n.id).title,
      );
      await manager.close(session);
    }
    expect(
      container.read(notesProvider).map((n) => n.sealed!.payload),
      payloads,
    );
    await changed.close();
    expect(crypto.keys, isEmpty);
  });

  test('existing per-note access migrates only after Google verification and preserves ciphertext', () async {
    await container.read(notesProvider.notifier).load('master-owner');
    final note = Note(
      title: 'Existing',
      blocks: [NoteBlock.text('unchanged content')],
    );
    await container.read(notesProvider.notifier).put(note);
    await manager.close(await manager.protectWithPin(note, '1357', true));
    final locked = container.read(notesProvider).single;
    final grant = await manager.createMaster('2468', false);
    final account = container.read(vaultAccountProvider) as FixtureVaultAccount;
    final before = account.authentications;
    final opened = await manager.unlockWithMaster(locked, grant);
    expect(account.authentications, before + 1);
    expect(account.forced.last, true);
    expect(opened.current.title, note.title);
    expect(crypto.accesses, isEmpty);
    expect(
      container.read(notesProvider).single.sealed!.payload,
      locked.sealed!.payload,
    );
    await manager.close(opened);
    await grant.close();
    final pin = await manager.masterPin('2468');
    await manager.close(await manager.unlockWithMaster(locked, pin));
    expect(
      account.authentications,
      before + 1,
    ); // Local repeat needs no Google.
    await pin.close();
    expect(crypto.keys, isEmpty);
  });

  test('Google migration verification is reused across notes but resets with a new master key', () async {
    await container.read(notesProvider.notifier).load('master-owner');
    final notes = [Note(title: 'Old one'), Note(title: 'Old two')];
    for (final note in notes) {
      await container.read(notesProvider.notifier).put(note);
      await manager.close(await manager.protectWithPin(note, '1357', false));
    }
    final locked = container.read(notesProvider).toList();
    final grant = await manager.createMaster('2468', false);
    await manager.close(await manager.unlockWithMaster(locked.first, grant));
    final account = container.read(vaultAccountProvider) as FixtureVaultAccount;
    expect(account.forced.last, true);
    await grant.close();
    final next = await manager.masterPin('2468');
    await manager.close(await manager.unlockWithMaster(locked.last, next));
    expect(account.forced.last, false);
    await next.close();
    final reset = await manager.createMaster('8642', false);
    expect(
      await crypto.masterRecoveryVerified(reset.handle, reset.owner),
      false,
    );
    await reset.close();
    expect(crypto.keys, isEmpty);
  });

  test('Google reset reconnects existing notes without losing encrypted history or keys', () async {
    await container.read(notesProvider.notifier).load('master-owner');
    final note = Note(title: 'Recovery', blocks: [NoteBlock.text('keep this')]);
    await container.read(notesProvider.notifier).put(note);
    final first = await manager.createMaster('2468', false);
    await manager.close(await manager.protectWithMaster(note, first));
    await first.close();
    final locked = container.read(notesProvider).single;
    final identity = await manager.verifyMasterRecovery();
    final reset = await manager.createMaster('8642', false, recovery: identity);
    final opened = await manager.unlockWithMaster(locked, reset);
    expect(opened.current.preview, 'keep this');
    expect(
      container.read(notesProvider).single.sealed!.payload,
      locked.sealed!.payload,
    );
    await manager.close(opened);
    await reset.close();
    expect(crypto.keys, isEmpty);
  });

  test(
    'previous password connects a local note offline and retains that password',
    () async {
      final notes = container.read(notesProvider.notifier);
      await notes.load('master-owner');
      final note = Note(title: 'Older note', labels: ['Travel']);
      await notes.put(note);
      await manager.close(
        await manager.protect(note, 'original fixture password'),
      );
      final locked = notes.notes.single;
      final account =
          container.read(vaultAccountProvider) as FixtureVaultAccount;
      account.fail = true;
      final grant = await manager.createMaster('2468', false);
      final opened = await manager.unlock(locked, 'original fixture password');
      await manager.connectAfterUnlock(opened, grant);
      await manager.close(opened);
      expect(account.authentications, 0);
      expect(notes.notes.single.toJson(), locked.toJson());
      expect((await crypto.readCardTags(grant.owner))[locked.id]!.skip(1), [
        'Travel',
      ]);
      await manager.close(await manager.unlockWithMaster(locked, grant));
      await manager.close(
        await manager.unlock(locked, 'original fixture password'),
      );
      await grant.close();
      expect(crypto.keys, isEmpty);
    },
  );

  test('verified Google recovery opens the note even if saving a new wrapper fails', () async {
    final notes = container.read(notesProvider.notifier);
    await notes.load('master-owner');
    final note = Note(
      title: 'Recovered note',
      blocks: [NoteBlock.text('Keep this')],
    );
    await notes.put(note);
    final grant = await manager.createMaster('2468', false);
    await manager.close(await manager.protectWithMaster(note, grant));
    final locked = notes.notes.single;
    crypto.masterNotes.clear();
    crypto.failMasterWrap = true;
    crypto.failMasterVerificationMarker = true;
    final opened = await manager.unlockWithMaster(locked, grant);
    expect(opened.current.preview, 'Keep this');
    expect(notes.notes.single.toJson(), locked.toJson());
    await manager.close(opened);
    await grant.close();
    expect(crypto.keys, isEmpty);
  });

  test('failed migration preserves original PIN access and closes recovered handles', () async {
    await container.read(notesProvider.notifier).load('master-owner');
    final note = Note(title: 'Old PIN', blocks: [NoteBlock.text('preserve')]);
    await container.read(notesProvider.notifier).put(note);
    await manager.close(await manager.protectWithPin(note, '1357', false));
    final locked = container.read(notesProvider).single;
    final grant = await manager.createMaster('2468', false);
    crypto.failBackup = true;
    await expectLater(
      manager.unlockWithMaster(locked, grant),
      throwsStateError,
    );
    expect(manager.sessions, isEmpty);
    expect(crypto.masterNotes, isEmpty);
    expect(crypto.accesses, isNotEmpty);
    crypto.failBackup = false;
    await manager.close(await manager.unlockPin(locked, '1357'));
    await grant.close();
    expect(crypto.keys, isEmpty);
  });

  test('master capabilities revoke on real backgrounding and reject account changes', () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await container.read(notesProvider.notifier).load('master-owner');
    final grant = await manager.createMaster('2468', false);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(grant.open, false);
    expect(grant.check, throwsA(isA<VaultUnlockInterrupted>()));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final again = await manager.masterPin('2468');
    await container.read(notesProvider.notifier).load('other-owner');
    expect(again.check, throwsStateError);
    await again.close();
    expect(crypto.keys, isEmpty);
  });

  test('failed recovery backup leaves plain note readable during master bulk protection', () async {
    await container.read(notesProvider.notifier).load('master-owner');
    final note = Note(title: 'Readable', blocks: [NoteBlock.text('original')]);
    await container.read(notesProvider.notifier).put(note);
    final grant = await manager.createMaster('2468', false);
    crypto.failBackup = true;
    await expectLater(
      manager.protectWithMaster(note, grant),
      throwsA(isA<VaultSetupFailure>()),
    );
    expect(container.read(notesProvider).single.isLocked, false);
    expect(container.read(notesProvider).single.preview, 'original');
    expect(crypto.masterNotes, isEmpty);
    await grant.close();
    expect(crypto.keys, isEmpty);
  });

  test(
    'calculation and internal note links survive locking and restart',
    () async {
      final note = Note(
        title: 'Private calculation',
        blocks: [
          NoteBlock.text('(1250 + 350) × 2', kind: BlockKind.calculation),
          NoteBlock(
            delta: [
              {
                'insert': 'Related note',
                'attributes': {'link': 'nexa://note/synthetic-target'},
              },
              {'insert': '\n'},
            ],
          ),
        ],
      );
      await container.read(notesProvider.notifier).put(note);
      final session = await manager.protect(note, password);
      final locked = container.read(notesProvider).single;
      expect(() => NoteTemplate.capture(locked, 'Forbidden'), throwsStateError);
      final disk = await File('${directory.path}/notes_guest.json')
          .readAsString();
      expect(disk, isNot(contains('(1250 + 350)')));
      expect(disk, isNot(contains('synthetic-target')));
      await manager.close(session);
      container.dispose();
      container = await open(_Store(directory));
      manager = container.read(vaultManagerProvider);
      final restored = await manager.unlock(
        container.read(notesProvider).single,
        password,
      );
      expect(restored.current.blocks.first.kind, BlockKind.calculation);
      expect(restored.current.blocks.first.text, '(1250 + 350) × 2');
      expect(
        restored.current.blocks.last.delta.first['attributes']['link'],
        'nexa://note/synthetic-target',
      );
      await manager.close(restored);
    },
  );

  test('Details labels and values survive locking/restart without plaintext on disk', () async {
    final details = sampleDetails(name: 'Private card');
    final note = Note(
      title: 'Private details',
      blocks: [NoteBlock(kind: BlockKind.details, details: details)],
    );
    await container.read(notesProvider.notifier).put(note);
    final session = await manager.protect(note, password);
    final stored = await File('${directory.path}/notes_guest.json')
        .readAsString();
    expect(stored, isNot(contains(details.name)));
    for (final row in details.rows) {
      expect(stored, isNot(contains(row.value)));
    }
    expect(
      noteMarkdown(container.read(notesProvider).single),
      isNot(contains(details.rows.first.value)),
    );
    await manager.close(session);
    container.dispose();
    container = await open(_Store(directory));
    manager = container.read(vaultManagerProvider);
    final restored = await manager.unlock(
      container.read(notesProvider).single,
      password,
    );
    expect(restored.current.blocks.single.details!.toJson(), details.toJson());
    await manager.close(restored);
  });

  test('closing an old account session preserves another account with the same note ID', () async {
    final note = fixture();
    await seed(note);
    final previous = await manager.protect(note, password);
    final locked = container.read(notesProvider).single;
    final controller = container.read(notesProvider.notifier);
    await controller.load('another-owner');
    await controller.merge([locked]);
    final current = await manager.unlock(locked, password);
    expect(manager.session('guest', note.id), same(previous));
    expect(manager.session('another-owner', note.id), same(current));
    await manager.close(previous);
    expect(manager.session('guest', note.id), isNull);
    expect(manager.session('another-owner', note.id), same(current));
    expect(crypto.keys.containsKey(current.handle), true);
    await manager.close(current);
    expect(manager.sessions, isEmpty);
  });
  test('locking encrypts title body labels photos and retained history on disk, then restores after restart', () async {
    final note = fixture();
    await seed(note);
    final before = note.copyWith(title: 'Older private title');
    container
        .read(notesProvider.notifier)
        .history
        .record(before, note.updatedAt + 1, RevisionReason.automatic);
    final session = await manager.protect(note, password);
    final locked = container.read(notesProvider).single;
    expect(locked.isLocked, true);
    expect(locked.isEmpty, false);
    expect(locked.title, '');
    expect(locked.labels, isEmpty);
    expect(locked.blocks, isEmpty);
    expect(locked.images.single.encrypted, true);
    expect(
      container.read(notesProvider.notifier).history.versions(note.id),
      isEmpty,
    );
    final text = await File('${directory.path}/notes_guest.json')
        .readAsString();
    final history = await File('${directory.path}/history_guest.json')
        .readAsString();
    for (final secret in [
      'Private banking',
      'private body words',
      'secret-label',
      'fixture@example.com',
      'test-secret-value',
      'Older private',
    ]) {
      expect('$text$history', isNot(contains(secret)));
    }
    expect(await store.images.file('guest', photo).exists(), false);
    final temporary = (await session.image(photo)).path;
    expect(await File(temporary).readAsBytes(), bytes);
    await manager.close(session);
    expect(await File(temporary).exists(), false);
    expect(crypto.keys, isEmpty);
    container.dispose();
    container = await open(_Store(directory));
    manager = container.read(vaultManagerProvider);
    final restored = await manager.unlock(
      container.read(notesProvider).single,
      password,
    );
    expect(restored.current.title, note.title);
    expect(restored.current.labels, note.labels);
    expect(restored.current.blocks[1].login!.password, 'test-secret-value');
    expect(restored.history.single.applyTo(note).title, before.title);
    expect(await (await restored.image(photo)).readAsBytes(), bytes);
    expect(
      noteMarkdown(container.read(notesProvider).single),
      isNot(contains('test-secret-value')),
    );
    await manager.close(restored);
  });
  test(
    'an image finishing after lock cannot recreate a private JPEG cache',
    () async {
      final note = fixture();
      await seed(note);
      await manager.close(await manager.protect(note, password));
      final session = await manager.unlock(
        container.read(notesProvider).single,
        password,
      );
      final gate = Completer<void>();
      crypto.nextImageDecrypt = gate;
      final result = expectLater(
        session.image(photo),
        throwsA(isA<StateError>()),
      );
      for (var i = 0; i < 200 && crypto.nextImageDecrypt != null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(crypto.nextImageDecrypt, isNull);
      await manager.close(session);
      gate.complete();
      await result;
      final temporary = Directory('${directory.path}/vault-temporary');
      expect(
        await temporary
            .list(recursive: true)
            .where((f) => f.path.endsWith('.jpg'))
            .toList(),
        isEmpty,
      );
    },
  );

  test('local-only encrypted images migrate to a signed-in workspace with the same password', () async {
    final note = fixture();
    await seed(note);
    await manager.close(await manager.protect(note, password));
    final locked = container.read(notesProvider).single;
    await store.images.copyWorkspace('guest', 'signed-in-fixture');
    final controller = container.read(notesProvider.notifier);
    await controller.load('signed-in-fixture');
    await controller.merge([locked]);
    final session = await manager.unlock(
      container.read(notesProvider).single,
      password,
    );
    expect(session.current.title, note.title);
    expect(await (await session.image(photo)).readAsBytes(), bytes);
    await manager.close(session);
  });

  test('random-key notes unlock with PIN or fingerprint, and fresh Google restores after device-key loss', () async {
    final controller = container.read(notesProvider.notifier);
    await controller.load('owner-fixture');
    final note = fixture();
    await store.images.write(controller.owner, photo, bytes);
    await controller.put(note);
    final session = await manager.protectWithPin(note, '2468', true);
    final locked = controller.notes.single;
    expect(locked.sealed!.version, 2);
    expect(locked.sealed!.googleRecovery, true);
    expect(jsonEncode(locked.toJson()), isNot(contains('2468')));
    await manager.close(session);
    await expectLater(
      manager.unlock(locked, '2468'),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      manager.unlockPin(locked, '0000'),
      throwsA(isA<StateError>()),
    );
    final pin = await manager.unlockPin(locked, '2468');
    expect(pin.current.title, note.title);
    await manager.close(pin);
    final bio = await manager.unlockBiometric(locked);
    expect(bio.current.title, note.title);
    await manager.close(bio);
    crypto.accesses.clear();
    await expectLater(
      manager.unlockPin(locked, '2468'),
      throwsA(isA<StateError>()),
    );
    final restored = await manager.recover(locked);
    expect(restored.current.title, note.title);
    expect(await (await restored.image(photo)).readAsBytes(), bytes);
    await manager.resetDeviceAccess(restored, '8642', false);
    await manager.close(restored);
    final reopened = await manager.unlockPin(locked, '8642');
    expect(reopened.current.title, note.title);
    await manager.close(reopened);
  });
  test('a failed recovery backup leaves the original note readable and no quick-unlock key', () async {
    final controller = container.read(notesProvider.notifier);
    await controller.load('owner-fixture');
    final note = Note(
      title: 'Must remain readable',
      blocks: [NoteBlock.text('Original')],
    );
    await controller.put(note);
    crypto.failBackup = true;
    await expectLater(
      manager.protectWithPin(note, '2468', false),
      throwsA(
        isA<VaultSetupFailure>().having(
          (e) => e.stage,
          'stage',
          VaultStage.recovery,
        ),
      ),
    );
    expect(controller.notes.single.isLocked, false);
    expect(controller.notes.single.title, note.title);
    expect(crypto.keys, isEmpty);
    expect(crypto.accesses, isEmpty);
    expect(manager.sessions, isEmpty);
  });

  test(
    'offline preflight never prompts Google or creates encryption keys',
    () async {
      final controller = container.read(notesProvider.notifier);
      await controller.load('owner-fixture');
      final note = Note(
        title: 'Still readable',
        blocks: [NoteBlock.text('Original')],
      );
      await controller.put(note);
      history.connectionFailure = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
      );
      final account =
          container.read(vaultAccountProvider) as FixtureVaultAccount;
      await expectLater(
        manager.protectWithPin(note, '2468', false),
        throwsA(
          isA<VaultSetupFailure>().having((e) => e.code, 'code', 'offline'),
        ),
      );
      expect(account.authentications, 0);
      expect(crypto.keys, isEmpty);
      expect(crypto.backups, isEmpty);
      expect(controller.notes.single.title, note.title);
      expect(controller.notes.single.isLocked, false);
    },
  );

  test('changing a backed-up PIN is offline and does not authenticate Google again', () async {
    final controller = container.read(notesProvider.notifier);
    await controller.load('owner-fixture');
    final note = Note(title: 'Private', blocks: [NoteBlock.text('Keep')]);
    await controller.put(note);
    final session = await manager.protectWithPin(note, '2468', false);
    final account = container.read(vaultAccountProvider) as FixtureVaultAccount;
    expect(account.forced, [false]);
    crypto.failBackup = true;
    account.fail = true;
    await manager.configureAccess(session, '8642', false);
    expect(account.authentications, 1);
    final locked = controller.notes.single;
    await manager.close(session);
    final opened = await manager.unlockPin(locked, '8642');
    expect(opened.current.title, note.title);
    await manager.close(opened);
  });
  test('legacy password migration keeps history and the original password while adding PIN and recovery', () async {
    final controller = container.read(notesProvider.notifier);
    await controller.load('owner-fixture');
    final note = Note(
      title: 'Legacy',
      blocks: [NoteBlock.text('Keep this document')],
    );
    await controller.put(note);
    controller.history.record(
      note.copyWith(title: 'Earlier'),
      note.updatedAt + 1,
      RevisionReason.automatic,
    );
    final session = await manager.protect(note, password);
    await manager.configureAccess(session, '2468', false);
    final migrated = controller.notes.single;
    expect(migrated.sealed!.version, 1);
    expect(migrated.sealed!.googleRecovery, true);
    await manager.close(session);
    final old = await manager.unlock(migrated, password);
    expect(old.history.single.applyTo(note).title, 'Earlier');
    await manager.close(old);
    crypto.accesses.clear();
    final recovered = await manager.recover(migrated);
    expect(recovered.current.title, 'Legacy');
    await manager.close(recovered);
  });

  test('wrong password, swapped note identity and tampered ciphertext never release content or leave keys', () async {
    final note = fixture();
    await seed(note);
    await manager.close(await manager.protect(note, password));
    final locked = container.read(notesProvider).single;
    await expectLater(
      manager.unlock(locked, 'incorrect password'),
      throwsFormatException,
    );
    expect(manager.sessions, isEmpty);
    expect(crypto.keys, isEmpty);
    final copy = Note.fromJson({...locked.toJson(), 'id': 'different-note'});
    await expectLater(manager.unlock(copy, password), throwsFormatException);
    final changed = base64Decode(locked.sealed!.payload)..[20] ^= 1;
    final damaged = locked.copyWith(
      sealed: SealedNote(
        salt: locked.sealed!.salt,
        payload: base64Encode(changed),
        images: locked.sealed!.images,
      ),
    );
    await expectLater(manager.unlock(damaged, password), throwsFormatException);
    expect(crypto.keys, isEmpty);
    expect(container.read(notesProvider).single.isLocked, true);
  });
  test('stale plaintext cannot replace ciphertext; only the current unlock receipt allows removal', () async {
    final note = fixture();
    await seed(note);
    final session = await manager.protect(note, password);
    final locked = container.read(notesProvider).single;
    final stale = note.copyWith(updatedAt: locked.updatedAt + 100000);
    expect(newest(stale, locked).isLocked, true);
    expect(newest(locked, stale).isLocked, true);
    expect(newest(locked, stale).updatedAt, stale.updatedAt + 1);
    final removed = stale.copyWith(unlockProof: locked.sealed!.salt);
    expect(newest(removed, locked).isLocked, false);
    await manager.close(session);
  });
  test('failed first lock retains its key and draft until durable storage can retry', () async {
    final note = fixture();
    await seed(note);
    final controller = container.read(notesProvider.notifier);
    controller.history.record(
      note.copyWith(title: 'Retained older title'),
      note.updatedAt + 1,
      RevisionReason.automatic,
    );
    await controller.persist();
    final journal = await File('${directory.path}/history_guest.json')
        .readAsString();
    store.fail = true;
    VaultSession? retained;
    try {
      await manager.protect(note, password);
      fail('Save failure was swallowed');
    } on VaultProtectionException catch (error) {
      retained = error.session;
    }
    expect(
      await File('${directory.path}/history_guest.json').readAsString(),
      journal,
      reason: 'A failed first lock must preserve durable history',
    );
    expect(retained, isNotNull);
    expect(retained.open, true);
    expect(crypto.keys, isNotEmpty);
    await expectLater(retained.flush(), throwsA(isA<FileSystemException>()));
    expect(
      await File('${directory.path}/history_guest.json').readAsString(),
      journal,
      reason: 'A second failed retry must also preserve the durable history',
    );
    store.fail = false;
    await retained.flush();
    await manager.close(retained);
    final reopened = await manager.unlock(
      container.read(notesProvider).single,
      password,
    );
    expect(reopened.current.title, note.title);
    expect(reopened.history.single.applyTo(note).title, 'Retained older title');
    await manager.close(reopened);
  });
  test(
    'queued edits coalesce and closing waits for latest encrypted durable save',
    () async {
      final note = fixture();
      await seed(note);
      final session = await manager.protect(note, password);
      final gate = Completer<void>();
      crypto.nextBody = gate;
      final first = session.save(note.copyWith(title: 'first edit'));
      final last = session.save(note.copyWith(title: 'latest edit'));
      final closed = manager.close(session);
      await Future<void>.delayed(Duration.zero);
      expect(session.open, true);
      expect(crypto.keys, isNotEmpty);
      gate.complete();
      await Future.wait([first, last, closed]);
      expect(session.open, false);
      expect(crypto.keys, isEmpty);
      final restored = await manager.unlock(
        container.read(notesProvider).single,
        password,
      );
      expect(restored.current.title, 'latest edit');
      await manager.close(restored);
    },
  );
  test('failed encryption persistence retains draft and key for retry without writing plaintext', () async {
    final note = fixture();
    await seed(note);
    final session = await manager.protect(note, password);
    store.fail = true;
    await expectLater(
      session.save(note.copyWith(title: 'Recover this draft')),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      manager.close(session),
      throwsA(isA<FileSystemException>()),
    );
    expect(session.open, true);
    expect(crypto.keys, isNotEmpty);
    store.fail = false;
    await session.flush();
    await manager.close(session);
    final reopened = await manager.unlock(
      container.read(notesProvider).single,
      password,
    );
    expect(reopened.current.title, 'Recover this draft');
    await manager.close(reopened);
    expect(
      await File('${directory.path}/notes_guest.json').readAsString(),
      isNot(contains('Recover this draft')),
    );
  });
  test('removing lock restores ordinary images and history only after authenticated opening', () async {
    final note = fixture();
    await seed(note);
    container
        .read(notesProvider.notifier)
        .history
        .record(
          note.copyWith(title: 'Earlier'),
          note.updatedAt + 1,
          RevisionReason.automatic,
        );
    final session = await manager.protect(note, password);
    await session.removeLock();
    await manager.close(session);
    final restored = container.read(notesProvider).single;
    expect(restored.isLocked, false);
    expect(restored.title, note.title);
    expect(await store.images.file('guest', photo).readAsBytes(), bytes);
    expect(
      container
          .read(notesProvider.notifier)
          .history
          .versions(note.id)
          .single
          .applyTo(restored)
          .title,
      'Earlier',
    );
  });
  test('trash and permanent purge preserve and then drop ciphertext; closing clears private clipboard', () async {
    final note = fixture();
    await seed(note);
    final session = await manager.protect(note, password);
    container.read(blockClipboardProvider.notifier).copy('guest', note.blocks);
    await manager.close(session);
    expect(container.read(blockClipboardProvider), null);
    var locked = container.read(notesProvider).single;
    await container.read(notesProvider.notifier).trash(locked);
    locked = container.read(notesProvider).single;
    expect(locked.isLocked, true);
    expect(locked.isDeleted, true);
    await crypto.saveCardTags('guest', locked.id, 'fixture body', [
      'Displayed tag',
    ]);
    await container.read(notesProvider.notifier).purge(locked);
    expect(await crypto.readCardTags('guest'), isEmpty);
    final purged = container.read(notesProvider).single;
    expect(purged.isPurged, true);
    expect(purged.isLocked, false);
    expect(purged.toJson()['blocks'], isEmpty);
  });
  test(
    'table calculations survive encrypted locking and app restart',
    () async {
      final table = calculationTable()
          .addProduct(0, 1)
          .setSummary(2, ColumnSummary.total);
      final note = Note(
        title: 'Private totals',
        blocks: [NoteBlock(kind: BlockKind.table, table: table)],
      );
      await container.read(notesProvider.notifier).put(note);
      final session = await manager.protect(note, password);
      final disk = await File('${directory.path}/notes_guest.json')
          .readAsString();
      expect(disk, isNot(contains(table.calculations!.columns.first)));
      expect(disk, isNot(contains('Quantity')));
      await manager.close(session);
      container.dispose();
      container = await open(_Store(directory));
      manager = container.read(vaultManagerProvider);
      final restored = await manager.unlock(
        container.read(notesProvider).single,
        password,
      );
      final restoredTable = restored.current.blocks.single.table!;
      expect(restoredTable.toJson(), table.toJson());
      expect(restoredTable.summaryAt(2).result, '2501.3');
      await manager.close(restored);
    },
  );
}
