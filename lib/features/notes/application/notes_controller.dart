import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../data/local_store.dart';
import '../domain/note.dart';
import '../domain/note_template.dart';
import '../../history/domain/history_ledger.dart';
import '../../history/domain/note_revision.dart';
import '../../history/data/version_remote_store.dart';
import '../../settings/preferences.dart';
import '../../security/application/locked_card_tags.dart';
import '../../security/application/vault_crypto.dart';
import '../../reminders/application/reminder_service.dart';

final localStoreProvider = Provider<LocalStore>(
  (ref) => throw UnimplementedError(),
);
final StateNotifierProvider<NotesController, List<Note>> notesProvider =
    StateNotifierProvider<NotesController, List<Note>>(
      (ref) => NotesController(
        ref.watch(localStoreProvider),
        onHistoryChanged: () => ref.read(historyEpochProvider.notifier).state++,
        trashRetentionDays: () => ref.read(trashRetentionProvider),
        defaultAccent: () => ref.read(accentColorProvider),
        reconcileReminders: (owner, before, after) async {
          try {
            final service = ref.read(reminderServiceProvider);
            await service.reconcile(owner, before, after);
            if (service.available &&
                before != null &&
                !after.isDeleted &&
                !after.isPurged &&
                service.textChanged(before, after)) {
              final live = ref
                  .read(notesProvider)
                  .where((note) => note.id == after.id)
                  .firstOrNull;
              // An unlocked vault draft is not public reminder content.
              if (ref.read(notesProvider.notifier).owner == owner &&
                  live != null &&
                  !live.isDeleted &&
                  !live.isPurged &&
                  live.isLocked == after.isLocked) {
                await service.refreshText(owner, live);
              }
            }
          } catch (_) {
            // Reminder cleanup must not interrupt a durable note edit or sync.
          }
        },
        forgetLockedCardTags: (owner, id) async {
          try {
            await ref.read(vaultCryptoProvider).forgetCardTags(owner, id);
            if (ref.mounted) ref.invalidate(lockedCardTagsProvider(owner));
          } catch (_) {
            // A missing device cache does not block a durable note change.
          }
        },
      ),
    );
final historyEpochProvider = StateProvider<int>((ref) => 0);

class NotesController extends StateNotifier<List<Note>> {
  final LocalStore store;
  String owner = 'guest';
  final Set<String> pending = {};
  String? error;
  void Function()? onLocalChange;
  final void Function()? onHistoryChanged;
  HistoryLedger history = HistoryLedger();
  VersionRemoteStore? historyRemote;
  final _checkpointAt = <String, int>{};
  final _sessionCheckpoint = <String>{};
  Future<void>? _persistWork;
  String? _lastHistoryPayload;
  int _protectionGeneration = 0, _durableProtectionGeneration = 0;
  final int Function()? trashRetentionDays;
  final String Function()? defaultAccent;
  String get creationColor => defaultAccent?.call() ?? 'violet';
  final Future<void> Function(String owner, String id)? forgetLockedCardTags;
  final Future<void> Function(String owner, Note? before, Note after)?
  reconcileReminders;
  NotesController(
    this.store, {
    this.onHistoryChanged,
    this.trashRetentionDays,
    this.defaultAccent,
    this.forgetLockedCardTags,
    this.reconcileReminders,
  }) : super([]);
  List<Note> get notes => state;
  Future<void> load([String account = 'guest']) async {
    await flush();
    final snapshot = await store.read(account);
    final ledger = HistoryLedger.decode(await store.readHistory(account));
    owner = account;
    history = ledger;
    _lastHistoryPayload = null;
    _protectionGeneration = _durableProtectionGeneration = 0;
    _checkpointAt.clear();
    _sessionCheckpoint.clear();
    pending
      ..clear()
      ..addAll(snapshot.pending);
    state = snapshot.notes;
    for (final n in state.where((n) => n.isPurged)) {
      history.purge(n.id);
    }
    var cleanup = false;
    for (final n in state.where((n) => n.isLocked)) {
      cleanup |=
          history.versions(n.id).isNotEmpty ||
          history.pending.any((p) => p.startsWith('${n.id}/'));
      history.forgetProtected(n.id);
    }
    if (cleanup) await persist(protecting: true);
    onHistoryChanged?.call();
    await purgeExpired();
  }

