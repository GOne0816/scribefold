import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/features/settings/account_controller.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/remote_store.dart';
import 'package:scribefold/features/notes/domain/note.dart';

class FailingDisk extends LocalStore {
  bool failWrites = false;
  int writes = 0;
  int? failAt;
  Completer<void>? writeGate, writeStarted;
  void Function(List<Note>)? onStored;
  FailingDisk(super.directory);
  @override
  Future<void> write(
    String owner,
    Iterable<Note> notes,
    Set<String> pending,
  ) async {
    final snapshot = notes.toList(), outbox = {...pending};
    final writeNumber = ++writes;
    if (writeStarted?.isCompleted == false) writeStarted!.complete();
    await writeGate?.future;
    if (failWrites || writeNumber == failAt) {
      throw const FileSystemException('Disk full');
    }
    await super.write(owner, snapshot, outbox);
    onStored?.call(snapshot);
  }
}

class ReconnectingCloud implements RemoteStore {
  final docs = <String, Note>{};
  final listeners = <StreamController<RemoteSnapshot>>[];
  int get watchCount => listeners.length;
  bool failUploads = false;
  Completer<void>? uploadGate;
  Completer<void>? uploadStarted;
  @override
  Stream<RemoteSnapshot> watch() {
    final controller = StreamController<RemoteSnapshot>.broadcast();
    listeners.add(controller);
    return controller.stream;
  }

  @override
  Future<Note> reconcile(Note local) async {
    if (uploadStarted?.isCompleted == false) uploadStarted!.complete();
    await uploadGate?.future;
    if (failUploads) throw StateError('unavailable');
    final existing = docs[local.id];
    return docs[local.id] = existing == null ? local : newest(local, existing);
  }

