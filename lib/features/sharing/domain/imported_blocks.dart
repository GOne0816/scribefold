import 'package:flutter_quill/quill_delta.dart' show Delta;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:markdown/markdown.dart' as md;

import '../../notes/domain/note.dart';
import '../../notes/domain/note_table.dart';

Uri? sharedWebLink(String text) {
  if (RegExp(r'\s').hasMatch(text)) return null;
  final uri = Uri.tryParse(text);
  return uri != null &&
          ['http', 'https'].contains(uri.scheme) &&
          uri.host.isNotEmpty
      ? uri
      : null;
}

final _markdownMarker = RegExp(
  r'^(?:#{1,6}\s|[-*+]\s|\d+[.)]\s|>\s?|~~~|\x60{3}|[-*=]{3,}\s*$)|\*\*[^*]+\*\*|\[[^\]]+\]\(https?://',
  multiLine: true,
);

List<NoteBlock> importedBlocks(String text, String? markup) {
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (markup != null && markup.isNotEmpty) {
    final rich = _HtmlBlocks().read(markup);
    if (rich.isNotEmpty) return rich;
  }
  final markdown = normalized
      .replaceAllMapped(
        RegExp(r'^([ \t]*)[•◦]\s+', multiLine: true),
        (m) => '${m[1]}- ',
      )
      .replaceAllMapped(
        RegExp(r'^([ \t]*)\[([ xX])\]\s+', multiLine: true),
        (m) => '${m[1]}- [${m[2]}] ',
      );
  // A shared title can be manually wrapped before the blank line separating its body.
  final wrapped = RegExp(
    r'^(#{1,3})[ \t]+([^\n]+(?:\n(?![ \t]*(?:[#*+>\x60|•~-]|\d+[.)]\s|\[|\n))[^\n]+)+)\n[ \t]*\n',
  ).firstMatch(markdown);
  if (wrapped != null) {
    final levels = [BlockKind.heading1, BlockKind.heading2, BlockKind.heading3];
    return [
      NoteBlock.text(wrapped[2]!, kind: levels[wrapped[1]!.length - 1]),
      ...importedBlocks(markdown.substring(wrapped.end), null),
    ];
  }
  if (_markdownMarker.hasMatch(markdown) ||
      RegExp(r'^\s*\|? *:?-{3,}:? *\|', multiLine: true).hasMatch(markdown)) {
    final blocks = _HtmlBlocks().read(
      md.markdownToHtml(
        markdown,
        extensionSet: md.ExtensionSet.gitHubFlavored,
        inlineOnly: false,
      ),
    );
    if (blocks.isNotEmpty) return blocks;
  }
  return normalized.split('\n').map((line) {
    final link = sharedWebLink(line);
    if (link == null) return NoteBlock.text(line);
    return NoteBlock(
      delta: [
        {
          'insert': line,
          'attributes': {'link': link.toString()},
        },
        {'insert': '\n'},
      ],
    );
  }).toList();
}

class _HtmlBlocks {
  final blocks = <NoteBlock>[];
  var ops = <Map<String, dynamic>>[];
  var kind = BlockKind.paragraph;
  var depth = 0;
  var checked = false;

  void flush() {
    while (ops.isNotEmpty &&
        (ops.last['insert'] as String).trimRight().isEmpty) {
      ops.removeLast();
    }
    if (ops.isEmpty) return;
    ops.last['insert'] = (ops.last['insert'] as String).trimRight();
    final delta = Delta();
    for (final op in ops) {
      delta.insert(op['insert'], op['attributes'] as Map<String, dynamic>?);
    }
    delta.insert('\n');
    blocks.add(
      NoteBlock(
        kind: kind,
        checked: checked,
        depth: depth.clamp(0, 4),
        delta: delta.toJson(),
      ),
    );
    ops = [];
  }

  List<NoteBlock> read(String source) {
    for (final node in html.parseFragment(source).nodes) {
      walk(node, const {}, false);
    }
    flush();
    return blocks;
  }

