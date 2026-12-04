import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

import '../domain/note.dart';
import '../domain/calculation.dart';

/// A non-persisted boundary character lets Android IMEs report Backspace even
/// when a paragraph is empty. It never enters note JSON, search, export or sync.
class BlockTextController extends q.QuillController {
  static const boundary = '\u200B';
  static final _resultTail = RegExp(
    r'[ \t]*(?:\?(?=[ \t]*(?:[)\]}\n]|$))|(?=[)\]}\n]|$))',
  );
  final VoidCallback onBoundaryBackspace;
  final bool assistsProse;

  BlockTextController(
    NoteBlock block, {
    required this.onBoundaryBackspace,
    bool prose = true,
  }) : assistsProse =
           prose &&
           block.kind != BlockKind.code &&
           block.kind != BlockKind.calculation,
       super(
         document: q.Document.fromJson([
           {'insert': boundary},
           ...block.delta,
         ]),
         selection: const TextSelection.collapsed(offset: 1),
       );

  List<dynamic> get contentDelta => document.toDelta().slice(1).toJson();
  String get contentText => document.toPlainText().substring(1);

  TextCapitalization get capitalization =>
      assistsProse ? TextCapitalization.sentences : TextCapitalization.none;

  @override
  String normalizePlatformInput(String text) {
    // The hidden boundary stays in the document. The IME sees a line break at
    // that offset, so sentence caps work without losing boundary Backspace.
    return assistsProse && text.startsWith(boundary)
        ? '\n${text.substring(1)}'
        : text;
  }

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
    if (assistsProse && len == 0 && (data == '}' || data == '=')) {
      final text = document.toPlainText();
      // A closing bracket or an existing question-mark placeholder can
      // follow the result without becoming part of the expression.
      final tail = data == '='
          ? _resultTail.matchAsPrefix(text, index)?.group(0)
          : null;
      if (data == '}' || tail != null) {
        // Only look at the current line, with the calculator's length bound.
        final preceding = text.substring((index - 520).clamp(1, index), index);
        final line = preceding.substring(preceding.lastIndexOf('\n') + 1);
        final completion = Calculation.inlineCompletion(line, data as String);
        if (completion != null) {
          index -= completion.replaceLength;
          len =
              completion.replaceLength +
              (tail?.endsWith('?') == true ? tail!.length : 0);
          data = completion.text;
          textSelection = TextSelection.collapsed(
            offset: index + completion.text.length,
          );
        }
      }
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
