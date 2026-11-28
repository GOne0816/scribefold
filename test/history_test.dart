import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/history/data/version_remote_store.dart';
import 'package:scribefold/features/history/domain/history_ledger.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/remote_store.dart';
import 'package:scribefold/features/notes/domain/note.dart';

class VersionCloud implements RemoteStore, VersionRemoteStore {
  final docs = <String, Note>{};
  final versions = <String, NoteRevision>{};
  final stream = StreamController<RemoteSnapshot>.broadcast();
  bool failHistory = false;
  int purges = 0;
  String? rejectedNote;
  void Function()? onVersionUploaded;
  @override
  Stream<RemoteSnapshot> watch() => stream.stream;
  @override
  Future<Note> reconcile(Note local) async => docs[local.id] =
      docs[local.id] == null ? local : newest(local, docs[local.id]!);
  @override
  Stream<VersionSnapshot> watchVersions(String id) => Stream.value(
    VersionSnapshot(versions.values.where((r) => r.noteId == id).toList()),
  );
  @override
  Future<bool> uploadVersion(NoteRevision revision) async {
    if (failHistory || revision.noteId == rejectedNote) {
      throw StateError('permission-denied');
    }
    if (docs[revision.noteId]?.isPurged != false) return false;
    versions.putIfAbsent(HistoryLedger.key(revision), () => revision);
    onVersionUploaded?.call();
    return true;
  }

  @override
  Future<void> purgeVersions(String id) async {
    if (failHistory) throw StateError('unavailable');
    purges++;
    versions.removeWhere((_, r) => r.noteId == id);
  }
}

class JournalDisk extends LocalStore {
  bool failHistory = false, failNextNotes = false;
  int journalWrites = 0;
  final events = <String>[];
  JournalDisk(super.directory);
  @override
  Future<void> writeHistory(String owner, String payload) async {
    journalWrites++;
    if (failHistory) throw const FileSystemException('Disk full');
    await super.writeHistory(owner, payload);
    events.add('history');
  }

  @override
  Future<void> write(
    String owner,
    Iterable<Note> notes,
    Set<String> pending,
  ) async {
    if (failNextNotes) {
      failNextNotes = false;
      throw const FileSystemException('Disk full');
    }
    await super.write(owner, notes, pending);
    events.add('notes');
  }
}

