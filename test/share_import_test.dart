import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/sharing/application/share_importer.dart';
import 'package:scribefold/features/sharing/data/share_inbox.dart';
import 'package:scribefold/features/sharing/domain/shared_text.dart';

import 'ui_test.dart' show FailingMemoryStore;

SharedText receipt({
  String text = 'A shared thought',
  String subject = '',
  String id = '01234567-89ab-4cde-8012-0123456789ab',
  String? owner,
}) => SharedText(
  id: id,
  text: text,
  subject: subject,
  receivedAt: 1794020000000,
  owner: owner,
);

class FakeShareInbox implements ShareInbox {
  final items = <SharedText>[];
  void Function()? changed;
  Future<void> Function()? onClaim;
  bool failAck = false;
  int acknowledged = 0, claims = 0;
  void send(SharedText item) {
    items.add(item);
    changed?.call();
  }

  @override
  void listen(void Function() onChanged) => changed = onChanged;
  @override
  Future<List<SharedText>> pending() async => [...items];
  @override
  Future<SharedText> claim(String id, String owner) async {
    claims++;
    final index = items.indexWhere((r) => r.id == id);
    final current = items[index];
    final claimed = SharedText(
      id: current.id,
      text: current.text,
      subject: current.subject,
      receivedAt: current.receivedAt,
      owner: current.owner ?? owner,
    );
    items[index] = claimed;
    await onClaim?.call();
    return claimed;
  }

  @override
  Future<void> acknowledge(String id) async {
    if (failAck) throw StateError('Native disk unavailable');
    acknowledged++;
    items.removeWhere((r) => r.id == id);
  }

  @override
  void dispose() => changed = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('shared subjects, Unicode, empty lines and web links retain plain-text content', () {
    final note = receipt(
      text: 'First line\r\n\r\nhttps://example.com/path?q=hello',
      subject: 'An article',
    ).toNote();
    expect(note.title, 'An article');
    expect(receipt(subject: 'A' * 140).toNote().title, 'A' * 140);
    expect(note.blocks.map((b) => b.text), [
      'First line',
      '',
      'https://example.com/path?q=hello',
    ]);
    expect(
      (note.blocks.last.delta.first['attributes'] as Map)['link'],
      'https://example.com/path?q=hello',
    );
    expect(note.createdAt, 1794020000000);
    expect(note.createdAt, note.updatedAt);
    expect(
      receipt(text: 'https://www.example.com/a').toNote().title,
      'example.com',
    );
    final emoji = receipt(text: List.filled(100, '🙂').join()).toNote();
    expect(emoji.title.runes.length, 80);
    expect(emoji.blocks.single.text.runes.length, 100);
    expect(
      receipt(text: 'javascript:alert(1)')
          .toNote()
          .blocks
          .single
          .delta
          .first['attributes'],
      isNull,
    );
  });

  test('malformed and oversized channel receipts are rejected', () {
    final good = <Object?, Object?>{
      'id': receipt().id,
      'text': 'hello',
      'subject': '',
      'receivedAt': 1794020000000,
    };
    expect(SharedText.fromMap(good).text, 'hello');
    for (final bad in [
      {...good, 'id': '../wrong'},
      {...good, 'text': ' '},
      {...good, 'text': 'x' * 120001},
      {...good, 'text': 'x\n' * 1000},
      {...good, 'owner': 123},
      {...good, 'receivedAt': null},
    ]) {
      expect(() => SharedText.fromMap(bad), throwsFormatException);
    }
  });

  test(
    'local import persists an outbox entry before acknowledging the receipt',
    () async {
      final store = FailingMemoryStore();
      final notes = NotesController(store, defaultAccent: () => 'pink');
      addTearDown(notes.dispose);
      await notes.load();
      final source = FakeShareInbox()..send(receipt());
      final saved = await ShareImporter(
        notes,
        source,
      ).import(source.items.single, () => true);
      expect(saved!.id, receipt().noteId);
      expect(saved.color, 'pink');
      expect(source.items, isEmpty);
      final disk = await store.read('guest');
      expect(disk.notes.single.id, saved.id);
      expect(disk.pending, contains(saved.id));
    },
  );

  test('failed local save keeps the receipt and retry saves one note and wakes sync', () async {
    final store = FailingMemoryStore();
    final notes = NotesController(store);
    addTearDown(notes.dispose);
    await notes.load();
    final source = FakeShareInbox()..send(receipt());
    final importer = ShareImporter(notes, source);
    store.failWrites = true;
    await expectLater(
      importer.import(source.items.single, () => true),
      throwsA(isA<FileSystemException>()),
    );
    expect(source.acknowledged, 0);
    expect(source.items.length, 1);
    int changes = 0;
    notes.onLocalChange = () => changes++;
    store.failWrites = false;
    await importer.import(source.items.single, () => true);
    expect(notes.notes.length, 1);
    expect((await store.read('guest')).notes.length, 1);
    expect(source.items, isEmpty);
    expect(changes, 1);
  });

  test('process restart after failed acknowledgement preserves edits and avoids duplicate import', () async {
    final dir = await Directory.systemTemp.createTemp('nexa-share-');
    addTearDown(() => dir.delete(recursive: true));
    var notes = NotesController(LocalStore(dir));
    await notes.load();
    final source = FakeShareInbox()
      ..send(receipt())
      ..failAck = true;
    await expectLater(
      ShareImporter(notes, source).import(source.items.single, () => true),
      throwsStateError,
    );
    await notes.put(notes.notes.single.copyWith(title: 'Edited before retry'));
    final stamp = notes.notes.single.updatedAt;
    notes.dispose();
    notes = NotesController(LocalStore(dir));
    addTearDown(notes.dispose);
    await notes.load();
    source.failAck = false;
    await ShareImporter(notes, source).import(source.items.single, () => true);
    expect(notes.notes.single.title, 'Edited before retry');
    expect(notes.notes.single.updatedAt, stamp);
    expect(source.items, isEmpty);
  });

  test('onboarding/auth waits and account changes never import into another workspace', () async {
    final notes = NotesController(FailingMemoryStore());
    addTearDown(notes.dispose);
    await notes.load();
    final source = FakeShareInbox()..send(receipt());
    final importer = ShareImporter(notes, source);
    expect(await importer.import(source.items.single, () => false), isNull);
    expect(source.claims, 0);
    source.onClaim = () => notes.load('another-account');
    expect(await importer.import(source.items.single, () => true), isNull);
    expect(notes.notes, isEmpty);
    source.onClaim = null;
    expect(await importer.import(source.items.single, () => true), isNull);
    expect(source.acknowledged, 0);
    await notes.load('guest');
    expect(await importer.import(source.items.single, () => true), isNotNull);
    expect(notes.notes.length, 1);
  });

  test('retries do not resurrect deleted shares and migration can acknowledge a guest receipt', () async {
    final notes = NotesController(FailingMemoryStore());
    addTearDown(notes.dispose);
    await notes.load();
    final source = FakeShareInbox()
      ..send(receipt())
      ..failAck = true;
    await expectLater(
      ShareImporter(notes, source).import(source.items.single, () => true),
      throwsStateError,
    );
    final captured = notes.notes.single;
    await notes.load('google-account');
    await notes.put(captured);
    await notes.purge(notes.notes.single);
    source.failAck = false;
    expect(
      await ShareImporter(
        notes,
        source,
      ).import(source.items.single, () => true),
      isNull,
    );
    expect(notes.notes.single.isPurged, true);
    expect(notes.notes.single.blocks, isEmpty);
    expect(source.items, isEmpty);
  });
}
