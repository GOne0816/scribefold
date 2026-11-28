// Test doubles implement sealed SDK handles solely to exercise transport ordering.
// ignore_for_file: subtype_of_sealed_class
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/images/domain/note_image.dart';
import 'package:scribefold/features/images/data/image_files.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/data/remote_store.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';

/// An in-memory transaction transport exercises the real FirestoreStore without
/// Android plugin channels. Actual authorization/schema is tested in Emulator.
class _Db extends Fake implements FirebaseFirestore {
  final docs = <String, Map<String, dynamic>>{};
  final committed = <List<String>>[];
  int attempts = 0;
  int? failAt;
  @override
  WriteBatch batch() => _Batch(this);
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(this, path);
  @override
  Future<T> runTransaction<T>(
    Future<T> Function(Transaction) transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    final tx = _Tx(this);
    final result = await transactionHandler(tx);
    attempts++;
    if (attempts == failAt) {
      throw StateError('Connection dropped before commit');
    }
    docs.addAll(tx.writes);
    committed.add(tx.writes.keys.toList());
    return result;
  }
}

class _Query extends Fake implements Query<Map<String, dynamic>> {
  final _Db db;
  final String path;
  final int maxItems;
  _Query(this.db, this.path, [this.maxItems = 100000]);
  @override
  Query<Map<String, dynamic>> limit(int limit) => _Query(db, path, limit);
  @override
  Query<Map<String, dynamic>> orderBy(
    Object field, {
    bool descending = false,
  }) => this;
  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _QuerySnapshot([
      for (final entry
          in db.docs.entries
              .where(
                (e) =>
                    e.key.startsWith('$path/') &&
                    !e.key.substring(path.length + 1).contains('/'),
              )
              .take(maxItems))
        _QueryDoc(db, entry.key, entry.value),
    ]);
  }
}

class _QuerySnapshot extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  _QuerySnapshot(this.docs);
}

class _QueryDoc extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  final _Db db;
  final String path;
  final Map<String, dynamic> value;
  _QueryDoc(this.db, this.path, this.value);
  @override
  String get id => path.split('/').last;
  @override
  Map<String, dynamic> data() => value;
  @override
  DocumentReference<Map<String, dynamic>> get reference => _Ref(db, path);
}

class _Batch extends Fake implements WriteBatch {
  final _Db db;
  final removed = <String>[];
  _Batch(this.db);
  @override
  WriteBatch delete(DocumentReference<Object?> document) {
    removed.add(document.path);
    return this;
  }

  @override
  Future<void> commit() async {
    for (final path in removed) {
      db.docs.remove(path);
    }
  }
}

class _Collection extends _Query
    implements CollectionReference<Map<String, dynamic>> {
  _Collection(super.db, super.path);
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _Ref(db, '${this.path}/$path');
}

class _Ref extends Fake implements DocumentReference<Map<String, dynamic>> {
  final _Db db;
  @override
  final String path;
  _Ref(this.db, this.path);
  @override
  String get id => path.split('/').last;
  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _Collection(db, '$path/$collectionPath');
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async => _Snap<Map<String, dynamic>>(id, db.docs[path]);
}

class _Snap<T> extends Fake implements DocumentSnapshot<T> {
  @override
  final String id;
  final T? value;
  _Snap(this.id, this.value);
  @override
  bool get exists => value != null;
  @override
  T? data() => value;
}

class _Tx extends Fake implements Transaction {
  final _Db db;
  final writes = <String, Map<String, dynamic>>{};
  _Tx(this.db);
  @override
  Future<DocumentSnapshot<T>> get<T>(
    DocumentReference<T> documentReference,
  ) async {
    expect(
      writes,
      isEmpty,
      reason: 'Firestore transaction reads must precede writes',
    );
    return _Snap<T>(
      documentReference.id,
      db.docs[documentReference.path] as T?,
    );
  }

  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    writes[documentReference.path] = Map<String, dynamic>.from(data as Map);
    return this;
  }
}