void main() {
  late Directory dir;
  late JournalDisk disk;
  late NotesController notes;
  late VersionCloud cloud;
  SyncEngine? engine;
  late int time;
  setUp(() async {
    time = 1800000000000;
    dir = await Directory.systemTemp.createTemp('nexa-history');
    disk = JournalDisk(dir);
    notes = NotesController(disk);
    await notes.load('alice');
    cloud = VersionCloud();
  });
  tearDown(() async {
    await engine?.close();
    engine = null;
    await cloud.stream.close();
    notes.dispose();
    await dir.delete(recursive: true);
  });
  Future<void> edit(String title) async {
    time += 1000;
    await withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.put(notes.notes.single.copyWith(title: title)),
    );
  }

  Future<Note> seed() async {
    final note = Note(
      id: 'note',
      title: 'Original',
      createdAt: time,
      updatedAt: time,
      blocks: [
        NoteBlock.text('First'),
        NoteBlock.text(
          'Nested',
          kind: BlockKind.bullet,
          depth: 1,
          gapAfter: 32,
        ),
      ],
      labels: ['work'],
    );
    await withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.put(note),
    );
    return notes.notes.single;
  }

  void start() {
    engine = SyncEngine(notes, cloud, (_, _) {})..start();
  }

  test('first edit checkpoints the original; cadence avoids every-keystroke history', () async {
    await seed();
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    await edit('First edit');
    expect(
      notes.history.versions('note').single.applyTo(notes.notes.single).title,
      'Original',
    );
    await edit('Second edit');
    expect(notes.history.versions('note'), hasLength(1));
    time += const Duration(minutes: 2).inMilliseconds;
    await edit('Later edit');
    expect(notes.history.versions('note'), hasLength(2));
    expect(
      notes.history.versions('note').first.applyTo(notes.notes.single).title,
      'Second edit',
    );
  });
  test(
    'metadata-only edits and block ID changes do not create content duplicates',
    () async {
      final n = await seed();
      notes.beginEditing(n.id);
      await notes.put(n.copyWith(color: 'cyan', isPinned: true));
      expect(notes.history.versions(n.id), isEmpty);
      final identical = notes.notes.single.copyWith(
        blocks: n.blocks
            .map(
              (b) => NoteBlock(
                kind: b.kind,
                delta: b.delta,
                depth: b.depth,
                gapAfter: b.gapAfter,
              ),
            )
            .toList(),
      );
      expect(contentFingerprint(n), contentFingerprint(identical));
      await notes.put(identical);
      expect(notes.history.versions(n.id), isEmpty);
      await edit('Actual edit');
      expect(notes.history.versions(n.id), hasLength(1));
    },
  );
  test('new empty drafts do not produce letter-by-letter history', () async {
    await withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.put(Note(id: 'note', createdAt: time, updatedAt: time)),
    );
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    await edit('H');
    await edit('Hello');
    expect(notes.history.versions('note'), isEmpty);
  });
  test(
    'restore preserves layout metadata and protects the current content',
    () async {
      final old = await seed();
      notes.beginEditing(old.id);
      await edit('Current');
      await notes.put(
        notes.notes.single.copyWith(
          color: 'pink',
          isPinned: true,
          tileSize: TileSize.wide,
        ),
      );
      final revision = notes.history.versions(old.id).single;
      final restored = await notes.restoreVersion(old.id, revision.id, 'alice');
      expect(restored.title, 'Original');
      expect(restored.labels, ['work']);
      expect(restored.blocks[1].depth, 1);
      expect(restored.blocks[1].gapAfter, 32);
      expect(restored.color, 'pink');
      expect(restored.isPinned, true);
      expect(restored.tileSize, TileSize.wide);
      expect(restored.createdAt, old.createdAt);
      expect(
        notes.history
            .versions(old.id)
            .any(
              (r) =>
                  r.reason == RevisionReason.beforeRestore &&
                  r.applyTo(restored).title == 'Current',
            ),
        true,
      );
      await expectLater(
        notes.restoreVersion(old.id, revision.id, 'bob'),
        throwsStateError,
      );
    },
  );
  test('history reaches disk before note replacement and is not rewritten for each key', () async {
    await seed();
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    disk.events.clear();
    await edit('Changed');
    expect(disk.events, ['history', 'notes']);
    final count = disk.journalWrites;
    await edit('Changed again');
    expect(disk.journalWrites, count);
    final reopened = NotesController(LocalStore(dir));
    await reopened.load('alice');
    expect(
      reopened.history
          .versions('note')
          .single
          .applyTo(reopened.notes.single)
          .title,
      'Original',
    );
    expect(reopened.notes.single.title, 'Changed again');
    reopened.dispose();
  });
  test(
    'failed checkpoint cannot overwrite disk; Retry keeps the original version',
    () async {
      await seed();
      withClock(
        Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
        () => notes.beginEditing('note'),
      );
      disk.failHistory = true;
      await expectLater(
        edit('Only in memory'),
        throwsA(isA<FileSystemException>()),
      );
      final before = NotesController(LocalStore(dir));
      await before.load('alice');
      expect(before.notes.single.title, 'Original');
      before.dispose();
      disk.failHistory = false;
      await notes.persist();
      final after = NotesController(LocalStore(dir));
      await after.load('alice');
      expect(after.notes.single.title, 'Only in memory');
      expect(
        after.history.versions('note').single.applyTo(after.notes.single).title,
        'Original',
      );
      after.dispose();
    },
  );
  test('checkpoint survives a following note write failure', () async {
    await seed();
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    disk.failNextNotes = true;
    await expectLater(
      edit('Unsaved edit'),
      throwsA(isA<FileSystemException>()),
    );
    final reader = LocalStore(dir);
    expect(
      HistoryLedger.decode(await reader.readHistory('alice')).versions('note'),
      hasLength(1),
    );
    expect((await reader.read('alice')).notes.single.title, 'Original');
    await notes.persist();
  });
  test('offline revisions survive restart and sync; another installation fetches them', () async {
    await seed();
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    start();
    engine!.connectivity(false);
    await edit('Offline current');
    await engine!.flush();
    expect(cloud.versions, isEmpty);
    final reopened = NotesController(LocalStore(dir));
    await reopened.load('alice');
    expect(reopened.history.waiting, hasLength(1));
    reopened.dispose();
    engine!.connectivity(true);
    await engine!.flush();
    expect(notes.history.waiting, isEmpty);
    expect(cloud.versions, hasLength(1));
    final secondDir = await Directory.systemTemp.createTemp(
      'nexa-history-second',
    );
    final second = NotesController(LocalStore(secondDir));
    await second.load('alice');
    await second.merge(cloud.docs.values);
    expect(second.history.versions('note'), isEmpty);
    await second.mergeVersions(
      'note',
      await cloud.watchVersions('note').first,
      'alice',
    );
    expect(
      second.history.versions('note').single.applyTo(second.notes.single).title,
      'Original',
    );
    second.dispose();
    await secondDir.delete(recursive: true);
  });
  test('history failure stays pending while current notes continue syncing, then recovers', () async {
    await seed();
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    await edit('First');
    cloud.failHistory = true;
    SyncPhase? phase;
    String? message;
    engine = SyncEngine(notes, cloud, (p, m) {
      phase = p;
      message = m;
    })..start();
    await engine!.flush();
    expect(cloud.docs['note']!.title, 'First');
    expect(notes.pending, isEmpty);
    expect(notes.history.waiting, hasLength(1));
    expect(phase, SyncPhase.error);
    expect(message, contains('history'));
    await edit('Second');
    await engine!.flush();
    expect(cloud.docs['note']!.title, 'Second');
    cloud.failHistory = false;
    await engine!.retry();
    expect(notes.history.waiting, isEmpty);
    expect(cloud.versions, hasLength(1));
  });
  test('one rejected version does not starve other notes history', () async {
    await seed();
    notes.beginEditing('note');
    await edit('Changed');
    final second = Note(id: 'second', title: 'Another note');
    await notes.put(second);
    notes.beginEditing('second');
    await notes.put(second.copyWith(title: 'Another change'));
    cloud.rejectedNote = 'note';
    start();
    await engine!.flush();
    expect(cloud.docs, hasLength(2));
    expect(cloud.versions.values.single.noteId, 'second');
    expect(notes.history.waiting.single.noteId, 'note');
  });
  test(
    'failed history acknowledgement stays retryable and idempotent',
    () async {
      await seed();
      notes.beginEditing('note');
      await edit('Current');
      cloud.onVersionUploaded = () {
        disk.failNextNotes = true;
        cloud.onVersionUploaded = null;
      };
      start();
      await engine!.flush();
      expect(cloud.versions, hasLength(1));
      expect(notes.history.waiting, hasLength(1));
      expect(notes.error, isNotNull);
      await engine!.retry();
      expect(notes.error, isNull);
      expect(notes.history.waiting, isEmpty);
      expect(cloud.versions, hasLength(1));
    },
  );
  test('remote winner checkpoints overwritten local content', () async {
    final local = await seed();
    cloud.docs[local.id] = local.copyWith(
      title: 'From another device',
      updatedAt: local.updatedAt + 10000,
    );
    start();
    await engine!.flush();
    expect(notes.notes.single.title, 'From another device');
    expect(cloud.versions.values.single.reason, RevisionReason.remote);
    expect(
      cloud.versions.values.single.applyTo(notes.notes.single).title,
      'Original',
    );
  });
  test('purge clears history locally and explicitly deletes cloud revisions with retry', () async {
    await seed();
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    await edit('Current');
    start();
    await engine!.flush();
    expect(cloud.versions, hasLength(1));
    cloud.failHistory = true;
    await notes.trash(notes.notes.single);
    await notes.purge(notes.notes.single);
    expect(notes.history.versions('note'), isEmpty);
    await engine!.flush();
    expect(notes.history.purges, contains('note'));
    cloud.failHistory = false;
    await engine!.retry();
    expect(cloud.docs['note']!.isPurged, true);
    expect(cloud.versions, isEmpty);
    expect(notes.history.purges, isEmpty);
    await notes.mergeVersions(
      'note',
      VersionSnapshot([
        NoteRevision.capture(
          Note(id: 'note', title: 'Stale'),
          time,
          RevisionReason.remote,
        ),
      ]),
      'alice',
    );
    expect(notes.history.versions('note'), isEmpty);
  });
  test('history is isolated by account and guest history can migrate with its outbox', () async {
    await seed();
    withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(time)),
      () => notes.beginEditing('note'),
    );
    await edit('Alice current');
    await notes.load('bob');
    expect(notes.history.entries, isEmpty);
    await notes.load('alice');
    expect(notes.history.versions('note'), hasLength(1));
    final migrated = HistoryLedger()..importGuest(notes.history);
    expect(migrated.waiting, hasLength(1));
    expect(HistoryLedger.decode(migrated.encode()).waiting, hasLength(1));
    await notes.mergeVersions('note', VersionSnapshot([]), 'bob');
    expect(notes.history.versions('note'), hasLength(1));
  });
  test('retention keeps 30 acknowledged versions and preserves pending offline work', () {
    final ledger = HistoryLedger();
    for (var i = 0; i < 45; i++) {
      ledger.record(
        Note(id: 'note', title: 'Version $i', updatedAt: i, createdAt: 0),
        i,
        RevisionReason.automatic,
      );
    }
    expect(ledger.waiting, hasLength(45));
    for (final revision in ledger.waiting) {
      ledger.acknowledge(revision);
    }
    expect(ledger.versions('note'), hasLength(30));
    expect(ledger.versions('note').last.editedAt, 15);
    final before = ledger.versions('note').first;
    ledger.merge('note', [], authoritative: false);
    expect(ledger.versions('note'), hasLength(30));
    ledger.merge('note', [before], authoritative: true);
    expect(ledger.versions('note'), hasLength(1));
  });
  test('version JSON is detached and rejects corruption instead of restoring partial content', () {
    final delta = [
      {
        'insert': 'Text\n',
        'attributes': {'bold': true},
      },
    ];
    final n = Note(
      title: 'Saved',
      blocks: [NoteBlock(delta: delta)],
    );
    final revision = NoteRevision.capture(n, time, RevisionReason.automatic);
    delta[0]['insert'] = 'Changed\n';
    expect(revision.applyTo(n).preview, 'Text');
    expect(
      NoteRevision.fromJson(revision.toJson()).contentHash,
      revision.contentHash,
    );
    expect(
      () => NoteRevision.fromJson({
        ...revision.toJson(),
        'contentJson': '{"title":"bad","blocks":[],"labels":[]}',
      }),
      throwsFormatException,
    );
  });
}
