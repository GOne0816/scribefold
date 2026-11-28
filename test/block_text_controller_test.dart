import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/block_text_controller.dart';

void main() {
  test('Android boundary deletion is observable without saving a sentinel', () {
    var backspaces = 0;
    final controller = BlockTextController(
      NoteBlock(),
      onBoundaryBackspace: () => backspaces++,
    );
    controller.replaceText(0, 1, '', const TextSelection.collapsed(offset: 0));
    expect(backspaces, 1);
    expect(controller.contentText, '\n');
    expect(
      jsonEncode(controller.contentDelta)
          .contains(BlockTextController.boundary),
      false,
    );
    controller.dispose();
  });
  test(
    'select all and paste preserve styled text and the protected boundary',
    () {
      final controller = BlockTextController(
        NoteBlock(
          delta: [
            {
              'insert': 'Hello',
              'attributes': {'bold': true},
            },
            {'insert': '\n'},
          ],
        ),
        onBoundaryBackspace: () {},
      );
      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 6),
        q.ChangeSource.local,
      );
      expect(controller.selection.start, 1);
      controller.replaceText(
        0,
        6,
        'World',
        const TextSelection.collapsed(offset: 6),
      );
      expect(controller.contentText, 'World\n');
      expect(
        controller.document.toPlainText().startsWith(
          BlockTextController.boundary,
        ),
        true,
      );
      controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 6),
        q.ChangeSource.local,
      );
      controller.replaceText(
        1,
        5,
        '',
        const TextSelection.collapsed(offset: 1),
      );
      expect(controller.contentText, '\n');
      controller.dispose();
    },
  );
}
