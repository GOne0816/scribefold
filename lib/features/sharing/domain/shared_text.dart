import '../../notes/domain/note.dart';
import 'imported_blocks.dart';

/// Native receipts keep a stable ID until the local note is durably saved.
class SharedText {
  final String id, text, subject;
  final String? owner, html;
  final int receivedAt;
  const SharedText({
    required this.id,
    required this.text,
    required this.subject,
    required this.receivedAt,
    this.owner,
    this.html,
  });

  factory SharedText.fromMap(Map<Object?, Object?> map) {
    final id = map['id'], text = map['text'], subject = map['subject'];
    final html = map['html'];
    final stamp = map['receivedAt'], owner = map['owner'];
    if (id is! String ||
        !RegExp(r'^[a-f0-9-]{36}$').hasMatch(id) ||
        text is! String ||
        text.trim().isEmpty ||
        text.length > 120000 ||
        '\n'.allMatches(text).length >= 1000 ||
        subject is! String ||
        subject.length > 512 ||
        (html != null && (html is! String || html.length > 240000)) ||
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
      html: html as String?,
    );
  }

  String get noteId => 'share_$id';
  Note toNote() {
    final body = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    final blocks = importedBlocks(text, html);
    final first = body.split('\n').first.trim();
    final firstBlock = blocks.first;
    final heading = [
      BlockKind.heading1,
      BlockKind.heading2,
      BlockKind.heading3,
    ].contains(firstBlock.kind);
    final breakAt = body.indexOf(RegExp(r'\n[ \t]*\n'));
    final intro = breakAt < 0 ? '' : body.substring(0, breakAt);
    final multiline =
        intro.contains('\n') &&
        intro.length <= 512 &&
        intro
            .split('\n')
            .every(
              (line) => !RegExp(r'^\s*(?:[#>*•-]|\d+[.)]\s|\[)').hasMatch(line),
            );
    final title = subject.trim().isNotEmpty
        ? subject.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim()
        : heading
        ? firstBlock.text
        : multiline
        ? intro
        : sharedWebLink(first)?.host.replaceFirst(RegExp(r'^www\.'), '') ??
              String.fromCharCodes(first.runes.take(80));
    return Note(
      id: noteId,
      title: title,
      blocks: blocks,
      createdAt: receivedAt,
      updatedAt: receivedAt,
    );
  }
}
