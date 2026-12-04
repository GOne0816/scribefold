import 'dart:convert';

import '../domain/note.dart';
import '../domain/calculation.dart';
import '../domain/note_table.dart';
import '../domain/note_calendar.dart';
import '../domain/note_link.dart';
import '../domain/note_structure.dart';

String inlineMarkdown(NoteBlock block) => block.delta
    .map((dynamic raw) {
      final op = Map<String, dynamic>.from(raw as Map);
      if (op['insert'] is! String) return '';
      var text = op['insert'] as String;
      if (text == '\n') return text;
      final trailing = text.endsWith('\n');
      if (trailing) text = text.substring(0, text.length - 1);
      final a = Map<String, dynamic>.from(op['attributes'] as Map? ?? {});
      final leading = RegExp(r'^\s*').firstMatch(text)!.group(0)!;
      final trailingSpace = RegExp(r'\s*$').firstMatch(text)!.group(0)!;
      if (text.trim().isEmpty) return '$text${trailing ? '\n' : ''}';
      text = text.trim();
      if (a['code'] == true) {
        text = '`$text`';
      } else {
        if (a['bold'] == true) text = '**$text**';
        if (a['italic'] == true) text = '*$text*';
        if (a['underline'] == true) text = '<u>$text</u>';
        if (a['strike'] == true) text = '~~$text~~';
        if (a['background'] != null) text = '<mark>$text</mark>';
      }
      if (a['link'] != null) text = '[$text](${a['link']})';
      return '$leading$text$trailingSpace${trailing ? '\n' : ''}';
    })
    .join()
    .trimRight();
String noteMarkdown(Note note) {
  if (note.isLocked) {
    return '# Locked note\n\nEncrypted content excluded. Open and unlock the note to share it.\n';
  }
  final body = note.blocks
      .asMap()
      .entries
      .map((entry) {
        final b = entry.value;
        final text = inlineMarkdown(b);
        final rendered = switch (b.kind) {
          BlockKind.heading1 => '# $text',
          BlockKind.heading2 => '## $text',
          BlockKind.heading3 => '### $text',
          BlockKind.bullet => '- $text',
          BlockKind.numbered => '${blockNumber(note.blocks, entry.key)}. $text',
          BlockKind.checklist => '- [${b.checked ? 'x' : ' '}] $text',
          BlockKind.quote => '> ${text.replaceAll('\n', '\n> ')}',
          BlockKind.code => '```\n${b.text}\n```',
          BlockKind.calculation =>
            '${b.text}${Calculation.evaluate(b.text).result == null ? '' : ' = ${Calculation.evaluate(b.text).result}'}',
          BlockKind.divider => '---',
          BlockKind.callout => '> 💡 ${text.replaceAll('\n', '\n> ')}',
          BlockKind.table => tableMarkdown(b.table!),
          BlockKind.calendar => _calendarMarkdown(b.calendar!),
          BlockKind.details =>
            '${b.details!.name.trim().isEmpty ? '' : '<p><strong>${const HtmlEscape().convert(b.details!.name)}</strong></p>\n'}<dl>\n${b.details!.rows.where((r) => !r.isEmpty).map((r) => '  <dt>${const HtmlEscape().convert(r.label)}</dt><dd>${const HtmlEscape().convert(r.value).replaceAll('\n', '<br>')}</dd>').join('\n')}\n</dl>',
          BlockKind.image =>
            b.image == null ? '' : '![Image](images/${b.image!.id}.jpg)',
          BlockKind.login =>
            '**${b.login!.platform.isEmpty ? 'Login details' : b.login!.platform}**\n\nID: ${b.login!.account}\n\nPassword: ${b.login!.password}',
          _ => text,
        };
        final indentation = '    ' * b.depth;
        return rendered
                .split('\n')
                .map((line) => '$indentation$line')
                .join('\n') +
            '\n' * (b.gapAfter ~/ 12);
      })
      .join('\n\n');
  return '# ${note.displayTitle}\n\n${note.labels.isEmpty ? '' : '${note.labels.map((l) => '#$l').join(' ')}\n\n'}$body\n';
}

