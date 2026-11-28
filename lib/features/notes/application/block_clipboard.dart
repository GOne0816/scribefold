import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/note.dart';
import 'notes_controller.dart';

final blockClipboardProvider = NotifierProvider<BlockClipboard, BlockCopy?>(
  BlockClipboard.new,
);

class BlockCopy {
  final String owner;
  final String json;
  const BlockCopy(this.owner, this.json);
  List<NoteBlock> instantiate(int depth) {
    final values = (jsonDecode(json) as List).cast<Map<String, dynamic>>();
    final rootDepth = values.first['depth'] as int;
    final maximumRelative = values
        .map((v) => (v['depth'] as int) - rootDepth)
        .fold(0, (largest, value) => value > largest ? value : largest);
    final base = depth.clamp(0, 6 - maximumRelative);
    return [
      for (final value in values)
        NoteBlock.fromJson({
          ...value,
          'id': uuid.v4(),
          'depth': ((value['depth'] as int) - rootDepth + base).clamp(0, 6),
        }),
    ];
  }
}

/// A private app-session clipboard preserves complete blocks (including rich
/// text and login fields) without publishing credentials to the system clipboard.
class BlockClipboard extends Notifier<BlockCopy?> {
  @override
  BlockCopy? build() {
    ref.listen(notesProvider, (_, _) {
      if (state != null &&
          state!.owner != ref.read(notesProvider.notifier).owner) {
        state = null;
      }
    });
    return null;
  }

  void clear() => state = null;

  void copy(String owner, List<NoteBlock> blocks) {
    if (blocks.isEmpty) return;
    state = BlockCopy(
      owner,
      jsonEncode(blocks.map((b) => b.toJson()).toList()),
    );
  }
}
