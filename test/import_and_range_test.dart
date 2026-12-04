import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/block_merge.dart';
import 'package:scribefold/features/sharing/domain/shared_text.dart';

void main() {
  Note read(String text, {String? html, String subject = ''}) => SharedText(
    id: 'sample',
    text: text,
    html: html,
    subject: subject,
    receivedAt: 1,
  ).toNote();
  test('import preserves multiline subjects and leading heading groups', () {
    expect(read('Body', subject: 'One\r\nTwo').title, 'One\nTwo');
    expect(read('One\nTwo\n\nBody').title, 'One\nTwo');
    final md = read('# One\nTwo\n\n- [x] Done\n- More');
    expect(md.title, 'One\nTwo');
    expect(md.blocks.map((b) => b.kind), [
      BlockKind.heading1,
      BlockKind.checklist,
      BlockKind.bullet,
    ]);
    expect(md.blocks[1].checked, isTrue);
  });
  test('rich HTML creates native headings, formatted text and tables', () {
    final note = read(
      'Fallback',
      html: '<h2>First<br>Second</h2><p><b>Bold</b></p><table><tr><th>Cost</th></tr><tr><td>12</td></tr></table>',
    );
    expect(note.title, 'First\nSecond');
    expect(note.blocks[1].delta.first['attributes']['bold'], isTrue);
    expect(note.blocks.last.table!.rows.last.first.text, '12');
  });
  test('range merge preserves order, first ID and structured boundaries', () {
    final input = [
      for (final value in ['One', 'Two', 'Three']) NoteBlock.text(value),
      NoteBlock(kind: BlockKind.divider),
    ];
    final merged = mergeBlocks(input, 0, through: 2);
    expect(merged.first.text, 'One\nTwo\nThree');
    expect(merged.first.id, input.first.id);
    expect(merged.last, same(input.last));
    expect(mergeBlocks(input, 0, through: 3), same(input));
  });
}
