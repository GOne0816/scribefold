import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note.dart';
import '../domain/note_structure.dart';

/// Offsets refer to stored text, without the editor's invisible boundary.
bool canSplitBlock(NoteBlock block, int offset) {
  if (offset <= 0 ||
      [
        BlockKind.image,
        BlockKind.table,
        BlockKind.login,
        BlockKind.details,
        BlockKind.calculation,
        BlockKind.calendar,
        BlockKind.divider,
      ].contains(block.kind)) {
    return false;
  }
  var length = 0;
  int? previous, next;
  String last = '';
  for (final op in block.delta) {
    final value = op['insert'];
    if (value is! String) return false;
    if (offset - 1 >= length && offset - 1 < length + value.length) {
      previous = value.codeUnitAt(offset - 1 - length);
    }
    if (offset >= length && offset < length + value.length) {
      next = value.codeUnitAt(offset - length);
    }
    length += value.length;
    last = value;
  }
  if (!last.endsWith('\n') || offset >= length - 1) return false;
  // Native carets respect character boundaries; also reject programmatic
  // positions that would break a UTF-16 emoji across two blocks.
  return !(previous != null &&
      previous >= 0xd800 &&
      previous <= 0xdbff &&
      next != null &&
      next >= 0xdc00 &&
      next <= 0xdfff);
}

class BlockSplitResult {
  final List<NoteBlock> blocks;
  final String nextId;
  const BlockSplitResult(this.blocks, this.nextId);
}

/// Split a text container once. Children stay with the original parent and the
/// second half is inserted after its subtree, matching Enter/list navigation.
BlockSplitResult? splitBlock(List<NoteBlock> blocks, int index, int offset) {
  if (index < 0 ||
      index >= blocks.length ||
      !canSplitBlock(blocks[index], offset)) {
    return null;
  }
  final source = blocks[index];
  final document = q.Document.fromJson(source.delta);
  try {
    final text = document.toPlainText();
    var cut = offset;
    // Reuse an existing newline as the split instead of introducing an empty
    // first/second line. Additional deliberate blank lines remain untouched.
    if (text.codeUnitAt(cut - 1) != 10 && text.codeUnitAt(cut) == 10) cut++;
    final delta = document.toDelta();
    final before = delta.slice(0, cut).toJson();
    if (!text.substring(0, cut).endsWith('\n')) before.add({'insert': '\n'});
    List<dynamic> canonical(List<dynamic> value) {
      final part = q.Document.fromJson(value);
      try {
        return part.toDelta().toJson();
      } finally {
        part.close();
      }
    }

    final end = subtreeEnd(blocks, index);
    final hasChildren = end > index + 1;
    final tail = NoteBlock(
      kind: source.kind,
      delta: canonical(delta.slice(cut).toJson()),
      depth: source.depth,
      checked: source.checked,
      gapAfter: hasChildren ? 0 : source.gapAfter,
    );
    return BlockSplitResult([
      ...blocks.take(index),
      source.copyWith(
        delta: canonical(before),
        gapAfter: hasChildren ? source.gapAfter : 0,
      ),
      ...blocks.sublist(index + 1, end),
      tail,
      ...blocks.skip(end),
    ], tail.id);
  } finally {
    document.close();
  }
}
