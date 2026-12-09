import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/note.dart';
import '../domain/calculation.dart';
import 'block_list_layout.dart';
import 'structured_block_frame.dart';

/// Measures the same visible text as the card, so Auto responds to content,
/// available width and accessibility text size instead of fixed row heights.
class NoteTileLayout {
  static const previewBlockLimit = 5;
  static const titleGap = 8.0;
  static const titleStyle = TextStyle(
    fontFamily: 'SpaceGrotesk',
    fontSize: 17,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -.3,
  );

  static double footerGap(bool compact) => compact ? 6 : 8;
  static const unlockIconExtent = 32.0;
  static const unlockGap = 6.0;
  static const unlockTextStyle = TextStyle(
    fontFamily: 'SpaceGrotesk',
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w500,
  );

  static bool isCompact(Note note) =>
      !note.hasCardTitle && note.tileSize == TileSize.auto;

  static const detailsPreviewPadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 6,
  );
  static const detailsPreviewMaxWidth = 208.0;
  static const detailsPreviewIcon = 15.0;
  static const detailsPreviewGap = 7.0;
  static const detailsPreviewStyle = TextStyle(
    fontFamily: 'SpaceGrotesk',
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w600,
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

    // Use the same blocks for Auto width and preview height.
    final visibleBlocks = note.isLocked || searchExcerpt != null
        ? <NoteBlock>[]
        : note.blocks.take(previewBlockLimit).toList();
    final compact = isCompact(note);
    final wide = switch (note.tileSize) {
      TileSize.auto => columns > 1 && _needsWideTile(visibleBlocks),
      TileSize.wide || TileSize.large => true,
      _ => false,
    };
    final span = wide && columns > 1 ? 2 : 1;
    final textWidth = cellWidth * span + 12 * (span - 1) - 32;
    final title = note.hasCardTitle
        ? textHeight(
            note.displayTitle,
            titleStyle,
            textWidth - 11 - (note.isPinned ? 20 : 0),
            4,
          )
        : 0.0;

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
        final available = math.min(
          detailsPreviewMaxWidth,
          textWidth - listLayout.indents[entry.key],
        );
        preview +=
            math.max(
              detailsPreviewIcon,
              textHeight(
                block.details!.displayName,
                detailsPreviewStyle,
                available -
                    detailsPreviewPadding.horizontal -
                    detailsPreviewIcon -
                    detailsPreviewGap,
                2,
              ),
            ) +
            detailsPreviewPadding.vertical +
            6;
        continue;
      }
      final quote = block.kind == BlockKind.quote;
      if (quote || block.kind == BlockKind.callout) {
        final available =
            textWidth -
            listLayout.indents[entry.key] -
            QuoteCalloutFrame.previewPadding.horizontal;
        final labelWidth =
            available -
            QuoteCalloutFrame.previewIconSize -
            QuoteCalloutFrame.previewGap;
        final body = textHeight(
          block.text,
          TextStyle(
            fontFamily: 'Roboto',
            fontSize: 13,
            height: 1.4,
            fontStyle: quote ? FontStyle.italic : FontStyle.normal,
          ),
          quote ? labelWidth : available,
          QuoteCalloutFrame.previewMaxLines,
        );
        final height = quote
            ? math.max(QuoteCalloutFrame.previewIconSize + 1, body)
            : math.max(
                    QuoteCalloutFrame.previewIconSize,
                    textHeight(
                      QuoteCalloutFrame.calloutLabel,
                      QuoteCalloutFrame.calloutPreviewLabelStyle,
                      labelWidth,
                      2,
                    ),
                  ) +
                  QuoteCalloutFrame.calloutBodyGap +
                  body;
        preview += height + QuoteCalloutFrame.previewPadding.vertical + 6;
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
          ].contains(block.kind)
          ? listLayout.gutter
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
    final autoPreview = note.tileSize == TileSize.auto && !note.isLocked;
    final footer = math.max(
      autoPreview
          ? 16
          : compact
          ? 18
          : 28,
      scaler.scale(16),
    );
    final fixedHeight =
        (compact ? 20 : 32) +
        title +
        (title == 0 ? 0 : titleGap) +
        footerGap(compact) +
        footer +
        (note.taskCount > 0 ? 22 : 0);
    final measured = fixedHeight + preview;
    final minimum = fixedHeight + (note.isLocked ? preview : scaler.scale(20));
    final requested = switch (note.tileSize) {
      TileSize.auto => measured.clamp(
        note.isLocked ? (compact ? 84 : 158) : (compact ? 72 : 108),
        340,
      ),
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
      final text = switch (block.kind) {
        BlockKind.details => block.details!.displayName,
        BlockKind.calculation => Calculation.preview(block.text),
        BlockKind.table =>
          block.table!.rows
              .take(3)
              .expand((row) => row)
              .map((cell) => cell.text)
              .join(' '),
        _ => block.text,
      };
      length += text.length + 1;
      if (length > 600 ||
          (block.kind == BlockKind.code &&
              text.split('\n').take(3).any((line) => line.length > 32))) {
        return true;
      }
    }
    return false;
  }
}
