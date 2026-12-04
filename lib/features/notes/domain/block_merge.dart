import 'note.dart';

/// Merge neighboring text containers without crossing a nesting boundary or
/// changing checklist completion state. Media, tables and logins stay separate.
bool canMergeBlocks(List<NoteBlock> blocks, int first) {
  if (first < 0 || first + 1 >= blocks.length) return false;
  final upper = blocks[first], lower = blocks[first + 1];
  bool textBlock(NoteBlock block) => ![
    BlockKind.image,
    BlockKind.table,
    BlockKind.login,
    BlockKind.details,
    BlockKind.calculation,
    BlockKind.calendar,
    BlockKind.divider,
  ].contains(block.kind);
  if (!textBlock(upper) || !textBlock(lower) || upper.depth != lower.depth) {
    return false;
  }
  if (upper.kind == BlockKind.checklist || lower.kind == BlockKind.checklist) {
    return upper.kind == lower.kind && upper.checked == lower.checked;
  }
  return true;
}

/// Keep document order, line breaks, inline attributes, the upper container and
/// the lower container's trailing spacing. Descendants remain with the result.
List<NoteBlock> mergeBlocks(List<NoteBlock> blocks, int first, {int? through}) {
  if (!canMergeBlocks(blocks, first)) return blocks;
  final end = through ?? first + 1;
  if (end <= first || end >= blocks.length) return blocks;
  for (var i = first + 1; i < end; i++) {
    if (!canMergeBlocks(blocks, i)) return blocks;
  }
  final upper = blocks[first], lower = blocks[end];
  return [
    ...blocks.take(first),
    upper.copyWith(
      delta: [for (var i = first; i <= end; i++) ...blocks[i].delta],
      gapAfter: lower.gapAfter,
    ),
    ...blocks.skip(end + 1),
  ];
}
