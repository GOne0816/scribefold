import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note.dart';

/// A non-persisted boundary character lets Android IMEs report Backspace even
/// when a paragraph is empty. It never enters note JSON, search, export or sync.
class BlockTextController extends q.QuillController {
  static const boundary = '\u200B';
  final VoidCallback onBoundaryBackspace;

  BlockTextController(NoteBlock block, {required this.onBoundaryBackspace})
    : super(
        document: q.Document.fromJson([
          {'insert': boundary},
          ...block.delta,
        ]),
        selection: const TextSelection.collapsed(offset: 1),
      );

  List<dynamic> get contentDelta => document.toDelta().slice(1).toJson();
  String get contentText => document.toPlainText().substring(1);

  // Set the caret before the explicit focus request transfers the IME.
  void placeCaret(TextPosition position) {
    final previous = ignoreFocusOnTextChange;
    ignoreFocusOnTextChange = true;
    try {
      updateSelection(
        TextSelection.collapsed(
          offset: position.offset,
          affinity: position.affinity,
        ),
        q.ChangeSource.local,
      );
    } finally {
      ignoreFocusOnTextChange = previous;
    }
  }

  @override
  void replaceText(
    int index,
    int len,
    Object? data,
    TextSelection? textSelection, {
    bool ignoreFocus = false,
    bool shouldNotifyListeners = true,
  }) {
    if (index == 0 && data == '' && len <= 1 && selection.isCollapsed) {
      onBoundaryBackspace();
      return;
    }
    // Protect the boundary from Select all / paste / selection deletion.
    if (index == 0) {
      index = 1;
      if (len > 0) len--;
    }
    super.replaceText(
      index,
      len,
      data,
      textSelection == null ? null : _visibleSelection(textSelection),
      ignoreFocus: ignoreFocus,
      // Match the pinned Quill controller API without changing notification timing.
      // ignore: experimental_member_use
      shouldNotifyListeners: shouldNotifyListeners,
    );
  }

  @override
  void updateSelection(TextSelection textSelection, q.ChangeSource source) =>
      super.updateSelection(_visibleSelection(textSelection), source);

  TextSelection _visibleSelection(TextSelection value) => value.copyWith(
    baseOffset: value.baseOffset < 1 ? 1 : value.baseOffset,
    extentOffset: value.extentOffset < 1 ? 1 : value.extentOffset,
  );
}
