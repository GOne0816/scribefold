import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/images/data/image_remote.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/remote_store.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';

class MemoryCloud implements RemoteStore {
  final docs = <String, Note>{};
  final stream = StreamController<RemoteSnapshot>.broadcast();
  bool fail = false;
  ImageSyncException? imageError;
  Completer<void>? gate;
  @override
  Stream<RemoteSnapshot> watch() => stream.stream;
  @override
  Future<Note> reconcile(Note local) async {
    await gate?.future;
    if (fail) throw StateError('unavailable');
    if (imageError != null) throw imageError!;
    final winner = docs[local.id] == null
        ? local
        : newest(local, docs[local.id]!);
    docs[local.id] = winner;
    return winner;
  }
}

void main() {
  late Directory dir;
  late NotesController notes;
  late MemoryCloud cloud;
  late SyncEngine engine;
  late SyncPhase phase;
  String? message;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nexa-sync');
    notes = NotesController(LocalStore(dir));
    await notes.load('account-a');
    cloud = MemoryCloud();
    phase = SyncPhase.local;
    message = null;
    engine = SyncEngine(notes, cloud, (p, detail) {
      phase = p;
      message = detail;
    })..start();
  });
  tearDown(() async {
    await engine.close();
    await cloud.stream.close();
    await dir.delete(recursive: true);
  });
  test('offline edit is durable and uploads on reconnect', () async {
    engine.connectivity(false);
    final note = Note(title: 'On the train');
    await notes.put(note);
    await engine.flush();
    expect(cloud.docs, isEmpty);
    expect(phase, SyncPhase.offline);
    final disk = await notes.store.read('account-a');
    expect(disk.pending, contains(note.id));
    engine.connectivity(true);
    await engine.flush();
    expect(cloud.docs[note.id]!.title, 'On the train');
    expect(notes.pending, isEmpty);
  });
  test('newer remote timestamp wins over an old offline edit', () async {
    final local = Note(title: 'Old');
    await notes.put(local);
    cloud.docs[local.id] = local.copyWith(
      title: 'New on another device',
      updatedAt: DateTime.now().millisecondsSinceEpoch + 10000,
    );
    await engine.flush();
    expect(notes.notes.single.title, 'New on another device');
    expect(notes.pending, isEmpty);
  });
  test('an edit made during upload stays in the outbox', () async {
    final note = Note(title: 'First');
    await notes.put(note);
    cloud.gate = Completer<void>();
    final upload = engine.flush();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await notes.put(note.copyWith(title: 'Typed during upload'));
    cloud.gate!.complete();
    await upload;
    expect(notes.pending, contains(note.id));
    await engine.flush();
    expect(cloud.docs[note.id]!.title, 'Typed during upload');
    expect(notes.pending, isEmpty);
  });
  test('failed upload survives process restart', () async {
    cloud.fail = true;
    final note = Note(title: 'Never drop this');
    await notes.put(note);
    await engine.flush();
    expect(phase, SyncPhase.offline);
    final restored = NotesController(LocalStore(dir));
    await restored.load('account-a');
    expect(restored.pending, contains(note.id));
    expect(restored.notes.single.title, 'Never drop this');
  });
  test(
    'missing image reports an error and retains the durable outbox',
    () async {
      const detail =
          'A photo is missing. Replace it or restore it before retrying sync.';
      cloud.imageError = const ImageSyncException(detail);
      final note = Note(title: 'Keep my draft');
      await notes.put(note);
      await engine.flush();
      expect(phase, SyncPhase.error);
      expect(message, detail);
      expect(cloud.docs, isEmpty);
      expect(notes.pending, contains(note.id));
      final disk = await notes.store.read('account-a');
      expect(disk.pending, contains(note.id));
      expect(disk.notes.single.title, 'Keep my draft');
      cloud.imageError = null;
      await engine.retry();
      expect(notes.pending, isEmpty);
      expect(cloud.docs[note.id]!.title, 'Keep my draft');
    },
  );
  test('account caches are isolated', () async {
    await notes.put(Note(title: 'Private to A'));
    await engine.close();
    await notes.load('account-b');
    expect(notes.notes, isEmpty);
    expect(notes.pending, isEmpty);
    await notes.put(Note(title: 'Private to B'));
    await notes.load('account-a');
    expect(notes.notes.single.title, 'Private to A');
  });
  test(
    'Trash expiry uses the current retention and the original deletion date',
    () async {
      var retention = 90;
      final owner = NotesController(
        LocalStore(dir),
        trashRetentionDays: () => retention,
      );
      await owner.load('retention-test');
      final now = DateTime.now();
      final old = Note(
        title: 'Past the short limit',
        isDeleted: true,
        deletedAt: now
            .subtract(const Duration(days: 15))
            .millisecondsSinceEpoch,
      );
      final recent = Note(
        title: 'Still recoverable',
        isDeleted: true,
        deletedAt: now.subtract(const Duration(days: 3)).millisecondsSinceEpoch,
      );
      await owner.put(old);
      await owner.put(recent);
      await owner.purgeExpired();
      expect(owner.notes.every((note) => !note.isPurged), isTrue);
      retention = 14;
      await owner.purgeExpired();
      expect(
        owner.notes.singleWhere((note) => note.id == old.id).isPurged,
        isTrue,
      );
      expect(
        owner.notes.singleWhere((note) => note.id == recent.id).isPurged,
        isFalse,
      );
      owner.dispose();
    },
  );

  test('expiry purges content and tombstone prevents resurrection', () async {
    final old = Note(
      title: 'Secret',
      isDeleted: true,
      deletedAt: DateTime.now()
          .subtract(const Duration(days: 31))
          .millisecondsSinceEpoch,
    );
    await notes.put(old);
    await notes.purgeExpired();
    final purged = notes.notes.single;
    expect(purged.isPurged, true);
    expect(purged.blocks, isEmpty);
    expect(purged.title, '');
    await notes.merge([
      old.copyWith(isDeleted: false, updatedAt: purged.updatedAt + 10000),
    ]);
    expect(notes.notes.single.isPurged, true);
  });
  test('a clean server snapshot restores all notes after reinstall', () async {
    final a = Note(title: 'Active'),
        b = Note(title: 'Archived', isArchived: true),
        c = Note(
          title: 'Trash',
          isDeleted: true,
          deletedAt: DateTime.now().millisecondsSinceEpoch,
        );
    final snapshot = RemoteSnapshot([a, b, c]);
    cloud.stream.add(snapshot);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(notes.notes.length, 3);
    expect(phase, SyncPhase.synced);
    final restored = await notes.store.read('account-a');
    expect(restored.notes.length, 3);
  });
}
