import '../domain/note_revision.dart';

class VersionSnapshot {
  final List<NoteRevision> revisions;
  final bool fromCache;
  final int unreadable;
  const VersionSnapshot(
    this.revisions, {
    this.fromCache = false,
    this.unreadable = 0,
  });
}

abstract class VersionRemoteStore {
  Stream<VersionSnapshot> watchVersions(String noteId);
  Future<bool> uploadVersion(NoteRevision revision);
  Future<void> purgeVersions(String noteId);
}
