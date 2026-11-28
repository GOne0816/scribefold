import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/account_controller.dart';
import '../../history/domain/note_revision.dart';

/// Initial protection must include authoritative older cloud versions before
/// replacing plaintext history. Editing an already locked note works offline.
abstract interface class VaultRemote {
  /// Fail before asking for Google verification when the server is unreachable.
  Future<void> checkLockConnection(String noteId);
  Future<List<NoteRevision>> historyForLock(String noteId);
}

// Resolve at use time: account engines change after sign-in or account switch.
final vaultHistoryProvider = Provider<VaultRemote? Function()>(
  (ref) => () {
    final remote = ref.read(accountProvider.notifier).engine?.remote;
    return remote is VaultRemote ? remote as VaultRemote : null;
  },
);
