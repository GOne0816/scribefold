import 'dart:convert';

import 'note.dart';
import 'note_calendar.dart';
import 'note_details.dart';
import 'login_details.dart';
import 'note_table.dart';

/// Device-local, account-scoped blueprints; never an alias of a live note.
class NoteTemplate {
  final String id, name, title, color;
  final List<String> labels;
  final List<NoteBlock> blocks;
  NoteTemplate({
    String? id,
    required this.name,
    this.title = '',
    this.color = 'violet',
    this.labels = const [],
    required List<NoteBlock> blocks,
  }) : id = id ?? uuid.v4(),
       blocks = List.unmodifiable(blocks);

  factory NoteTemplate.capture(
    Note note,
    String name, {
    List<NoteBlock>? blocks,
  }) {
    if (note.isLocked) {
      throw StateError('Unlock the note before creating a template.');
    }
    final source = blocks ?? note.blocks;
    final clean = <NoteBlock>[];
    for (final b in source) {
      // Image assets belong to their source note; templates cannot retain them.
      if (b.kind == BlockKind.image) continue;
      final copy = NoteBlock.fromJson(
        jsonDecode(jsonEncode(b.toJson())) as Map<String, dynamic>,
      );
      clean.add(
        copy.copyWith(
          checked: false,
          calendar: b.calendar == null
              ? null
              : const NoteCalendar.empty().configure(
                  b.calendar!.title,
                  b.calendar!.cycleSize,
                ),
          depth: blocks == null
              ? b.depth
              : (b.depth - source.first.depth).clamp(0, 6),
          delta:
              [
                BlockKind.details,
                BlockKind.login,
                BlockKind.table,
              ].contains(b.kind)
              ? [
                  {'insert': '\n'},
                ]
              : copy.delta,
          details: b.details == null
              ? null
              : NoteDetails(
                  name: b.details!.name,
                  rows: [
                    for (final row in b.details!.rows)
                      DetailEntry(label: row.label),
                  ],
                ),
          login: b.login == null
              ? null
              : LoginDetails(platform: b.login!.platform),
          table: b.table == null
              ? null
              : NoteTable(
                  hasHeader: b.table!.hasHeader,
                  calculations: b.table!.calculations,
                  rows: [
                    for (var r = 0; r < b.table!.rowCount; r++)
                      [
                        for (final cell in b.table!.rows[r])
                          NoteTableCell(
                            delta: b.table!.hasHeader && r == 0
                                ? cell.delta
                                : null,
                          ),
                      ],
                  ],
                ),
        ),
      );
    }
    if (clean.isEmpty) throw StateError('Add a text or field block first.');
    return NoteTemplate(
      name: name.trim(),
      title: blocks == null ? note.title : '',
      color: note.color,
      labels: blocks == null ? [...note.labels] : [],
      blocks: clean,
    );
  }

  List<NoteBlock> instantiateBlocks() => [
    for (final b in blocks)
      NoteBlock.fromJson({
        ...jsonDecode(jsonEncode(b.toJson())) as Map<String, dynamic>,
        'id': uuid.v4(),
      }),
  ];
  Note instantiate() => Note(
    title: title,
    color: color,
    labels: [...labels],
    blocks: instantiateBlocks(),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'title': title,
    'color': color,
    'labels': labels,
    'blocks': [for (final b in blocks) b.toJson()],
  };
  factory NoteTemplate.fromJson(Map<String, dynamic> j) => NoteTemplate(
    id: j['id'] as String,
    name: j['name'] as String,
    title: j['title'] as String,
    color: j['color'] as String,
    labels: List<String>.from(j['labels'] as List),
    blocks: [
      for (final b in j['blocks'] as List)
        NoteBlock.fromJson(Map<String, dynamic>.from(b as Map)),
    ],
  );
}
