// The pinned SDK marks its public reference types @sealed. These test-only
// boundary fakes deliberately implement them to verify server/cache selection;
// they are never passed into a real Firebase instance or included in the app.
// ignore_for_file: subtype_of_sealed_class

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:scribefold/features/notes/data/remote_store.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/security/application/vault_failure.dart';

// SDK boundary fake: invokes the real FirestoreStore protection methods and
// records whether they read the server or accidentally fall back to local cache.
class _Database extends Fake implements FirebaseFirestore {
  Map<String, dynamic>? parent;
  Object? failure;
  Object? queryFailure;
  int enables = 0;
  int? queryLimit;
  final reads = <({String path, Source source})>[];
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(this, path);
  @override
  Future<void> enableNetwork() async {
    enables++;
  }
}

class _Collection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final _Database db;
  final String location;
  _Collection(this.db, this.location);
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _Document(db, '$location/$path');
  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    db.reads.add((path: location, source: options!.source));
    if (db.queryFailure != null) throw db.queryFailure!;
    return _Query();
  }

  @override
  Query<Map<String, dynamic>> limit(int limit) {
    db.queryLimit = limit;
    return this;
  }
}

class _Document extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  final _Database db;
  final String location;
  _Document(this.db, this.location);
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(db, '$location/$path');
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    db.reads.add((path: location, source: options!.source));
    if (db.failure != null) throw db.failure!;
    return _Snapshot(db.parent);
  }
}

class _Snapshot extends Fake implements DocumentSnapshot<Map<String, dynamic>> {
  final Map<String, dynamic>? value;
  _Snapshot(this.value);
  @override
  bool get exists => value != null;
  @override
  Map<String, dynamic>? data() => value;
}

class _Query extends Fake implements QuerySnapshot<Map<String, dynamic>> {
  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => [];
}

void main() {
  test(
    'biometric diagnostics retain only recognized codes, never provider text',
    () {
      final error = VaultSetupFailure.from(
        VaultStage.device,
        PlatformException(
          code: 'biometric_auth_required',
          message: 'private alias and note contents',
        ),
      );
      expect(error.message, contains('[device/biometric_auth_required]'));
      expect(error.message, isNot(contains('private alias')));
      final unknown = VaultSetupFailure.from(
        VaultStage.device,
        PlatformException(code: 'private alias and note contents'),
      );
      expect(unknown.message, contains('[device/failed]'));
      expect(unknown.message, isNot(contains('private alias')));
    },
  );
  test('cloud reconnect enables the SDK network and probes only this owner from the server', () async {
    final db = _Database();
    await FirestoreStore(db, 'owner').reconnect();
    expect(db.enables, 1);
    expect(db.queryLimit, 1);
    expect(db.reads, [(path: 'users/owner/notes', source: Source.server)]);
  });
  test(
    'cloud reconnect does not turn a denied server probe into cached success',
    () async {
      final db = _Database()
        ..queryFailure = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
        );
      await expectLater(
        FirestoreStore(db, 'owner').reconnect(),
        throwsA(isA<FirebaseException>()),
      );
      expect(db.reads.single.source, Source.server);
    },
  );
  test('new unsynced notes skip the forbidden history query after checking the server', () async {
    final db = _Database();
    final store = FirestoreStore(db, 'owner');
    expect(await store.historyForLock('new-note'), isEmpty);
    expect(db.reads, [
      (path: 'users/owner/notes/new-note', source: Source.server),
    ]);
  });
  test('existing notes retrieve history from the server after validating the parent', () async {
    final db = _Database()..parent = Note(id: 'existing').toJson();
    final store = FirestoreStore(db, 'owner');
    expect(await store.historyForLock('existing'), isEmpty);
    expect(db.reads, [
      (path: 'users/owner/notes/existing', source: Source.server),
      (path: 'users/owner/notes/existing/versions', source: Source.server),
    ]);
  });
  test(
    'unreachable and purged parents fail closed without querying history',
    () async {
      final db = _Database()..failure = TimeoutException('fixture offline');
      final store = FirestoreStore(db, 'owner');
      await expectLater(
        store.historyForLock('existing'),
        throwsA(isA<TimeoutException>()),
      );
      expect(db.reads.length, 1);
      db.failure = null;
      db.parent = Note(
        id: 'existing',
        isDeleted: true,
        isPurged: true,
      ).toJson();
      await expectLater(
        store.checkLockConnection('existing'),
        throwsA(isA<VaultSetupFailure>()),
      );
      expect(db.reads.length, 2);
    },
  );
  test(
    'failure messages preserve stage and whitelist only safe diagnostic codes',
    () {
      final error = VaultSetupFailure.from(
        VaultStage.recovery,
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'secret-key-or-token',
        ),
      );
      expect(error.message, contains('[recovery/denied]'));
      expect(error.message, isNot(contains('secret-key-or-token')));
      final offline = VaultSetupFailure.from(
        VaultStage.history,
        TimeoutException('secret note title'),
      );
      expect(offline.message, contains('[history/offline]'));
      expect(offline.message, isNot(contains('secret note title')));
    },
  );
}
