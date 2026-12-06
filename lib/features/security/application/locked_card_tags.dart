import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notes/domain/note.dart';
import 'vault_crypto.dart';

final lockedCardTagsProvider =
    FutureProvider.family<Map<String, List<String>>, String>(
      (ref, owner) => ref.watch(vaultCryptoProvider).readCardTags(owner),
    );

/// The first 16 Base64 characters encode the native AES-GCM body's random nonce.
String lockedCardBody(Note note) {
  final sealed = note.sealed!;
  final nonce = sealed.payload.length < 16
      ? sealed.payload
      : sealed.payload.substring(0, 16);
  return '${sealed.salt}/$nonce';
}

List<String> labelsForLockedCard(Note note, Map<String, List<String>> saved) {
  final entry = saved[note.id];
  return entry != null &&
          entry.isNotEmpty &&
          entry.first == lockedCardBody(note)
      ? entry.skip(1).toList(growable: false)
      : const [];
}