void main() {
  late Directory directory;
  late ImageFiles files;
  late _Db db;
  late FirestoreStore remote;
  late Uint8List photo;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('nexa-media-sync');
    files = ImageFiles(directory);
    db = _Db();
    remote = FirestoreStore(db, 'alice', files: files);
    photo = await File('test/fixtures/image-block.jpg').readAsBytes();
  });
  tearDown(() async => directory.delete(recursive: true));
  Future<NoteBlock> block(int number) async {
    final bytes = Uint8List.fromList([...photo, number]);
    final image = NoteImage(
      id: sha256.convert(bytes).toString(),
      width: 600,
      height: 340,
      byteLength: bytes.length,
    );
    await files.write('alice', image, bytes);
    return NoteBlock(kind: BlockKind.image, image: image);
  }

  test('real note reconciliation writes SDK-safe tables and restores the newer cloud winner', () async {
    final wire = jsonDecode(
      await File('test/fixtures/firestore-table-note.json').readAsString(),
    ) as Map<String, dynamic>;
    final note = Note.fromJson(wire);
    await remote.reconcile(note);
    expect(db.docs['users/alice/notes/${note.id}'], wire);
    db.docs['users/alice/notes/${note.id}'] = {
      ...wire,
      'updatedAt': note.updatedAt + 1,
    };
    final winner = await remote.reconcile(note);
    expect(
      winner.toJson(),
      note.copyWith(updatedAt: note.updatedAt + 1).toJson(),
    );
    expect(db.committed.last, isEmpty);
  });

  test('many offline images upload in bounded batches before note references publish', () async {
    final blocks = <NoteBlock>[];
    for (var i = 0; i < 15; i++) {
      blocks.add(await block(i));
    }
    final note = Note(
      id: 'photos',
      title: 'Offline collection',
      blocks: blocks,
    );
    await remote.reconcile(note);
    expect(db.committed.length, 4); // 6 + 6 + 3 images, then the small note.
    expect(
      db.committed
          .take(3)
          .every(
            (batch) =>
                batch.length <= 6 &&
                batch.every((path) => path.contains('/images/')),
          ),
      true,
    );
    expect(db.committed.last, ['users/alice/notes/photos']);
    final saved = db.docs['users/alice/notes/photos']!;
    expect(
      Note.fromJson(saved).blocks.map((b) => b.image),
      blocks.map((b) => b.image),
    );
    final before = db.committed
        .where((paths) => paths.any((path) => path.contains('/images/')))
        .length;
    await remote.reconcile(
      note.copyWith(title: 'Only typing', updatedAt: note.updatedAt + 1),
    );
    expect(
      db.committed
          .where((paths) => paths.any((path) => path.contains('/images/')))
          .length,
      before,
    );
  });
  test('interrupted attachment upload leaves note unpublished; retry resumes without resending committed photos', () async {
    final blocks = <NoteBlock>[];
    for (var i = 0; i < 8; i++) {
      blocks.add(await block(i));
    }
    final note = Note(id: 'retry', blocks: blocks);
    db.failAt = 2;
    await expectLater(remote.reconcile(note), throwsStateError);
    expect(db.docs.containsKey('users/alice/notes/retry'), false);
    expect(db.docs.length, 6);
    db.failAt = null;
    await remote.reconcile(note);
    expect(db.docs.length, 9);
    expect(db.committed.map((batch) => batch.length), [6, 2, 1]);
  });
  test('new device can restore image bytes and editing does not require the original gallery URI', () async {
    final source = await block(1);
    final note = Note(id: 'restore', blocks: [source]);
    await remote.reconcile(note);
    final image = source.image!;
    final otherFiles = ImageFiles(Directory('${directory.path}/second-device'));
    final restored = FirestoreStore(db, 'alice', files: otherFiles);
    final bytes = await restored.downloadImage(note.id, image);
    expect(bytes, isNotNull);
    await otherFiles.write('alice', image, bytes!);
    expect(await otherFiles.existing('bob', image), null);
    await restored.reconcile(
      note.copyWith(title: 'Other phone', updatedAt: note.updatedAt + 1),
    );
    expect(db.docs['users/alice/notes/restore']!['title'], 'Other phone');
  });
  test('cold cache recovers an existing immutable image before publishing a new history checkpoint', () async {
    final source = await block(2);
    final note = Note(id: 'history', blocks: [source]);
    await remote.reconcile(note);
    await files.file('alice', source.image!).delete();
    final fresh = FirestoreStore(db, 'alice', files: files);
    await fresh.reconcile(
      note.copyWith(title: 'Recovered', updatedAt: note.updatedAt + 1),
    );
    expect(await files.existing('alice', source.image!), isNotNull);
  });
  test('remote tombstone wins before missing local photos can block reconciliation', () async {
    final source = await block(3);
    final note = Note(id: 'purged', blocks: [source]);
    final purged = note.copyWith(
      isDeleted: true,
      isPurged: true,
      title: '',
      blocks: [],
      updatedAt: note.updatedAt + 100,
    );
    db.docs['users/alice/notes/purged'] = purged.toJson();
    await files.file('alice', source.image!).delete();
    final winner = await remote.reconcile(note);
    expect(winner.isPurged, true);
    expect(db.docs.length, 1);
    expect(db.committed.every((batch) => batch.isEmpty), true);
  });
  test(
    'damaged cached/cloud bytes fail without publishing broken references',
    () async {
      final source = await block(4);
      final note = Note(id: 'bad', blocks: [source]);
      await files.file('alice', source.image!).writeAsBytes([1, 2, 3]);
      await expectLater(remote.reconcile(note), throwsFormatException);
      expect(db.docs, isEmpty);
      final image = source.image!;
      db.docs['users/alice/notes/bad/images/${image.id}'] = {
        ...image.toJson(),
        'mime': 'image/jpeg',
        'bytes': Blob(Uint8List.fromList([1, 2, 3])),
      };
      await expectLater(
        remote.downloadImage(note.id, image),
        throwsFormatException,
      );
    },
  );
  test('history uploads its old photo before checkpoint publication', () async {
    final media = await block(20);
    final note = Note(
      id: 'version-photo',
      blocks: [NoteBlock.text('Current text')],
    );
    db.docs['users/alice/notes/${note.id}'] = note.toJson();
    final old = note.copyWith(blocks: [media]);
    final revision = NoteRevision.capture(
      old,
      old.updatedAt + 1,
      RevisionReason.automatic,
    );
    expect(await remote.uploadVersion(revision), true);
    expect(db.committed.first.single, contains('/images/'));
    expect(db.committed.last.single, contains('/versions/'));
    expect(
      db.docs['users/alice/notes/${note.id}']!['blocks'],
      note.toJson()['blocks'],
    );
  });
  test('durable purge deletes all attachment/history batches and preserves other notes', () async {
    const base = 'users/alice/notes/removed';
    db.docs[base] = Note(
      id: 'removed',
      isDeleted: true,
      isPurged: true,
      blocks: [],
    ).toJson();
    for (var i = 0; i < 430; i++) {
      db.docs['$base/images/$i'] = {'sample': i};
    }
    for (var i = 0; i < 35; i++) {
      db.docs['$base/versions/$i'] = {'sample': i};
    }
    db.docs['users/alice/notes/keep/images/photo'] = {'sample': true};
    await remote.purgeVersions('removed');
    expect(db.docs.keys, {base, 'users/alice/notes/keep/images/photo'});
    await remote.purgeVersions('removed'); // Restart/retry is idempotent.
    expect(db.docs.length, 2);
  });
}
