import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/notes/domain/note.dart';

import 'sync_test.dart' show MemoryCloud;

void main() {
  const details = LoginDetails(
    platform: 'Steam 🎮',
    account: 'player@example.test',
    password: '  example: = secret  ',
  );
  Note sample() => Note(
    blocks: [NoteBlock(kind: BlockKind.login, login: details)],
  );

  test('login round-trip preserves exact fields and legacy block JSON', () {
    final note = sample();
    final restored = Note.fromJson(jsonDecode(jsonEncode(note.toJson())));
    expect(restored.blocks.single.login!.toJson(), details.toJson());
    expect(restored.isEmpty, false);
    final old = NoteBlock.text('Original paragraph');
    expect(old.toJson().containsKey('login'), false);
    expect(NoteBlock.fromJson(old.toJson()).toJson(), old.toJson());
    expect(Note(blocks: [NoteBlock(kind: BlockKind.login)]).isEmpty, true);
    expect(
      Note(
        blocks: [
          NoteBlock(
            kind: BlockKind.login,
            login: const LoginDetails(password: '  '),
          ),
        ],
      ).isEmpty,
      false,
      reason: 'Even a password-only entry must survive empty-note cleanup.',
    );
  });

  test(
    'metadata is searchable but passwords stay out of previews and search',
    () {
      final note = sample();
      expect(note.matches('steam player@example.test'), true);
      expect(note.matches('secret'), false);
      expect(note.preview, contains('Steam'));
      expect(note.preview, isNot(contains('secret')));
      expect(note.blocks.single.copyText, isNot(contains('secret')));
      expect(noteMarkdown(note), contains('Password: ${details.password}'));
    },
  );

  test('legacy conversion requires labelled fields and preserves extra prose', () {
    final converted = LoginDetails.fromLabelledText(
      'Platform: GitHub\nUsername: coder\nPassword:  sample: =  ',
    )!;
    expect(converted.platform, 'GitHub');
    expect(converted.account, 'coder');
    expect(converted.password, ' sample: =  ');
    expect(
      LoginDetails.fromLabelledText(
        'Email: example@test\nPassword: value\nKeep this recovery instruction.',
      ),
      isNull,
    );
    expect(
      LoginDetails.fromLabelledText(
        'Site: one\nSite: two\nEmail: example@test\nPassword: value',
      ),
      isNull,
    );
  });

  test('history captures field edits and restores every login field', () {
    final original = sample();
    final revision = NoteRevision.capture(
      original,
      original.updatedAt,
      RevisionReason.automatic,
    );
    final changed = original.copyWith(
      blocks: [
        original.blocks.single.copyWith(
          login: details.copyWith(password: 'changed'),
        ),
      ],
    );
    expect(contentFingerprint(changed), isNot(contentFingerprint(original)));
    final restored = NoteRevision.fromJson(revision.toJson()).applyTo(changed);
    expect(restored.blocks.single.login!.toJson(), details.toJson());
    expect(contentFingerprint(restored), contentFingerprint(original));
  });

  test(
    'offline logins survive disk restart and upload intact on reconnect',
    () async {
      final dir = await Directory.systemTemp.createTemp('nexa-logins');
      final cloud = MemoryCloud();
      final notes = NotesController(LocalStore(dir));
      await notes.load('alice');
      final engine = SyncEngine(notes, cloud, (_, _) {})..start();
      engine.connectivity(false);
      final note = sample();
      await notes.put(note);
      await engine.flush();
      expect(cloud.docs, isEmpty);
      await engine.close();
      notes.dispose();
      final restarted = NotesController(LocalStore(dir));
      await restarted.load('alice');
      expect(restarted.pending, contains(note.id));
      expect(
        restarted.notes.single.blocks.single.login!.toJson(),
        details.toJson(),
      );
      final reconnect = SyncEngine(restarted, cloud, (_, _) {})..start();
      await reconnect.flush();
      expect(
        cloud.docs[note.id]!.blocks.single.login!.toJson(),
        details.toJson(),
      );
      expect(restarted.pending, isEmpty);
      await reconnect.close();
      await restarted.load('bob');
      expect(restarted.notes, isEmpty);
      restarted.dispose();
      await cloud.stream.close();
      await dir.delete(recursive: true);
    },
  );
}
