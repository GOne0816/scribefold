import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/note.dart';
import '../domain/calculation.dart';
import 'block_list_layout.dart';

/// Measures the same visible text as the card, so Auto responds to content,
/// available width and accessibility text size instead of fixed row heights.
class NoteTileLayout {
  static const unlockIconExtent = 32.0;
  static const unlockGap = 6.0;
  static const unlockTextStyle = TextStyle(
    fontFamily: 'SpaceGrotesk',
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w500,
  );

  final int span;
  final double height;
  const NoteTileLayout(this.span, this.height);

  static NoteTileLayout measure(
    Note note, {
    required double cellWidth,
    required int columns,
    required TextScaler scaler,
    required TextDirection direction,
    String? searchExcerpt,
  }) {
    double textHeight(String text, TextStyle style, double width, int lines) {
      final painter = TextPainter(
        text: TextSpan(
          text: text.length <= 768
              ? text
              : text.characters.take(768).toString(),
          style: style,
        ),
        maxLines: lines,
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: math.max(32, width));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final automatic = note.tileSize == TileSize.auto;
    final wide = automatic
        ? (!note.isLocked &&
              searchExcerpt == null &&
              _needsWideTile(note.blocks))
        : note.tileSize == TileSize.wide || note.tileSize == TileSize.large;
    final span = wide && columns > 1 ? 2 : 1;
    final textWidth = cellWidth * span + 12 * (span - 1) - 32;
    final title = textHeight(
      note.displayTitle,
      const TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontSize: 17,
        height: 1.25,
        fontWeight: FontWeight.w600,
      ),
      textWidth - 11 - (note.isPinned ? 20 : 0),
      4,
    );
    double preview = note.isLocked
        ? unlockIconExtent +
              unlockGap +
              textHeight('Tap to unlock', unlockTextStyle, textWidth, 2)
        : 0;
    if (searchExcerpt != null && !note.isLocked) {
      preview =
          textHeight(
            searchExcerpt,
            const TextStyle(fontFamily: 'Roboto', fontSize: 13, height: 1.4),
            textWidth,
            5,
          ) +
          4;
    }
    // Only rich block previews need list geometry.
    final visibleBlocks = note.isLocked || searchExcerpt != null
        ? <NoteBlock>[]
        : note.blocks.take(5).toList();
    final listLayout = BlockListLayout.forWidth(
      visibleBlocks,
      textWidth,
      fontSize: 13,
      scaler: scaler,
      direction: direction,
    );
    for (final entry in visibleBlocks.asMap().entries) {
      final block = entry.value;
      if (block.kind == BlockKind.calculation) {
        preview +=
            textHeight(
              Calculation.preview(block.text),
              const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 13,
                height: 1.4,
              ),
              textWidth - listLayout.indents[entry.key],
              4,
            ) +
            6;
        continue;
      }
      if (block.kind == BlockKind.details) {
        final rows = block.details!.rows.where((r) => !r.isEmpty).take(3);
        if (block.details!.name.trim().isNotEmpty) {
          preview +=
              textHeight(
                block.details!.name,
                const TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
                textWidth - listLayout.indents[entry.key],
                2,
              ) +
              4;
        }
        preview += rows.isEmpty
            ? (block.details!.isEmpty ? scaler.scale(18) : 0)
            : rows.fold<double>(
                0,
                (h, r) =>
                    h +
                    textHeight(
                      r.label.isEmpty ? r.value : '${r.label}: ${r.value}',
                      const TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: 12,
                        height: 1.4,
                      ),
                      textWidth - listLayout.indents[entry.key],
                      2,
                    ) +
                    6,
              );
        preview += 6;
        continue;
      }
      if (block.kind == BlockKind.table) {
        preview +=
            math.min(3, block.table!.rowCount) *
                math.max(34, scaler.scale(12) * 2.8 + 14) +
            6;
        continue;
      }
      if (block.kind == BlockKind.image) {
        preview += block.image == null ? 30 : 126;
        continue;
      }
      if (block.kind == BlockKind.divider) {
        preview += 16;
        continue;
      }
      final indent =
          [
            BlockKind.checklist,
            BlockKind.bullet,
            BlockKind.numbered,
            BlockKind.callout,
          ].contains(block.kind)
          ? (block.kind == BlockKind.checklist
                ? BlockListLayout.checkboxGutter(13, scaler)
                : BlockListLayout.isList(block.kind)
                ? listLayout.gutter
                : 18)
          : 0;
      preview +=
          textHeight(
            block.text,
            TextStyle(
              fontFamily: block.kind == BlockKind.code
                  ? 'JetBrainsMono'
                  : 'Roboto',
              fontSize: block.kind == BlockKind.heading1 ? 16 : 13,
              height: 1.4,
            ),
            textWidth - indent - listLayout.indents[entry.key],
            block.kind == BlockKind.paragraph ? 4 : 2,
          ) +
          (block.kind == BlockKind.checklist
              ? BlockListLayout.checkboxSpacing(13, scaler) * 2
              : 4);
    }
    final hasTasks = note.taskCount > 0;
    final measured =
        32 +
        title +
        10 +
        preview +
        12 +
        math.max(28, scaler.scale(16)) +
        (hasTasks ? 22 : 0);
    final minimum =
        32 +
        title +
        10 +
        (note.isLocked ? preview + 12 : scaler.scale(20)) +
        math.max(28, scaler.scale(16)) +
        (hasTasks ? 22 : 0);
    final requested = switch (note.tileSize) {
      TileSize.auto => measured.clamp(158, 340),
      TileSize.small => 185.0,
      // Wide changes the span; its height still follows the visible content.
      TileSize.wide => measured.clamp(144, 220),
      TileSize.tall => 310.0,
      TileSize.large => 340.0,
    };
    return NoteTileLayout(span, math.max(minimum, requested.toDouble()));
  }

  // Stop as soon as enough content calls for a wide card.
  static bool _needsWideTile(List<NoteBlock> blocks) {
    var length = -1;
    for (final block in blocks) {
      if (block.kind == BlockKind.divider) continue;
      final text = block.text;
      length += text.length + 1;
      if (length > 600 ||
          (block.kind == BlockKind.code &&
              text.split('\n').any((line) => line.length > 32))) {
        return true;
      }
    }
    return false;
  }
}