  bool _table(dom.Element table) {
    if (table.querySelector('table, caption, [colspan], [rowspan]') != null) {
      return false;
    }
    final rows = table
        .querySelectorAll('tr')
        .map(
          (row) => row.children
              .where((cell) => cell.localName == 'td' || cell.localName == 'th')
              .toList(),
        )
        .toList();
    if (rows.isEmpty || rows.length > NoteTable.maxRows) return false;
    final width = rows.first.length;
    if (width == 0 ||
        width > NoteTable.maxColumns ||
        rows.any((r) => r.length != width)) {
      return false;
    }
    NoteTableCell cell(dom.Element element) {
      final content = _HtmlBlocks();
      for (final child in element.nodes) {
        content.walk(child, const {}, false);
      }
      content.flush();
      return NoteTableCell(
        delta: content.blocks.isEmpty
            ? null
            : [for (final block in content.blocks) ...block.delta],
      );
    }

    flush();
    blocks.add(
      NoteBlock(
        kind: BlockKind.table,
        table: NoteTable(
          hasHeader: rows.first.any((c) => c.localName == 'th'),
          rows: [for (final row in rows) row.map(cell).toList()],
        ),
      ),
    );
    return true;
  }

  void walk(dom.Node node, Map<String, dynamic> style, bool ordered) {
    if (node is dom.Text) {
      var text = node.data.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
      if (ops.isEmpty) text = text.trimLeft();
      if (text.isNotEmpty) {
        ops.add({'insert': text, if (style.isNotEmpty) 'attributes': style});
      }
      return;
    }
    if (node is! dom.Element) return;
    final tag = node.localName;
    if (['script', 'style', 'template', 'head'].contains(tag)) return;
    if (tag == 'table' && _table(node)) return;
    if (tag == 'br') {
      ops.add({'insert': '\n'});
      return;
    }
    if (tag == 'input' && node.attributes['type'] == 'checkbox') {
      kind = BlockKind.checklist;
      checked = node.attributes.containsKey('checked');
      return;
    }
    if (tag == 'hr' || tag == 'pre') {
      flush();
      blocks.add(
        tag == 'hr'
            ? NoteBlock(kind: BlockKind.divider)
            : NoteBlock.text(
                node.text.replaceFirst(RegExp(r'\n$'), ''),
                kind: BlockKind.code,
              ),
      );
      return;
    }
    final block = switch (tag) {
      'h1' => BlockKind.heading1,
      'h2' => BlockKind.heading2,
      'h3' || 'h4' || 'h5' || 'h6' => BlockKind.heading3,
      'blockquote' => BlockKind.quote,
      'li' => ordered ? BlockKind.numbered : BlockKind.bullet,
      _ => null,
    };
    final list = tag == 'ol' || tag == 'ul';
    final boundary =
        block != null ||
        list ||
        ['p', 'div', 'section', 'article', 'tr', 'td', 'th'].contains(tag);
    final before = kind, previousDepth = depth, previousChecked = checked;
    if (boundary) flush();
    if (block != null) {
      kind = block;
      checked = false;
    }
    if (list &&
        [
          BlockKind.bullet,
          BlockKind.numbered,
          BlockKind.checklist,
        ].contains(before)) {
      depth++;
    }
    final next = {...style};
    final attribute = switch (tag) {
      'strong' || 'b' => 'bold',
      'em' || 'i' => 'italic',
      'u' => 'underline',
      'del' || 's' => 'strike',
      'code' => 'code',
      _ => null,
    };
    if (attribute != null) next[attribute] = true;
    final href = node.attributes['href'];
    if (tag == 'a' && href != null && sharedWebLink(href) != null) {
      next['link'] = href;
    }
    for (final child in node.nodes) {
      walk(child, next, list ? tag == 'ol' : ordered);
    }
    if (boundary) {
      flush();
      kind = before;
      depth = previousDepth;
      checked = previousChecked;
    }
  }
}