  Future<void> emit(NotesController notes, {bool fromCache = false}) async {
    listeners.last.add(
      RemoteSnapshot(docs.values.toList(), fromCache: fromCache),
    );
    // Dispatch the stream event, then wait for its real serialized disk write.
    await Future<void>.delayed(Duration.zero);
    await notes.flush();
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> dispose() async {
    for (final listener in listeners) {
      if (!listener.isClosed) await listener.close();
    }
  }
}

void main() {
  late Directory dir;
  late FailingDisk disk;
  late NotesController notes;
  late ReconnectingCloud cloud;
  late SyncEngine engine;
  late SyncPhase phase;
  String? message;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nexa-reliability');
    disk = FailingDisk(dir);
    notes = NotesController(disk);
    await notes.load('account-a');
    cloud = ReconnectingCloud();
    phase = SyncPhase.local;
    engine = SyncEngine(notes, cloud, (value, detail) {
      phase = value;
      message = detail;
    })..start();
  });
  tearDown(() async {
    await engine.close();
    await cloud.dispose();
    notes.dispose();
    await dir.delete(recursive: true);
  });

  test(
    'a failed device save never claims saved/offline or uploads undurable text',
    () async {
      disk.failWrites = true;
      final note = Note(title: 'Still only in memory');
      await expectLater(notes.put(note), throwsA(isA<FileSystemException>()));
      await engine.flush();
      expect(phase, SyncPhase.error);
      expect(message, contains('device'));
      expect(cloud.docs, isEmpty);
      expect(notes.pending, contains(note.id));
      disk.failWrites = false;
      await engine.flush();
      final restored = NotesController(LocalStore(dir));
      await restored.load('account-a');
      expect(restored.notes.single.title, note.title);
      expect(cloud.docs[note.id]!.title, note.title);
      expect(notes.pending, isEmpty);
      expect(notes.error, isNull);
      restored.dispose();
    },
  );

  test('terminal restore stream failures remain visible and Retry restores the listener', () async {
    cloud.listeners.last.addError(StateError('permission-denied'));
    await cloud.listeners.last.close();
    await Future<void>.delayed(Duration.zero);
    expect(phase, SyncPhase.error);
    await notes.put(Note(title: 'Local writing still works'));
    await engine.flush();
    expect(
      phase,
      SyncPhase.error,
      reason: 'An upload must not hide a broken restore listener.',
    );
    cloud.docs['remote'] = Note(id: 'remote', title: 'Restored after Retry');
    // Same entry point used by Settings/resume/reconnect after the fix.
    await engine.retry();
    expect(cloud.watchCount, 2);
    await cloud.emit(notes);
    expect(notes.notes.map((n) => n.title), contains('Restored after Retry'));
    expect(phase, SyncPhase.synced);
  });

  test('a silently closed watch cannot continue reporting Synced', () async {
    await cloud.emit(notes);
    expect(phase, SyncPhase.synced);
    await cloud.listeners.last.close();
    await Future<void>.delayed(Duration.zero);
    expect(phase, SyncPhase.error);
    engine.connectivity(false);
    engine.connectivity(true);
    await Future<void>.delayed(Duration.zero);
    expect(cloud.watchCount, 2);
    await cloud.emit(notes);
    expect(phase, SyncPhase.synced);
  });

  test('concurrent Retry calls create only one replacement watch and close prevents restart', () async {
    await cloud.listeners.last.close();
    await Future<void>.delayed(Duration.zero);
    await Future.wait([engine.retry(), engine.retry(), engine.retry()]);
    expect(cloud.watchCount, 2);
    await engine.close();
    await engine.retry();
    engine.connectivity(true);
    expect(cloud.watchCount, 2);
  });

  test('two devices converge after offline edits including nesting, spacing, archive and Trash', () async {
    engine.connectivity(false);
    final note = Note(
      title: 'From A',
      blocks: [
        NoteBlock.text('Parent', kind: BlockKind.numbered, gapAfter: 36),
        NoteBlock.text('Child', kind: BlockKind.bullet, depth: 1),
      ],
    );
    final archived = Note(title: 'Archive', isArchived: true);
    final trash = Note(
      title: 'Trash',
      isDeleted: true,
      deletedAt: DateTime.now().millisecondsSinceEpoch,
    );
    for (final item in [note, archived, trash]) {
      await notes.put(item);
    }
    final secondDir = await Directory.systemTemp.createTemp('nexa-device-b');
    final b = NotesController(LocalStore(secondDir));
    await b.load('account-a');
    final engineB = SyncEngine(b, cloud, (_, _) {})..start();
    try {
      engine.connectivity(true);
      await engine.flush();
      await cloud.emit(b);
      expect(b.notes.length, 3);
      final restored = b.notes.firstWhere((n) => n.id == note.id);
      expect(restored.blocks.last.depth, 1);
      expect(restored.blocks.first.gapAfter, 36);
      expect(b.notes.firstWhere((n) => n.id == archived.id).isArchived, true);
      expect(b.notes.firstWhere((n) => n.id == trash.id).isDeleted, true);
      await b.put(restored.copyWith(title: 'Edited on B'));
      await engineB.flush();
      // Send the shared server state to A's watch as well.
      cloud.listeners.first.add(RemoteSnapshot(cloud.docs.values.toList()));
      await Future<void>.delayed(Duration.zero);
      await disk.flush();
      expect(
        notes.notes.firstWhere((n) => n.id == note.id).title,
        'Edited on B',
      );
      expect(
        notes.notes.firstWhere((n) => n.id == note.id).blocks.last.depth,
        1,
      );
    } finally {
      await engineB.close();
      b.dispose();
      await secondDir.delete(recursive: true);
    }
  });
  test('an acknowledgement that fails to save retains the retry entry in memory and on disk', () async {
    final note = Note(title: 'Keep my outbox');
    await notes.put(note);
    // The server returned the same note. Only the acknowledgement needs a write.
    disk.failAt = disk.writes + 1;
    await engine.flush();
    expect(cloud.docs, contains(note.id));
    expect(notes.pending, contains(note.id));
    expect((await disk.read('account-a')).pending, contains(note.id));
    expect(phase, SyncPhase.error);
    disk.failAt = null;
    await engine.flush();
    expect(notes.pending, isEmpty);
    expect((await disk.read('account-a')).pending, isEmpty);
    expect(notes.error, isNull);
  });

  test(
    'metadata-only snapshots confirm sync without rewriting local notes',
    () async {
      final remote = Note(id: 'remote', title: 'Restored once');
      cloud.docs[remote.id] = remote;
      await cloud.emit(notes, fromCache: true);
      expect((await disk.read('account-a')).notes.single.title, remote.title);
      final writes = disk.writes;

      cloud.docs[remote.id] = Note.fromJson(remote.toJson());
      await cloud.emit(notes);
      expect(disk.writes, writes);
      expect(phase, SyncPhase.synced);
    },
  );

  test('close awaits snapshot persistence before an account switch can replace the cache', () async {
    disk.writeGate = Completer<void>();
    disk.writeStarted = Completer<void>();
    cloud.listeners.last.add(
      RemoteSnapshot([Note(title: 'Account A snapshot')]),
    );
    await disk.writeStarted!.future;
    var closed = false;
    final closing = engine.close().then((_) => closed = true);
    try {
      await Future<void>.delayed(Duration.zero);
      expect(
        closed,
        false,
        reason: 'Cancelling a stream alone does not await async snapshot work.',
      );
    } finally {
      disk.writeGate!.complete();
      await closing;
    }
    expect(
      (await disk.read('account-a')).notes.single.title,
      'Account A snapshot',
    );
    await notes.load('account-b');
    await Future<void>.delayed(Duration.zero);
    expect(notes.notes, isEmpty);
    expect(notes.pending, isEmpty);
  });

  test('local-only Settings retry handles disk failure and recovers without an unhandled error', () async {
    await engine.close();
    SharedPreferences.setMockInitialValues({});
    final account = AccountController(
      notes,
      false,
      await SharedPreferences.getInstance(),
    );
    try {
      disk.failWrites = true;
      await expectLater(
        notes.put(Note(title: 'Local-only draft')),
        throwsA(isA<FileSystemException>()),
      );
      await account.retry();
      expect(account.state.phase, SyncPhase.error);
      expect(account.state.message, contains('storage'));
      disk.failWrites = false;
      await account.retry();
      expect(account.state.phase, SyncPhase.local);
      expect(
        (await disk.read('account-a')).notes.single.title,
        'Local-only draft',
      );
      expect(notes.error, isNull);
    } finally {
      account.dispose();
    }
  });
  test('real filesystem write failure recovers the serialized disk queue before upload', () async {
    final obstruction = File('${dir.path}/blocked-cache');
    await obstruction.writeAsString('This path is a file, not a directory.');
    final realStore = LocalStore(Directory(obstruction.path));
    final local = NotesController(realStore);
    await local.load('account-c');
    var status = SyncPhase.local;
    final sync = SyncEngine(local, cloud, (p, _) => status = p)..start();
    try {
      final note = Note(title: 'Recover a failed atomic write');
      await expectLater(local.put(note), throwsA(isA<FileSystemException>()));
      await sync.flush();
      expect(status, SyncPhase.error);
      expect(cloud.docs, isEmpty);
      await obstruction.delete();
      await sync.flush();
      expect(
        (await LocalStore(Directory(obstruction.path)).read('account-c'))
            .notes
            .single
            .title,
        note.title,
      );
      expect(local.pending, isEmpty);
      expect(local.error, isNull);
      expect(cloud.docs[note.id]!.title, note.title);
    } finally {
      await sync.close();
      local.dispose();
    }
  });

  test(
    'a note restored during Trash cleanup is not purged from a stale snapshot',
    () async {
      engine.connectivity(false);
      final oldStamp = DateTime.now()
          .subtract(const Duration(days: 31))
          .millisecondsSinceEpoch;
      final a = Note(title: 'Expired A', isDeleted: true, deletedAt: oldStamp);
      final b = Note(title: 'Expired B', isDeleted: true, deletedAt: oldStamp);
      await notes.put(a);
      await notes.put(b);
      disk.writeGate = Completer<void>();
      disk.writeStarted = Completer<void>();
      final cleanup = notes.purgeExpired();
      await disk.writeStarted!.future;
      final restoration = notes.put(
        b.copyWith(isDeleted: false, title: 'Restored while cleanup ran'),
      );
      disk.writeGate!.complete();
      await Future.wait([cleanup, restoration]);
      final current = notes.notes.firstWhere((n) => n.id == b.id);
      expect(current.isPurged, false);
      expect(current.isDeleted, false);
      expect(current.title, 'Restored while cleanup ran');
    },
  );
  test(
    'queued snapshot saves cannot hide a watch that closed while disk was busy',
    () async {
      disk.writeGate = Completer<void>();
      disk.writeStarted = Completer<void>();
      final storedSecond = Completer<void>();
      disk.onStored = (snapshot) {
        if (snapshot.any((n) => n.id == 'second') &&
            !storedSecond.isCompleted) {
          storedSecond.complete();
        }
      };
      cloud.listeners.last.add(
        RemoteSnapshot([Note(id: 'first', title: 'First snapshot')]),
      );
      await disk.writeStarted!.future;
      cloud.listeners.last.add(
        RemoteSnapshot([Note(id: 'second', title: 'Queued snapshot')]),
      );
      await cloud.listeners.last.close();
      disk.writeGate!.complete();
      await storedSecond.future;
      await Future<void>.delayed(Duration.zero);
      expect(notes.notes.length, 2);
      expect(phase, SyncPhase.error);
      expect(message, contains('Cloud'));
    },
  );
}