String _calendarMarkdown(NoteCalendar calendar) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return [
    '**${calendar.title}**',
    if (calendar.days.isNotEmpty)
      calendar.days.map((date) => '- $date').join('\n'),
    for (final cycle in calendar.repeats) _calendarMarkdown(cycle.tracker),
    if (calendar.entries.isNotEmpty)
      [
        for (final item in calendar.entries) ...[
          '- ${item.title}${item.date == null ? '' : ' · ${calendarDateKey(item.date!)}'}'
              '${item.end == null ? '' : ' – ${calendarDateKey(item.end!)}'}'
              '${item.goalDays == null ? '' : ' · ${item.studyDates.length}/${item.goalDays} planned days'}'
              '${item.goalMinutes == null ? '' : ' · ${item.loggedMinutes}/${item.goalMinutes} previous minutes'}',
          for (final date in item.studyDates.toList()..sort())
            '  - ${calendarDateKey(date)} · Planned day',
          for (final date in item.logged.keys.toList()..sort())
            '  - ${calendarDateKey(date)} · ${item.logged[date]} minutes',
        ],
      ].join('\n'),
    if (calendar.cycleSize != null) 'Days per cycle: ${calendar.cycleSize}',
    if (calendar.start != null) 'Cycle start: ${calendar.start}',
    if (calendar.weeklyOff.isNotEmpty)
      'Weekly days off: ${calendar.weeklyOff.map((day) => weekdays[day - 1]).join(', ')}',
    if (calendar.skipped.isNotEmpty)
      'Skipped dates: ${calendar.skipped.join(', ')}',
    if (calendar.history.isNotEmpty)
      'Cycles closed on: ${calendar.history.map((cycle) => '${cycle.closedOn} (${cycle.received} received)').join(', ')}',
  ].join('\n\n');
}

/// HTML tables preserve headerless layouts, multiline cells and alignment in a
/// Markdown export, without manufacturing a visible header row.
String tableMarkdown(NoteTable table) {
  String cell(NoteTableCell value) {
    final result = StringBuffer();
    for (var i = 0; i < value.delta.length; i++) {
      final op = value.delta[i] as Map;
      final attrs = op['attributes'] as Map? ?? {};
      var text = op['insert'] as String;
      if (i == value.delta.length - 1) {
        text = text.replaceFirst(RegExp(r'\n$'), '');
      }
      text = const HtmlEscape().convert(text).replaceAll('\n', '<br>');
      if (attrs['code'] == true) text = '<code>$text</code>';
      if (attrs['bold'] == true) text = '<strong>$text</strong>';
      if (attrs['italic'] == true) text = '<em>$text</em>';
      if (attrs['underline'] == true) text = '<u>$text</u>';
      if (attrs['strike'] == true) text = '<s>$text</s>';
      if (attrs['background'] != null) text = '<mark>$text</mark>';
      final rawLink = attrs['link'];
      final link = rawLink is String ? normalizeNoteLink(rawLink) : null;
      if (link is String) {
        text = '<a href="${const HtmlEscape().convert(link)}">$text</a>';
      }
      result.write(text);
    }
    return result.toString();
  }

  return '<table>\n${[for (var r = 0; r < table.rowCount; r++) '  <tr>${table.rows[r].map((c) {
      final tag = table.hasHeader && r == 0 ? 'th' : 'td';
      final align = c.alignment == 'center' || c.alignment == 'right' ? c.alignment : 'left';
      final column = table.rows[r].indexOf(c);
      final content = table.isComputed(r, column) ? const HtmlEscape().convert(table.displayTextAt(r, column)) : cell(c);
      return '<$tag align="$align">$content</$tag>';
    }).join()}</tr>'].join('\n')}${table.calculations?.summaries.isNotEmpty == true ? '\n<tfoot><tr>${[for (var c = 0; c < table.columnCount; c++) '<td>${const HtmlEscape().convert(table.summaryText(c))}</td>'].join()}</tr></tfoot>' : ''}\n</table>';
}
