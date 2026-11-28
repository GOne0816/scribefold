import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../images/data/image_files.dart';
import '../../images/data/image_remote.dart';
import '../../images/domain/note_image.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../history/data/version_remote_store.dart';
import '../../history/domain/note_revision.dart';

import '../domain/note.dart';
import 'firestore_note_codec.dart';
import '../../security/application/vault_remote.dart';
import '../../security/application/vault_failure.dart';

class RemoteSnapshot {
  final List<Note> notes;
  final bool fromCache;
  RemoteSnapshot(this.notes, {this.fromCache = false});
}

abstract class RemoteStore {
  Stream<RemoteSnapshot> watch();
  Future<Note> reconcile(Note local);
}

/// Manual retry must test the actual cloud, independent of stale device hints.
abstract interface class RecoverableRemote {
  Future<void> reconnect();
}

class FirestoreStore
    implements
        RemoteStore,
        VersionRemoteStore,
        ImageRemote,
        VaultRemote,
        RecoverableRemote {
  final FirebaseFirestore firestore;
  final String uid;
  final ImageFiles? files;
  final _uploadedImages = <String>{};
  FirestoreStore(this.firestore, this.uid, {this.files});
  @override
  Future<void> reconnect() async {
    await firestore.enableNetwork().timeout(const Duration(seconds: 10));
    // The probe confirms reachability, not restoration of the whole workspace.
    // Only the full notes listener may establish the engine's Synced status.
    await collection
        .limit(1)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 12));
  }

  CollectionReference<Map<String, dynamic>> _images(String noteId) =>
      collection.doc(noteId).collection('images');

  Uint8List _imageBytes(Map<String, dynamic> data, NoteImage image) {
    final reference = NoteImage.fromJson({
      ...data,
      if (data['mime'] == 'application/octet-stream') 'encrypted': true,
    });
    final blob = data['bytes'];
    if (reference != image ||
        data['mime'] !=
            (image.encrypted ? 'application/octet-stream' : 'image/jpeg') ||
        blob is! Blob) {
      throw const ImageSyncException(
        'A cloud image is damaged. Restore it from another device or replace it.',
      );
    }
    final bytes = blob.bytes;
    if (bytes.length != image.byteLength ||
        sha256.convert(bytes).toString() != image.id) {
      throw const ImageSyncException(
        'A cloud image is incomplete or damaged. Restore it from another device or replace it.',
      );
    }
    return bytes;
  }

  @override
  Future<Uint8List?> downloadImage(String noteId, NoteImage image) async {
    final snapshot = await _images(noteId).doc(image.id).get();
    return snapshot.exists ? _imageBytes(snapshot.data()!, image) : null;
  }

  // Bounded attachment batches complete before publishing note/history refs.
  // This also handles many photos imported offline without hitting a single
  // transaction's request limit. Each batch rechecks the parent tombstone.
  Future<void> _uploadImages(Note note) async {
    final pending = {
      for (final image in note.images)
        if (!_uploadedImages.contains('${note.id}/${image.id}'))
          image.id: NoteBlock(kind: BlockKind.image, image: image),
    }.values.toList();
    for (var start = 0; start < pending.length; start += 6) {
      final batch = pending.sublist(
        start,
        (start + 6).clamp(0, pending.length),
      );
      final uploaded = await firestore.runTransaction<bool>(
        (transaction) async {
          final parent = await transaction.get(collection.doc(note.id));
          if (parent.data()?['isPurged'] == true) return false;
          final images = await _prepareImages(
            transaction,
            note.copyWith(blocks: batch, removeLock: true),
          );
          for (final entry in images.entries) {
            transaction.set(entry.key, entry.value);
          }
          return true;
        },
        timeout: const Duration(seconds: 30),
        maxAttempts: 3,
      );
      if (!uploaded) return;
      for (final block in batch) {
        _uploadedImages.add('${note.id}/${block.image!.id}');
      }
    }
  }

  Future<Map<DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>>
  _prepareImages(Transaction transaction, Note note) async {
    final writes =
        <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
    final unique = {for (final image in note.images) image.id: image};
    for (final image in unique.values) {
      if (_uploadedImages.contains('${note.id}/${image.id}')) continue;
      final document = _images(note.id).doc(image.id);
      final file = await files?.existing(uid, image);
      final existing = await transaction.get(document);
      if (existing.exists) {
        final bytes = _imageBytes(existing.data()!, image);
        if (file == null && files != null) {
          await files!.write(uid, image, bytes);
        }
        continue;
      }
      if (file == null) {
        throw const ImageSyncException(
          'Image is not available on this device. Open it online and retry.',
        );
      } else {
        final bytes = await file.readAsBytes();
        // Validate the immutable file before publishing its hash reference.
        if (bytes.length != image.byteLength ||
            sha256.convert(bytes).toString() != image.id) {
          throw const ImageSyncException(
            'An image on this device is damaged. Open its synced copy or replace it.',
          );
        }
        writes[document] = {
          'id': image.id,
          'width': image.width,
          'height': image.height,
          'byteLength': image.byteLength,
          'mime': image.encrypted ? 'application/octet-stream' : 'image/jpeg',
          'bytes': Blob(bytes),
          if (!image.encrypted && note.unlockProof != null)
            'unlockProof': note.unlockProof,
        };
      }
    }
    return writes;
  }

  CollectionReference<Map<String, dynamic>> get collection =>
      firestore.collection('users').doc(uid).collection('notes');
  @override
  Stream<RemoteSnapshot> watch() => collection
      .snapshots(includeMetadataChanges: true)
      .map(
        (snapshot) => RemoteSnapshot(
          snapshot.docs
              .map((doc) => Note.fromJson({...doc.data(), 'id': doc.id}))
              .toList(),
          fromCache: snapshot.metadata.isFromCache,
        ),
      );
  @override
  Future<Note> reconcile(Note local) async {
    await _uploadImages(local);
    final winner = await firestore.runTransaction<Note>(
      (transaction) async {
        final doc = collection.doc(local.id);
        final snapshot = await transaction.get(doc);
        final remote = snapshot.exists
            ? Note.fromJson({...snapshot.data()!, 'id': snapshot.id})
            : null;
        final winner = remote == null ? local : newest(local, remote);
        if (!identical(winner, remote)) {
          transaction.set(doc, firestoreNoteData(winner));
        }
        return winner;
      },
      timeout: const Duration(seconds: 30),
      maxAttempts: 3,
    );
    for (final image in winner.images) {
      _uploadedImages.add('${winner.id}/${image.id}');
    }
    if (winner.isLocked && !winner.isPurged) await _cleanupLegacy(winner.id);
    if (!winner.isLocked && winner.unlockProof != null) {
      // Deleting a known recovery record never downloads/caches its key. Wait
      // until the server parent is ordinary before retiring its recovery path.
      final epoch = sha256
          .convert(base64Decode(winner.unlockProof!))
          .toString();
      await collection
          .doc(winner.id)
          .collection('recovery')
          .doc(epoch)
          .delete();
    }
    return winner;
  }

  @override
  Future<void> checkLockConnection(String noteId) async {
    await _lockParent(noteId);
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _lockParent(
    String noteId,
  ) async {
    final parent = await collection
        .doc(noteId)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 12));
    final data = parent.data();
    if (data != null) {
      final remote = Note.fromJson(data);
      if (remote.isPurged || remote.isLocked) {
        throw const VaultSetupFailure(VaultStage.history, 'changed');
      }
    }
    return parent;
  }

  @override
  Future<List<NoteRevision>> historyForLock(String noteId) async {
    final parent = await _lockParent(noteId);
    // A new local note has no cloud versions yet. Querying that collection is
    // correctly denied by rules until a parent exists; a server-confirmed
    // missing parent must therefore mean no accessible cloud history, not error.
    if (!parent.exists) return [];
    final snapshot = await _versions(noteId)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 12));
    // Fail closed rather than clearing a version we could not encrypt.
    return snapshot.docs.map((d) => NoteRevision.fromJson(d.data())).toList();
  }

  Future<void> _cleanupLegacy(String noteId) async {
    for (final query in [
      _versions(noteId).limit(150),
      _images(noteId).where('mime', isEqualTo: 'image/jpeg').limit(150),
    ]) {
      while (true) {
        final old = await query.get(const GetOptions(source: Source.server));
        if (old.docs.isEmpty) break;
        final cleaned = await firestore.runTransaction<bool>((t) async {
          final parent = await t.get(collection.doc(noteId));
          if (!parent.exists || !Note.fromJson(parent.data()!).isLocked) {
            return false;
          }
          for (final doc in old.docs) {
            t.delete(doc.reference);
          }
          return true;
        });
        if (!cleaned) return;
        for (final doc in old.docs) {
          _uploadedImages.remove('$noteId/${doc.id}');
        }
      }
    }
  }

  CollectionReference<Map<String, dynamic>> _versions(String noteId) =>
      collection.doc(noteId).collection('versions');

  @override
  Stream<VersionSnapshot> watchVersions(String noteId) =>
      _versions(noteId)
          .orderBy('capturedAt', descending: true)
          .limit(30)
          .snapshots(includeMetadataChanges: true)
          .map((snapshot) {
            final revisions = <NoteRevision>[];
            var unreadable = 0;
            for (final doc in snapshot.docs) {
              try {
                final revision = NoteRevision.fromJson(doc.data());
                if (revision.id != doc.id || revision.noteId != noteId) {
                  throw const FormatException('Version path mismatch.');
                }
                revisions.add(revision);
              } catch (_) {
                unreadable++;
              }
            }
            return VersionSnapshot(
              revisions,
              fromCache: snapshot.metadata.isFromCache,
              unreadable: unreadable,
            );
          });

  @override
  Future<bool> uploadVersion(NoteRevision revision) async {
    // Leave room for Firestore's document overhead and UTF-8 field names.
    if (utf8.encode(revision.contentJson).length > 800000) {
      throw StateError('Version exceeds the cloud history size limit.');
    }
    await _uploadImages(revision.applyTo(Note(id: revision.noteId)));
    final accepted = await firestore.runTransaction<bool>(
      (transaction) async {
        final parent = await transaction.get(collection.doc(revision.noteId));
        if (!parent.exists || parent.data()?['isPurged'] == true) return false;
        final doc = _versions(revision.noteId).doc(revision.id);
        final existing = await transaction.get(doc);
        if (!existing.exists) {
          transaction.set(doc, {
            ...revision.toJson(),
            'storedAt': FieldValue.serverTimestamp(),
          });
        }
        return true;
      },
      timeout: const Duration(seconds: 30),
      maxAttempts: 3,
    );
    if (accepted) {
      // Query the server: a partial offline cache must never decide retention.
      final older = await _versions(revision.noteId)
          .orderBy('capturedAt', descending: true)
          .limit(230)
          .get(const GetOptions(source: Source.server));
      if (older.docs.length > 30) {
        final batch = firestore.batch();
        for (final doc in older.docs.skip(30)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    return accepted;
  }

  @override
  Future<void> purgeVersions(String noteId) async {
    // Deleting a parent doesn't cascade. Attachments share the durable purge
    // queue with versions, retained across retries and process restarts.
    for (final collection in [_images(noteId), _versions(noteId)]) {
      while (true) {
        final snapshot = await collection
            .limit(200)
            .get(const GetOptions(source: Source.server));
        if (snapshot.docs.isEmpty) break;
        final batch = firestore.batch();
        for (final doc in snapshot.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    _uploadedImages.removeWhere((key) => key.startsWith('$noteId/'));
  }
}
