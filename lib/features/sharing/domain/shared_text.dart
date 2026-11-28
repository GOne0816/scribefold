import '../../notes/domain/note.dart';

/// Native receipts keep a stable ID until the local note is durably saved.
class SharedText {
  final String id, text, subject;
  final String? owner;
  final int receivedAt;
  const SharedText({
    required this.id,
    required this.text,
    required this.subject,
    required this.receivedAt,
    this.owner,
  });

  factory SharedText.fromMap(Map<Object?, Object?> map) {
    final id = map['id'], text = map['text'], subject = map['subject'];
    final stamp = map['receivedAt'], owner = map['owner'];
    if (id is! String ||
        !RegExp(r'^[a-f0-9-]{36}$').hasMatch(id) ||
        text is! String ||
        text.trim().isEmpty ||
        text.length > 120000 ||
        '\n'.allMatches(text).length >= 1000 ||
        subject is! String ||
        subject.length > 512 ||
        stamp is! int ||
        stamp <= 0 ||
        (owner != null && owner is! String)) {
      throw const FormatException('Invalid shared text receipt.');
    }
    return SharedText(
      id: id,
      text: text,
      subject: subject,
      receivedAt: stamp,
      owner: owner as String?,
    );
  }

  String get noteId => 'share_$id';
  Note toNote() {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final first = lines.firstWhere((s) => s.trim().isNotEmpty).trim();
    final url = _webLink(first);
    final title = subject.trim().isNotEmpty
        ? subject.replaceAll(RegExp(r'[\r\n]+'), ' ').trim()
        : url?.host.replaceFirst(RegExp(r'^www\.'), '') ?? first;
    return Note(
      id: noteId,
      title: subject.trim().isNotEmpty
          ? title
          : String.fromCharCodes(title.runes.take(80)),
      blocks: lines.map((line) {
        final link = _webLink(line);
        return link == null
            ? NoteBlock.text(line)
            : NoteBlock(
                delta: [
                  {
                    'insert': line,
                    'attributes': {'link': link.toString()},
                  },
                  {'insert': '\n'},
                ],
              );
      }).toList(),
      createdAt: receivedAt,
      updatedAt: receivedAt,
    );
  }

  static Uri? _webLink(String line) {
    if (line.trim() != line || RegExp(r'\s').hasMatch(line)) return null;
    final uri = Uri.tryParse(line);
    return uri != null &&
            ['http', 'https'].contains(uri.scheme) &&
            uri.host.isNotEmpty
        ? uri
        : null;
  }
}
