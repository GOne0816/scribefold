import 'note.dart';

/// Blocks are stored in document order. Descendants stay contiguous with a parent.
int subtreeEnd(List<NoteBlock> blocks, int index) {
  var end = index + 1;
  while (end < blocks.length && blocks[end].depth > blocks[index].depth) {
    end++;
  }
  return end;
}

/// Count siblings at this depth, skipping every descendant, regardless of type.
int blockNumber(List<NoteBlock> blocks, int index) {
  final current = blocks[index];
  var number = 1;
  for (var i = index - 1; i >= 0; i--) {
    final b = blocks[i];
    if (b.depth < current.depth) break;
    if (b.depth > current.depth) continue;
    if (b.kind != BlockKind.numbered) break;
    number++;
  }
  return number;
}

List<NoteBlock> changeDepth(List<NoteBlock> blocks, int index, int delta) {
  final root = blocks[index];
  final end = subtreeEnd(blocks, index);
  if (delta > 0 &&
      (index == 0 || root.depth >= 6 || blocks[index - 1].depth < root.depth)) {
    return blocks;
  }
  if (delta < 0 && root.depth == 0) return blocks;
  if (blocks.sublist(index, end).any((b) => b.depth + delta > 6)) return blocks;
  return [
    ...blocks.take(index),
    ...blocks
        .sublist(index, end)
        .map((b) => b.copyWith(depth: b.depth + delta)),
    ...blocks.skip(end),
  ];
}

/// Flutter's newIndex already accounts for removing the dragged single row.
List<NoteBlock> moveSubtree(
  List<NoteBlock> blocks,
  int oldIndex,
  int newIndex,
) {
  final end = subtreeEnd(blocks, oldIndex);
  var target = newIndex > oldIndex ? newIndex + 1 : newIndex;
  if (target >= oldIndex && target <= end) return blocks;
  final moving = blocks.sublist(oldIndex, end);
  final rest = [...blocks.take(oldIndex), ...blocks.skip(end)];
  if (target > oldIndex) target -= moving.length;
  target = target.clamp(0, rest.length);
  final maximumDepth = target == 0 ? 0 : rest[target - 1].depth + 1;
  final correction = moving.first.depth > maximumDepth
      ? maximumDepth - moving.first.depth
      : 0;
  rest.insertAll(
    target,
    moving.map((b) => b.copyWith(depth: b.depth + correction)),
  );
  return rest;
}