  Future<void> persist({bool protecting = false}) {
    if (protecting) _protectionGeneration++;
    final generation = _protectionGeneration;
    final writeProtectionFirst = generation > _durableProtectionGeneration;
    final workspace = owner, snapshot = [...state], outbox = {...pending};
    final journal = history.encode();
    final operation = (_persistWork ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) async {
          try {
            // First-lock migration must make encrypted history durable before
            // clearing its old journal. Ordinary edits retain checkpoint-first order.
            if (writeProtectionFirst) {
              await store.write(workspace, snapshot, outbox);
              // Failed first writes retain their ordering requirement on every
              // retry, including sync retries and overlapping remote migrations.
              if (owner == workspace &&
                  generation > _durableProtectionGeneration) {
                _durableProtectionGeneration = generation;
              }
            }
            // Checkpoints must reach disk before the note they protect is replaced.
            // Cached JSON avoids encoding/writing the history on every keystroke.
            if (_lastHistoryPayload != journal) {
              await store.writeHistory(workspace, journal);
              if (owner == workspace) _lastHistoryPayload = journal;
            }
            if (!writeProtectionFirst) {
              await store.write(workspace, snapshot, outbox);
            }
            if (owner == workspace) error = null;
          } catch (_) {
            if (owner == workspace) {
              error = 'Could not save to this device. Check available storage.';
            }
            rethrow;
          }
        });
    _persistWork = operation;
    return operation;
  }

  Future<void> flush() async {
    await _persistWork;
    await store.flush();
  }

  void beginEditing(String id) {
    final note = state.where((n) => n.id == id).firstOrNull;
    if (note == null || note.isPurged) return;
    if (note.isEmpty) {
      _checkpointAt[id] = clock.now().millisecondsSinceEpoch;
      _sessionCheckpoint.remove(id);
    } else {
      _sessionCheckpoint.add(id);
    }
  }

  void _capture(
    Note before,
    Note after,
    int now, {
    bool force = false,
    RevisionReason reason = RevisionReason.automatic,
  }) {
    if (!force &&
        !_sessionCheckpoint.contains(before.id) &&
        now - (_checkpointAt[before.id] ?? now) <
            const Duration(minutes: 2).inMilliseconds) {
      return;
    }
    if (before.isLocked || after.isLocked) return;
    if (contentFingerprint(before) == contentFingerprint(after)) return;
    history.record(before, now, reason);
    _checkpointAt[before.id] = now;
    _sessionCheckpoint.remove(before.id);
    onHistoryChanged?.call();
  }

  Future<void> put(
    Note note, {
    bool markEdited = true,
    bool forceCheckpoint = false,
  }) async {
    final workspace = owner;
    final previous = state.where((n) => n.id == note.id).firstOrNull;
    if (note.isLocked) history.forgetProtected(note.id);
    final stamp = clock.now().millisecondsSinceEpoch;
    if (note.isPurged) {
      history.purge(note.id);
      onHistoryChanged?.call();
    } else if (previous != null) {
      _capture(
        previous,
        note,
        stamp,
        force: forceCheckpoint,
        reason: forceCheckpoint
            ? RevisionReason.beforeRestore
            : RevisionReason.automatic,
      );
    } else {
      _checkpointAt[note.id] = stamp;
    }
    final saved = note.copyWith(
      updatedAt: !markEdited
          ? note.createdAt
          : stamp > (previous?.updatedAt ?? 0)
          ? stamp
          : previous!.updatedAt + 1,
    );
    state = [...state.where((n) => n.id != saved.id), saved];
    pending.add(saved.id);
    await persist(protecting: note.isLocked && previous?.isLocked != true);
    await reconcileReminders?.call(workspace, previous, saved);
    if (note.isPurged || (previous?.isLocked == true && !note.isLocked)) {
      await forgetLockedCardTags?.call(workspace, note.id);
    }
    onLocalChange?.call();
  }

  Future<Note> create({List<String> labels = const []}) async {
    final n = Note(
      color: creationColor,
      labels: labels
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList(),
    );
    await put(n, markEdited: false);
    return n;
  }

  /// Label management includes Archive and Trash so restoring a note cannot
  /// resurrect an old label. Encrypted labels remain private until unlocked.
  Future<void> changeLabel(String from, String? to) async {
    final workspace = owner;
    final replacement = to?.trim();
    if (from.isEmpty || replacement == from) return;
    if (replacement != null &&
        (replacement.isEmpty || replacement.length > 80)) {
      throw ArgumentError('Use a label from 1 to 80 characters.');
    }
    final stamp = clock.now().millisecondsSinceEpoch;
    state = [
      for (final n in state)
        if (!n.isLocked && !n.isPurged && n.labels.contains(from))
          (() {
            final labels = <String>{
              for (final l in n.labels)
                if (l != from) l,
              ?replacement,
            }.toList();
            final updated = n.copyWith(
              labels: labels,
              updatedAt: stamp > n.updatedAt ? stamp : n.updatedAt + 1,
            );
            pending.add(n.id);
            return updated;
          })()
        else
          n,
    ];
    await persist();
    onLocalChange?.call();
    await store.updateTemplates(workspace, (items) {
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        if (!item.labels.contains(from)) continue;
        items[i] = NoteTemplate.fromJson({
          ...item.toJson(),
          'labels': <String>{
            for (final label in item.labels)
              if (label != from) label,
            ?replacement,
          }.toList(),
        });
      }
    });
  }

  Future<void> purgeExpired() async {
    final workspace = owner;
    final now = clock.now().millisecondsSinceEpoch;
    final trashed = state
        .where((n) => n.isDeleted && !n.isPurged && n.deletedAt != null)
        .toList();
    if (trashed.isEmpty) return;
    final retention = trashRetentionDays?.call() ?? 30;
    for (final note in trashed) {
      if (!note.expiredAt(now, retentionDays: retention)) continue;
      if (!mounted || owner != workspace) return;
      // A restore/sync may have changed the next note while the previous purge
      // waited for disk. Never purge that restored note from the old snapshot.
      final current = state.where((n) => n.id == note.id).firstOrNull;
      final currentRetention = trashRetentionDays?.call() ?? 30;
      if (current != null &&
          current.expiredAt(now, retentionDays: currentRetention)) {
        await purge(current);
      }
    }
  }

  Future<void> purge(Note note) => put(
    note.copyWith(
      title: '',
      blocks: [],
      removeLock: true,
      labels: [],
      isDeleted: true,
      isPurged: true,
    ),
  );
  Future<void> trash(Note note) => put(
    note.copyWith(
      isDeleted: true,
      deletedAt: clock.now().millisecondsSinceEpoch,
    ),
  );
  Future<void> merge(Iterable<Note> remote) async {
    final workspace = owner;
    final clearedTags = <String>{};
    final changedNotes = <(Note?, Note)>[];
    var protecting = false, notesChanged = false, historyChanged = false;
    final map = {for (final n in state) n.id: n};
    for (final n in remote) {
      final previous = map[n.id];
      final winner = previous == null ? n : newest(previous, n);
      notesChanged |= !identical(previous, winner);
      if (!identical(previous, winner)) changedNotes.add((previous, winner));
      if (!identical(previous, winner) &&
          (winner.isPurged ||
              (previous?.isLocked == true && !winner.isLocked))) {
        clearedTags.add(winner.id);
      }
      if (winner.isPurged) {
        historyChanged |= history.purge(n.id);
      } else if (previous != null && !identical(previous, winner)) {
        _capture(
          previous,
          winner,
          clock.now().millisecondsSinceEpoch,
          force: true,
          reason: RevisionReason.remote,
        );
        _sessionCheckpoint.add(n.id);
      }
      if (winner.isLocked) {
        protecting |= previous?.isLocked != true;
        historyChanged |= history.forgetProtected(n.id);
      }
      map[n.id] = winner;
    }
    // Firestore may deliver the same notes again when only metadata changes.
    if (!notesChanged && !historyChanged && error == null) return;
    if (notesChanged) state = map.values.toList();
    await persist(protecting: protecting);
    for (final (before, after) in changedNotes) {
      await reconcileReminders?.call(workspace, before, after);
    }
    for (final id in clearedTags) {
      await forgetLockedCardTags?.call(workspace, id);
    }
    onHistoryChanged?.call();
  }

  Future<Note> restoreVersion(
    String noteId,
    String revisionId,
    String workspace,
  ) async {
    if (owner != workspace) throw StateError('The account changed.');
    final current = state.where((n) => n.id == noteId).firstOrNull;
    final revision = history
        .versions(noteId)
        .where((r) => r.id == revisionId)
        .firstOrNull;
    if (current == null ||
        current.isDeleted ||
        current.isPurged ||
        revision == null) {
      throw StateError('This version is no longer available.');
    }
    await put(revision.applyTo(current), forceCheckpoint: true);
    if (owner != workspace) throw StateError('The account changed.');
    return state.firstWhere((n) => n.id == noteId);
  }

  Future<void> mergeVersions(
    String noteId,
    VersionSnapshot snapshot,
    String workspace,
  ) async {
    if (owner != workspace) return;
    final note = state.where((n) => n.id == noteId).firstOrNull;
    if (note == null || note.isPurged || note.isLocked) return;
    history.merge(
      noteId,
      snapshot.revisions,
      authoritative: !snapshot.fromCache,
    );
    onHistoryChanged?.call();
    await persist();
  }
}
