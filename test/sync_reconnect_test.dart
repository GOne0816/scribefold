import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';
import 'package:scribefold/features/notes/data/remote_store.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/settings/account_controller.dart';

import 'sync_reliability_test.dart' show ReconnectingCloud, FailingDisk;

class _RecoveringCloud extends ReconnectingCloud implements RecoverableRemote {
  int probes = 0;
  Object? connectionFailure, uploadFailure;
  Completer<void>? probeGate;
  @override
  Future<void> reconnect() async {
    probes++;
    await probeGate?.future;
    if (connectionFailure != null) throw connectionFailure!;
  }

  @override
  Future<Note> reconcile(Note local) async {
    if (uploadFailure != null) throw uploadFailure!;
    return super.reconcile(local);
  }
}

class _RetryAccount extends AccountController {
  int refreshes = 0;
  Object? refreshFailure;
  final refreshStarted = Completer<void>(), refreshGate = Completer<void>();
  _RetryAccount(super.notes, super.ready, super.preferences);
  @override
  Future<void> refreshSyncAuthentication() async {
    refreshes++;
    if (!refreshStarted.isCompleted) refreshStarted.complete();
    if (refreshFailure != null) throw refreshFailure!;
    await refreshGate.future;
  }
}

void main() {
  late Directory dir;
  late NotesController notes;
  late _RecoveringCloud cloud;
  late SyncEngine engine;
  var phase = SyncPhase.local;
  String? message;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nexa-reconnect');
    notes = NotesController(FailingDisk(dir));
    await notes.load('account-a');
    cloud = _RecoveringCloud();
    phase = SyncPhase.local;
    message = null;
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
  test('manual Retry overrides a stale offline hint without claiming a partial probe restored all notes', () async {
    engine.connectivity(false);
    final note = Note(title: 'Keep my pending note');
    await notes.put(note);
    await cloud.emit(notes, fromCache: true);
    await engine.retry();
    expect(cloud.probes, 0);
    expect(cloud.docs, isEmpty);
    await engine.retry(forceReconnect: true);
    expect(cloud.probes, 1);
    expect(cloud.watchCount, 2);
    expect(cloud.docs[note.id]!.title, note.title);
    expect(notes.pending, isEmpty);
    expect(
      phase,
      SyncPhase.syncing,
      reason: 'Probe is not a full restoration.',
    );
    await cloud.emit(notes);
    expect(phase, SyncPhase.synced);
  });
  test('a real server snapshot recovers a missed connectivity event', () async {
    engine.connectivity(false);
    await cloud.emit(notes);
    expect(phase, SyncPhase.synced);
    final note = Note(title: 'Network proof permits upload');
    await notes.put(note);
    await engine.flush();
    expect(cloud.docs[note.id]!.title, note.title);
    expect(notes.pending, isEmpty);
  });
  test('an active cache-only listener is reconnected even without an onError event', () async {
    await cloud.emit(notes, fromCache: true);
    expect(phase, SyncPhase.offline);
    expect(message, contains('not confirmed'));
    await engine.retry();
    expect(cloud.probes, 1);
    expect(cloud.watchCount, 2);
    expect(phase, isNot(SyncPhase.synced));
    await cloud.emit(notes);
    expect(phase, SyncPhase.synced);
  });
  test(
    'denied server probes retain both the useful error and durable outbox',
    () async {
      engine.connectivity(false);
      final note = Note(title: 'Still on disk');
      await notes.put(note);
      cloud.connectionFailure = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'secret-path-or-token',
      );
      await engine.retry(forceReconnect: true);
      expect(phase, SyncPhase.error);
      expect(message, contains('[connection/access]'));
      expect(message, isNot(contains('secret-path-or-token')));
      expect(notes.pending, contains(note.id));
      expect((await notes.store.read('account-a')).pending, contains(note.id));
      cloud.connectionFailure = null;
      await engine.retry(forceReconnect: true);
      await cloud.emit(notes);
      expect(phase, SyncPhase.synced);
      expect(notes.pending, isEmpty);
    },
  );
  test(
    'a transient upload retries automatically ahead of the periodic sweep',
    () async {
      await cloud.emit(notes);
      cloud.uploadFailure = const SocketException('Temporary network loss');
      final note = Note(title: 'Saved before the connection dropped');
      await notes.put(note);
      await engine.flush();
      expect(phase, SyncPhase.offline);
      expect(message, contains('[upload/network]'));
      expect((await notes.store.read('account-a')).pending, contains(note.id));

      cloud.uploadFailure = null;
      cloud.uploadStarted = Completer<void>();
      await cloud.uploadStarted!.future.timeout(const Duration(seconds: 5));
      await engine
          .flush(); // Join the upload that the retry timer already started.
      expect(cloud.docs[note.id]!.title, note.title);
      expect((await notes.store.read('account-a')).pending, isEmpty);
      expect(phase, SyncPhase.synced);
    },
  );

  test(
    'an automatic probe leaves a listener that recovered on its own running',
    () async {
      await cloud.emit(notes, fromCache: true);
      cloud.probeGate = Completer<void>();
      final retry = engine.retry();
      expect(cloud.probes, 1);
      await cloud.emit(notes);
      expect(phase, SyncPhase.synced);
      cloud.probeGate!.complete();
      await retry;
      expect(cloud.watchCount, 1);
      expect(phase, SyncPhase.synced);
    },
  );

  test(
    'a newer offline event wins over an in-flight reconnect probe',
    () async {
      cloud.probeGate = Completer<void>();
      final note = Note(title: 'Disk copy stays in the outbox');
      await notes.put(note);
      final retry = engine.retry(forceReconnect: true);
      expect(cloud.probes, 1);
      engine.connectivity(false);
      cloud.probeGate!.complete();
      await retry;

      expect(cloud.watchCount, 1);
      expect(cloud.docs, isEmpty);
      expect((await notes.store.read('account-a')).pending, contains(note.id));
      expect(phase, SyncPhase.offline);
    },
  );

  test('unknown upload errors are not mislabeled Offline or hidden by a queued local edit', () async {
    cloud.uploadFailure = StateError('secret-note-title');
    final note = Note(title: 'Original');
    await notes.put(note);
    await engine.flush();
    expect(phase, SyncPhase.error);
    expect(message, contains('[upload/unknown]'));
    expect(message, isNot(contains('secret-note-title')));
    await notes.put(note.copyWith(title: 'New draft'));
    expect(phase, SyncPhase.error);
    expect(notes.pending, contains(note.id));
    cloud.uploadFailure = null;
    await engine.retry(forceReconnect: true);
    await cloud.emit(notes);
    expect(phase, SyncPhase.synced);
    expect(cloud.docs[note.id]!.title, 'New draft');
  });
  test('concurrent retries share one probe and close prevents a late replacement listener', () async {
    cloud.probeGate = Completer<void>();
    engine.connectivity(false);
    final note = Note(title: 'Keep during account close');
    await notes.put(note);
    final work = Future.wait([
      engine.retry(forceReconnect: true),
      engine.retry(forceReconnect: true),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(cloud.probes, 1);
    final closing = engine.close();
    cloud.probeGate!.complete();
    await work;
    await closing;
    expect(cloud.watchCount, 1);
    expect(cloud.docs, isEmpty);
    expect((await notes.store.read('account-a')).pending, contains(note.id));
  });
  test('bad cached note data remains a data error even with an offline connectivity hint', () async {
    engine.connectivity(false);
    cloud.listeners.last.addError(const FormatException('secret note data'));
    await Future<void>.delayed(Duration.zero);
    expect(phase, SyncPhase.error);
    expect(message, contains('[listener/data]'));
    expect(message, isNot(contains('secret note data')));
  });
  test('failed silent session refresh stops before cloud access and retains pending notes', () async {
    SharedPreferences.setMockInitialValues({});
    final account =
        _RetryAccount(notes, false, await SharedPreferences.getInstance())
          ..engine = engine
          ..refreshFailure = FirebaseException(
            plugin: 'firebase_auth',
            code: 'unauthenticated',
            message: 'secret token',
          );
    engine.connectivity(false);
    final note = Note(title: 'Keep until authenticated');
    await notes.put(note);
    try {
      await account.retry();
      expect(account.state.retrying, false);
      expect(account.state.phase, SyncPhase.error);
      expect(account.state.message, contains('[session/auth]'));
      expect(account.state.message, isNot(contains('secret token')));
      expect(cloud.probes, 0);
      expect(notes.pending, contains(note.id));
    } finally {
      account.dispose();
    }
  });
  test('resuming processes expired Trash without refreshing a healthy cloud session', () async {
    SharedPreferences.setMockInitialValues({});
    final account = _RetryAccount(
      notes,
      false,
      await SharedPreferences.getInstance(),
    )..engine = engine;
    account.refreshGate.complete();
    await cloud.emit(notes);
    final note = Note(title: 'Expired trash', isDeleted: true, deletedAt: 0);
    try {
      await notes.put(note);
      await account.resumeSync();
      expect(account.refreshes, 0);
      expect(cloud.probes, 0);
      expect(cloud.watchCount, 1);
      expect(cloud.docs[note.id]!.isPurged, isTrue);
    } finally {
      account.dispose();
    }
  });

  test('Settings retries coalesce silently refreshed sessions and clear the progress flag', () async {
    SharedPreferences.setMockInitialValues({});
    final account = _RetryAccount(
      notes,
      false,
      await SharedPreferences.getInstance(),
    )..engine = engine;
    engine.connectivity(false);
    try {
      final first = account.retry(), second = account.retry();
      await account.refreshStarted.future;
      expect(account.state.retrying, true);
      expect(account.refreshes, 1);
      account.refreshGate.complete();
      await Future.wait([first, second]);
      expect(account.state.retrying, false);
      expect(cloud.probes, 1);
      expect(cloud.watchCount, 2);
    } finally {
      account.dispose();
    }
  });
}
