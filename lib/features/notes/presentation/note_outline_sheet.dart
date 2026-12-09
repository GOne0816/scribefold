import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/note.dart';
import 'note_sheet_frame.dart';

typedef OutlineHeading = ({String id, int blockIndex, int level, String text});

List<OutlineHeading> noteOutline(List<NoteBlock> blocks) => [
  for (final (index, block) in blocks.indexed)
    if (block.kind.headingLevel case final level?
        when block.text.trim().isNotEmpty)
      (
        id: block.id,
        blockIndex: index,
        level: level,
        text: block.text.trim().replaceAll(RegExp(r'\s+'), ' '),
      ),
];

Future<String?> showNoteOutline(
  BuildContext context,
  List<OutlineHeading> headings,
  String? current,
) => showEditorNoteSheet<String>(
  context,
  builder: (_) => _NoteOutlineSheet(
    headings: headings,
    current: current,
    rowHeight: math.max(
      NoteSheetFrame.rowHeight,
      MediaQuery.textScalerOf(context).scale(16).ceilToDouble() + 20,
    ),
  ),
);

class _NoteOutlineSheet extends StatefulWidget {
  const _NoteOutlineSheet({
    required this.headings,
    required this.current,
    required this.rowHeight,
  });

  final List<OutlineHeading> headings;
  final String? current;
  final double rowHeight;

  @override
  State<_NoteOutlineSheet> createState() => _NoteOutlineSheetState();
}

class _NoteOutlineSheetState extends State<_NoteOutlineSheet> {
  late final ScrollController scroll = ScrollController(
    initialScrollOffset:
        math.max(
          0,
          widget.headings.indexWhere(
                (heading) => heading.id == widget.current,
              ) -
              1,
        ) *
        widget.rowHeight,
  );

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return NoteSheetFrame(
      title: 'Note outline',
      icon: Icons.format_list_bulleted_rounded,
      closeLabel: 'Close outline',
      body: ListView.builder(
        controller: scroll,
        primary: false,
        shrinkWrap: true,
        itemCount: widget.headings.length,
        itemExtent: widget.rowHeight,
        itemBuilder: (context, index) {
          final heading = widget.headings[index];
          final selected = heading.id == widget.current;
          return Semantics(
            selected: selected,
            child: Tooltip(
              message: heading.text,
              excludeFromSemantics: true,
              child: ListTile(
                key: ValueKey('outline-heading-${heading.id}'),
                contentPadding: EdgeInsetsDirectional.only(
                  start: NoteSheetFrame.rowInset + (heading.level - 1) * 14,
                  end: NoteSheetFrame.rowInset,
                ),
                selected: selected,
                selectedColor: colors.onSurface,
                selectedTileColor: colors.primary.withValues(alpha: .12),
                title: Text(
                  heading.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: heading.level == 1
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                trailing: selected
                    ? Icon(
                        Icons.near_me_rounded,
                        size: 16,
                        color: colors.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(context, heading.id),
              ),
            ),
          );
        },
      ),
    );
  }
}
