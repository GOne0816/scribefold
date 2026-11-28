import 'dart:async';

import '../../images/data/image_remote.dart';

import '../data/remote_store.dart';
import '../../history/data/version_remote_store.dart';
import '../../history/domain/history_ledger.dart';
import 'notes_controller.dart';
import 'sync_issue.dart';

export 'sync_issue.dart' show SyncPhase;

/// Local writes never wait for the network. The durable outbox is drained using
/// online transactions so timestamp ordering still holds after a long offline edit.
class SyncEngine {
  final NotesController notes;
  final RemoteStore remote;
  final void Function(SyncPhase, String?) onStatus;
  StreamSubscription<RemoteSnapshot>? _subscription;
  Timer? _outbox, _periodic, _recovery;
  int _recoveryAttempts = 0;
  Future<void>? _active, _restarting, _closing;
  Future<void> _snapshotWork = Future.value();
  bool _closed = false, _started = false, _online = true, _serverSeen = false;
  bool _watchFailed = false, _historyFailed = false;
  SyncIssue? _watchIssue, _writeIssue, _historyIssue;
  VersionRemoteStore? get _history =>
      remote is VersionRemoteStore ? remote as VersionRemoteStore : null;
  bool get _historyPending =>
      _history != null &&
      (notes.history.pending.isNotEmpty || notes.history.purges.isNotEmpty);
  int _watchGeneration = 0, _offlineGeneration = 0;
  bool? _fromCache;
  static const _deviceSaveMessage =
      'Some changes could not be saved to this device. Keep the app open, free storage and retry.';
  SyncEngine(this.notes, this.remote, this.onStatus);

