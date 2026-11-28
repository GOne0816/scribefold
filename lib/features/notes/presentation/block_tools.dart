import 'package:flutter/material.dart';

import '../domain/note.dart';

const blockNames = <BlockKind, String>{
  BlockKind.paragraph: 'Text',
  BlockKind.checklist: 'Checklist',
  BlockKind.bullet: 'Bullet list',
  BlockKind.numbered: 'Numbered list',
  BlockKind.login: 'Login details',
  BlockKind.details: 'Details',
  BlockKind.calculation: 'Calculation',
  BlockKind.image: 'Image',
  BlockKind.table: 'Table',
  BlockKind.calendar: 'Calendar',
  BlockKind.heading1: 'Heading 1',
  BlockKind.heading2: 'Heading 2',
  BlockKind.heading3: 'Heading 3',
  BlockKind.code: 'Code block',
  BlockKind.quote: 'Quote',
  BlockKind.callout: 'Callout',
  BlockKind.divider: 'Divider',
};
const blockIcons = <BlockKind, IconData>{
  BlockKind.paragraph: Icons.notes_rounded,
  BlockKind.heading1: Icons.looks_one_outlined,
  BlockKind.heading2: Icons.looks_two_outlined,
  BlockKind.heading3: Icons.looks_3_outlined,
  BlockKind.bullet: Icons.format_list_bulleted_rounded,
  BlockKind.numbered: Icons.format_list_numbered_rounded,
  BlockKind.checklist: Icons.radio_button_checked_rounded,
  BlockKind.quote: Icons.format_quote_rounded,
  BlockKind.code: Icons.code_rounded,
  BlockKind.divider: Icons.horizontal_rule_rounded,
  BlockKind.callout: Icons.lightbulb_outline_rounded,
  BlockKind.login: Icons.key_rounded,
  BlockKind.details: Icons.view_agenda_outlined,
  BlockKind.calculation: Icons.calculate_outlined,
  BlockKind.image: Icons.image_outlined,
  BlockKind.table: Icons.table_chart_outlined,
  BlockKind.calendar: Icons.calendar_month_outlined,
};

enum BlockTypeGroup {
  writing('Writing', [
    BlockKind.paragraph,
    BlockKind.quote,
    BlockKind.callout,
    BlockKind.heading1,
    BlockKind.heading2,
    BlockKind.heading3,
  ]),
  layout('Layout', [
    BlockKind.bullet,
    BlockKind.numbered,
    BlockKind.checklist,
    BlockKind.divider,
    BlockKind.code,
    BlockKind.details,
  ]),
  insert('Insert', [
    BlockKind.table,
    BlockKind.calendar,
    BlockKind.image,
    BlockKind.calculation,
    BlockKind.login,
  ]);

  final String label;
  final List<BlockKind> kinds;
  const BlockTypeGroup(this.label, this.kinds);
}

const markdownKinds = <String, BlockKind>{
  '# ': BlockKind.heading1,
  '## ': BlockKind.heading2,
  '### ': BlockKind.heading3,
  '- ': BlockKind.bullet,
  '* ': BlockKind.bullet,
  '1. ': BlockKind.numbered,
  '[] ': BlockKind.checklist,
  '[ ] ': BlockKind.checklist,
  '> ': BlockKind.quote,
  '```': BlockKind.code,
  '---': BlockKind.divider,
};
