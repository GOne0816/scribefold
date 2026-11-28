import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notes/application/notes_controller.dart';
import '../data/image_remote.dart';
import '../../settings/account_controller.dart';
import '../domain/note_image.dart';
import '../../security/application/vault_manager.dart';

// Stable immutable keys prevent a fresh load/flicker on every note save.
typedef ImageRequest = ({String owner, String noteId, NoteImage image});
final noteImageFileProvider = FutureProvider.autoDispose
    .family<File?, ImageRequest>((ref, request) async {
      final session = ref
          .watch(vaultManagerProvider)
          .session(request.owner, request.noteId);
      if (session != null) return session.image(request.image);
      final note = ref
          .read(notesProvider)
          .where((n) => n.id == request.noteId)
          .firstOrNull;
      if (note?.isLocked == true) return null;
      final store = ref.read(localStoreProvider).images;
      final account = ref.watch(
        accountProvider.select(
          (state) => (state.user?.uid, state.configured, state.phase),
        ),
      );
      final existing = await store.existing(request.owner, request.image);
      if (existing != null) return existing;
      if (account.$1 != request.owner || !account.$2) return null;
      final remote = ref.read(accountProvider.notifier).engine?.remote;
      if (remote is! ImageRemote) return null;
      final bytes = await (remote as ImageRemote).downloadImage(
        request.noteId,
        request.image,
      );
      return bytes == null
          ? null
          : store.write(request.owner, request.image, bytes);
    });