  void start() {
    if (_started || _closed) return;
    _started = true;
    notes.onLocalChange = queue;
    notes.historyRemote = _history;
    _subscribe();
    _periodic = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_online && _recovery == null && _active == null) unawaited(retry());
    });
    queue();
  }

  void _subscribe() {
    if (_closed) return;
    final generation = ++_watchGeneration;
    try {
      _subscription = remote.watch().listen(
        (snapshot) {
          if (_closed || generation != _watchGeneration) return;
          _watchFailed = false;
          // Receipt-time proof outranks old connectivity hints. A later offline
          // event must still win while this snapshot waits for disk writes.
          if (!snapshot.fromCache) _online = true;
          final offlineGeneration = _offlineGeneration;
          // Stream.listen does not await async listeners. Serialize work and
          // retain it so close/account switching can await every cache write.
          _snapshotWork = _snapshotWork.then(
            (_) => _applySnapshot(snapshot, generation, offlineGeneration),
          );
        },
        onError: (Object error) => _watchStopped(generation, error),
        onDone: () => _watchStopped(generation),
      );
    } catch (error) {
      _watchStopped(generation, error);
    }
  }

  Future<void> _applySnapshot(
    RemoteSnapshot snapshot,
    int generation,
    int offlineGeneration,
  ) async {
    if (_closed || generation != _watchGeneration) return;
    try {
      await notes.merge(snapshot.notes);
      if (_closed || generation != _watchGeneration) return;
      await notes.purgeExpired();
      if (_closed || generation != _watchGeneration) return;
      _fromCache = snapshot.fromCache;
      _serverSeen =
          !snapshot.fromCache && offlineGeneration == _offlineGeneration;
      if (!_watchFailed) _watchIssue = null;
      _status();
      _scheduleWork();
    } catch (error) {
      if (!_closed && generation == _watchGeneration) {
        _watchFailed = true;
        _watchIssue = SyncIssue.from(error, 'restore');
        _status();
        _scheduleWork();
      }
    }
  }

  void _watchStopped(int generation, [Object? error]) {
    if (_closed || generation != _watchGeneration) return;
    // onDone follows onError; retain the useful original error code.
    if (!_watchFailed || error != null) {
      _watchIssue = SyncIssue.from(error, 'listener');
    }
    _watchFailed = true;
    _serverSeen = false;
    _status();
    _scheduleWork();
  }

  void connectivity(bool online) {
    if (_closed) return;
    _online = online;
    if (!online) {
      ++_offlineGeneration;
      _serverSeen = false;
      _cancelOutbox();
      _cancelRecovery();
      _recoveryAttempts = 0;
    }
    _status();
    if (online) unawaited(retry());
  }

  void _status() {
    if (_closed) return;
    final watchIssue = _watchFailed ? _watchIssue : null;
    final hardWriteFailure = _writeIssue?.retryAutomatically == false;
    final issue = hardWriteFailure ? _writeIssue : watchIssue ?? _writeIssue;
    if (notes.error != null) {
      onStatus(SyncPhase.error, _deviceSaveMessage);
    } else if (issue != null) {
      onStatus(issue.phase, issue.message);
    } else if (_historyFailed && _online) {
      onStatus(
        SyncPhase.error,
        _historyIssue?.message ?? 'Notes are saved. Version history could not sync; retry in Settings.',
      );
    } else {
      onStatus(
        (!_online || _fromCache == true)
            ? SyncPhase.offline
            : notes.pending.isNotEmpty ||
                  _historyPending ||
                  _active != null ||
                  !_serverSeen
            ? SyncPhase.syncing
            : SyncPhase.synced,
        (!_online || _fromCache == true)
            ? 'Cloud connection is not confirmed. Notes stay on this device. Tap Retry sync to reconnect.'
            : null,
      );
    }
  }

  void queue() {
    if (_closed) return;
    _status();
    _scheduleWork();
  }

  void _cancelOutbox() {
    _outbox?.cancel();
    _outbox = null;
  }

  void _cancelRecovery() {
    _recovery?.cancel();
    _recovery = null;
  }

  void _scheduleWork() {
    if (_closed || !_online || _active != null || _restarting != null) return;
    final watchNeedsRecovery = _watchFailed
        ? _watchIssue?.retryAutomatically == true
        : _fromCache == true;
    final writeNeedsRecovery =
        (_writeIssue ?? _historyIssue)?.retryAutomatically == true;
    if (watchNeedsRecovery || writeNeedsRecovery) {
      _cancelOutbox();
      _recovery ??= Timer(Duration(seconds: 1 << _recoveryAttempts), () {
        _recovery = null;
        if (_recoveryAttempts < 4) _recoveryAttempts++;
        unawaited(retry());
      });
      return;
    }

    _cancelRecovery();
    _recoveryAttempts = 0;
    final hasWork =
        _writeIssue == null &&
        (notes.pending.isNotEmpty || (_historyPending && !_historyFailed));
    if (hasWork && notes.error == null) {
      // Batch nearby edits without postponing a queued upload on each event.
      _outbox ??= Timer(const Duration(milliseconds: 250), () {
        _outbox = null;
        unawaited(flush());
      });
    }
  }

  /// Settings, app resume, reconnect and the periodic retry share this path.
  /// Uploading alone cannot recover a terminated Firestore watch.
  Future<void> retry({bool forceReconnect = false}) async {
    if (_closed) return;
    _cancelRecovery();
    try {
      if (forceReconnect) _online = true;
      if (_online && (forceReconnect || _watchNeedsRestart)) {
        await (_restarting ??= _recoverWatch(forceReconnect)
            .whenComplete(() => _restarting = null));
      }
      await flush();
    } catch (error) {
      if (!_closed && (forceReconnect || _watchNeedsRestart)) {
        _watchFailed = true;
        _watchIssue = SyncIssue.from(error, 'connection');
        _status();
      }
    } finally {
      _scheduleWork();
    }
  }

  bool get _watchNeedsRestart => _watchFailed || _fromCache == true;

  Future<void> _recoverWatch(bool forceReconnect) async {
    if (remote case RecoverableRemote recoverable) {
      await recoverable.reconnect();
    }
    if (_closed || !_online || !(forceReconnect || _watchNeedsRestart)) return;
    await _restartWatch();
  }

  Future<void> _restartWatch() async {
    ++_watchGeneration; // Ignore late events from the cancelled subscription.
    await _subscription?.cancel();
    if (_closed) return;
    _subscription = null;
    _fromCache = null;
    _serverSeen = false;
    _watchFailed = false;
    _watchIssue = null;
    _subscribe();
    _status();
  }

  Future<void> flush() {
    if (_closed || !_online) return Future.value();
    if (_active case final active?) return active;
    _cancelOutbox();
    if (notes.pending.isEmpty && !_historyPending && notes.error == null) {
      _writeIssue = null;
      _status();
      return Future.value();
    }
    return _active = _drain().whenComplete(() {
      _active = null;
      _status();
      _scheduleWork();
    });
  }

  Future<void> _drain() async {
    try {
      // A failed save leaves the draft/outbox in memory. Persist it successfully
      // before treating it as durable or sending it to the cloud.
      if (notes.error != null) await notes.persist();
      for (final id in notes.pending.toList()) {
        if (_closed || !_online) return;
        final local = notes.notes.where((n) => n.id == id).firstOrNull;
        if (local == null) continue;
        await notes.flush();
        if (notes.error != null) await notes.persist();
        final winner = await remote.reconcile(local);
        if (_closed) return;
        await notes.merge([winner]);
        final current = notes.notes.where((n) => n.id == id).firstOrNull;
        final acknowledged =
            current?.updatedAt == winner.updatedAt || winner.isPurged;
        if (acknowledged) notes.pending.remove(id);
        try {
          await notes.persist();
        } catch (_) {
          // Acknowledgement must reach disk too. Keep the in-memory retry entry
          // if storage failed; an idempotent transaction can safely resend it.
          if (acknowledged) notes.pending.add(id);
          rethrow;
        }
      }
      _writeIssue = null;
      await _drainHistory();
    } catch (error) {
      if (!_closed) {
        if (error is ImageSyncException) {
          _writeIssue = SyncIssue(SyncPhase.error, error.message);
        } else if (notes.error == null) {
          _writeIssue = SyncIssue.from(error, 'upload');
        }
      }
    }
  }

  Future<void> _drainHistory() async {
    final historyRemote = _history;
    if (historyRemote == null || _closed || !_online) return;
    _historyFailed = false;
    _historyIssue = null;
    try {
      for (final id in notes.history.purges.toList()) {
        if (_closed || !_online) return;
        await notes.flush();
        await historyRemote.purgeVersions(id);
        if (_closed) return;
        notes.history.acknowledgePurge(id);
        try {
          await notes.persist();
        } catch (_) {
          notes.history.cleaned.remove(id);
          notes.history.purges.add(id);
          notes.history.changed();
          rethrow;
        }
      }
      for (final revision in notes.history.waiting) {
        if (_closed || !_online) return;
        // A purge can arrive while the preceding version is uploading.
        if (!notes.history.pending.contains(HistoryLedger.key(revision))) {
          continue;
        }
        try {
          await notes.flush();
          final accepted = await historyRemote.uploadVersion(revision);
          if (_closed) return;
          if (accepted) {
            notes.history.acknowledge(revision);
          } else {
            notes.history.purge(revision.noteId);
          }
          try {
            await notes.persist();
          } catch (_) {
            if (accepted) {
              notes.history.pending.add(HistoryLedger.key(revision));
              notes.history.changed();
            }
            rethrow;
          }
        } catch (error) {
          final issue = SyncIssue.from(error, 'history');
          _historyFailed = true;
          _historyIssue ??= issue;
          if (notes.error != null || issue.retryAutomatically) rethrow;
          // One oversized/failed version must not starve other notes' history.
        }
      }
      notes.onHistoryChanged?.call();
    } catch (error) {
      _historyFailed = true;
      _historyIssue ??= SyncIssue.from(error, 'history');
      // History failures must never prevent a later current-note upload.
    }
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _closed = true;
    ++_watchGeneration;
    notes.onLocalChange = null;
    if (identical(notes.historyRemote, _history)) notes.historyRemote = null;
    _cancelOutbox();
    _cancelRecovery();
    _periodic?.cancel();
    await _subscription?.cancel();
    await _restarting;
    await _snapshotWork;
    await _active;
  }
}
