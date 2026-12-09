import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/note.dart';

/// One gutter for markers and child indentation. A nested plain paragraph starts
/// at its list parent's text column, rather than drifting left by six pixels.
class BlockListLayout {
  final double gutter;
  final List<double> indents;
  const BlockListLayout(this.gutter, this.indents);

  factory BlockListLayout.measure(
    BuildContext context,
    List<NoteBlock> blocks,
    double width, {
    double fontSize = 16,
  }) => BlockListLayout.forWidth(
    blocks,
    width,
    fontSize: fontSize,
    scaler: MediaQuery.textScalerOf(context),
    direction: Directionality.of(context),
  );

  static BlockListLayout forWidth(
    List<NoteBlock> blocks,
    double width, {
    double fontSize = 16,
    required TextScaler scaler,
    required TextDirection direction,
  }) {
    final defaultGutter = math.max(
      fontSize == 16 ? 32.0 : 24.0,
      checkboxGutter(fontSize, scaler),
    );
    if (blocks.every((block) => block.depth == 0 && !isList(block.kind))) {
      return BlockListLayout(defaultGutter, List.filled(blocks.length, 0.0));
    }

    final counts = <int, int>{};
    var largest = 1;
    for (final block in blocks) {
      counts.removeWhere((depth, _) => depth > block.depth);
      if (block.kind == BlockKind.numbered) {
        counts[block.depth] = (counts[block.depth] ?? 0) + 1;
        largest = math.max(largest, counts[block.depth]!);
      } else {
        counts.remove(block.depth);
      }
    }
    final painter = TextPainter(
      text: TextSpan(
        text: '$largest.',
        style: TextStyle(fontFamily: 'Roboto', fontSize: fontSize, height: 1.4),
      ),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final gutter = math.max(
      defaultGutter,
      painter.width.ceilToDouble() + checkboxGap(fontSize, scaler),
    );
    painter.dispose();
    final minimumText = scaler.scale(fontSize * 4).clamp(72.0, 128.0);
    final limit = (width - gutter - minimumText).clamp(
      0.0,
      math.max(0.0, width * .5),
    );
    final indents = <double>[];
    final parents = <int>[];
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      while (parents.isNotEmpty && blocks[parents.last].depth >= block.depth) {
        parents.removeLast();
      }
      var left = block.depth * gutter;
      var textChild = false;
      if (parents.isNotEmpty) {
        final parent = parents.last;
        left = indents[parent] + gutter * (block.depth - blocks[parent].depth);
        textChild = isList(blocks[parent].kind) && !isList(block.kind);
      }
      // Deep lists compress only their indentation on a narrow screen. A plain
      // child still aligns with its parent's text, and marker digits never wrap.
      indents.add(
        left.clamp(0.0, textChild ? limit + gutter : limit).toDouble(),
      );
      parents.add(i);
    }
    return BlockListLayout(gutter, indents);
  }

  /// Keep a generous circle, a small breathing gap, and balanced row spacing.
  static double checkboxSize(double fontSize, TextScaler scaler) =>
      scaler.scale(fontSize * 1.375);
  static double checkboxGutter(double fontSize, TextScaler scaler) =>
      checkboxSize(fontSize, scaler) + checkboxGap(fontSize, scaler);
  static double checkboxGap(double fontSize, TextScaler scaler) =>
      scaler.scale(fontSize * .5);
  static double checkboxSpacing(double fontSize, TextScaler scaler) =>
      scaler.scale(fontSize * .1875);

  static bool isList(BlockKind kind) =>
      kind == BlockKind.bullet ||
      kind == BlockKind.numbered ||
      kind == BlockKind.checklist;
}

class BlockListMarker extends StatelessWidget {
  final NoteBlock block;
  final int number;
  final double gutter, fontSize;
  const BlockListMarker({
    super.key,
    required this.block,
    required this.number,
    required this.gutter,
    this.fontSize = 16,
  });
  @override
  Widget build(BuildContext context) {
    if (block.kind == BlockKind.bullet) {
      final scaler = MediaQuery.textScalerOf(context);
      final diameter = scaler.scale(fontSize * .34);
      final markerInset =
          BlockListLayout.checkboxGap(fontSize, scaler) +
          (BlockListLayout.checkboxSize(fontSize, scaler) - diameter) / 2;
      return SizedBox(
        width: gutter,
        height: scaler.scale(fontSize) * 1.4,
        child: Padding(
          padding: EdgeInsetsDirectional.only(end: markerInset),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Container(
              key: ValueKey('bullet-dot-${block.id}'),
              width: diameter,
              height: diameter,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: gutter,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          end: BlockListLayout.checkboxGap(
            fontSize,
            MediaQuery.textScalerOf(context),
          ),
        ),
        child: Text(
          '$number.',
          key: ValueKey('number-${block.id}'),
          textAlign: TextAlign.end,
          maxLines: 1,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: fontSize,
            height: 1.4,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
