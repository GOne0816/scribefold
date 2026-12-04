import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';

import '../domain/note.dart';
import 'note_tile_layout.dart';

/// Reuse expensive TextPainter measurements across selection/status rebuilds.
/// Keep one entry per ID; edited notes replace the previous measurement.
class NoteLayoutCache {
  final _entries = <String, (Object, NoteTileLayout)>{};
  void clear() => _entries.clear();
  void retain(Set<String> ids) =>
      _entries.removeWhere((id, _) => !ids.contains(id));
  NoteTileLayout measure(
    Note note, {
    required double cellWidth,
    required int columns,
    required TextScaler scaler,
    required TextDirection direction,
    String? excerpt,
  }) {
    final key = (note, cellWidth, columns, scaler, direction, excerpt);
    final existing = _entries[note.id];
    if (existing != null && existing.$1 == key) return existing.$2;
    final value = NoteTileLayout.measure(
      note,
      cellWidth: cellWidth,
      columns: columns,
      scaler: scaler,
      direction: direction,
      searchExcerpt: excerpt,
    );
    _entries[note.id] = (key, value);
    return value;
  }
}

/// Unlike a box StaggeredGrid inside a SingleChildScrollView, SliverGrid only
/// mounts visible/cache-range cards. Variable heights AND wide tiles survive.
class LazyBentoGrid extends StatelessWidget {
  final List<Note> notes;
  final NoteLayoutCache cache;
  final Object? layoutToken;
  final bool packGaps;
  final String? Function(String) excerpt;
  final Widget Function(BuildContext, Note, int) cardBuilder;
  const LazyBentoGrid({
    super.key,
    required this.notes,
    required this.cache,
    this.layoutToken,
    this.packGaps = false,
    required this.excerpt,
    required this.cardBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final delegate = BentoGridDelegate(
      notes: notes,
      layoutToken: layoutToken,
      packGaps: packGaps,
      cache: cache,
      scaler: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
      excerpt: excerpt,
    );
    if (!packGaps) return _grid(delegate, notes);

    BentoGridLayout? currentLayout;
    Widget? grid;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final layout = delegate.getLayout(constraints);
        if (!identical(currentLayout, layout)) {
          currentLayout = layout;
          grid = _grid(delegate, [
            for (final index in layout.sourceIndices) notes[index],
          ]);
        }
        return grid!;
      },
    );
  }

  Widget _grid(BentoGridDelegate delegate, List<Note> orderedNotes) {
    final indices = {
      for (var i = 0; i < orderedNotes.length; i++)
        'note-tile-${orderedNotes[i].id}': i,
    };
    return SliverGrid(
      gridDelegate: delegate,
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final note = orderedNotes[index];
          return SizedBox(
            key: ValueKey('note-tile-${note.id}'),
            child: cardBuilder(context, note, index),
          );
        },
        childCount: orderedNotes.length,
        addAutomaticKeepAlives: false,
        findChildIndexCallback: (key) =>
            key is ValueKey<String> ? indices[key.value] : null,
      ),
    );
  }
}

class BentoGridDelegate extends SliverGridDelegate {
  final List<Note> notes;
  final Object? layoutToken;
  final bool packGaps;
  final NoteLayoutCache cache;
  final TextScaler scaler;
  final TextDirection direction;
  final String? Function(String) excerpt;
  BentoGridLayout? _layout;
  double? _width;
  BentoGridDelegate({
    required this.notes,
    this.layoutToken,
    this.packGaps = false,
    required this.cache,
    required this.scaler,
    required this.direction,
    required this.excerpt,
  });

  @override
  BentoGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    if (_layout != null && width == _width) return _layout!;
    final columns = width < 300 || (width < 600 && scaler.scale(16) > 21)
        ? 1
        : width > 900
        ? 6
        : width > 600
        ? 4
        : 2;
    final cell = (width - (columns - 1) * 12) / columns;
    _width = width;
    return _layout = BentoGridLayout(
      width: width,
      columns: columns,
      reverse: axisDirectionIsReversed(constraints.crossAxisDirection),
      packGaps: packGaps,
      tiles: [
        for (final note in notes)
          cache.measure(
            note,
            cellWidth: cell,
            columns: columns,
            scaler: scaler,
            direction: direction,
            excerpt: excerpt(note.id),
          ),
      ],
    );
  }

  @override
  bool shouldRelayout(covariant BentoGridDelegate oldDelegate) {
    final changed =
        !listEquals(notes, oldDelegate.notes) ||
        scaler != oldDelegate.scaler ||
        direction != oldDelegate.direction ||
        layoutToken != oldDelegate.layoutToken ||
        packGaps != oldDelegate.packGaps;
    if (!changed) {
      _layout = oldDelegate._layout;
      _width = oldDelegate._width;
    }
    return changed;
  }
}

/// Compact geometry, not widgets. Prefix/suffix bounds handle tall/wide tiles
/// whose visual order can differ from their source index, without missing cards.
class BentoGridLayout extends SliverGridLayout {
  static const _gap = 12.0;
  final List<SliverGridGeometry> geometries = [];
  final List<int> sourceIndices;
  final List<double> _bottoms = [], _tops = [];
  BentoGridLayout({
    required double width,
    required int columns,
    required List<NoteTileLayout> tiles,
    bool reverse = false,
    bool packGaps = false,
  }) : sourceIndices = List.generate(tiles.length, (index) => index) {
    final fillGaps = packGaps && columns > 1;
    var placement = _place(width, columns, tiles, sourceIndices, fillGaps);
    if (fillGaps &&
        tiles.any((tile) => tile.span > 1) &&
        tiles.any((tile) => tile.span == 1)) {
      // A spanning card can separate short and tall cards that would fit
      // together. Try spanning cards first and use it only if it saves space.
      final byWidth = [...sourceIndices]
        ..sort((a, b) {
          final bySpan = tiles[b].span.compareTo(tiles[a].span);
          return bySpan != 0 ? bySpan : a.compareTo(b);
        });
      final grouped = _place(width, columns, tiles, byWidth, true);
      if (grouped.$2 < placement.$2 - .001) placement = grouped;
    }
    final positions = placement.$1;
    if (fillGaps) {
      // Give the sliver a visual index order so a backfilled card doesn't
      // keep every intervening source index mounted while scrolling.
      sourceIndices.sort((a, b) {
        final first = positions[a]!, second = positions[b]!;
        final byTop = first.scrollOffset.compareTo(second.scrollOffset);
        return byTop != 0
            ? byTop
            : first.crossAxisOffset.compareTo(second.crossAxisOffset);
      });
    }
    var bottom = 0.0;
    for (final index in sourceIndices) {
      final position = positions[index]!;
      geometries.add(
        reverse
            ? SliverGridGeometry(
                scrollOffset: position.scrollOffset,
                crossAxisOffset:
                    width - position.crossAxisOffset - position.crossAxisExtent,
                mainAxisExtent: position.mainAxisExtent,
                crossAxisExtent: position.crossAxisExtent,
              )
            : position,
      );
      bottom = math.max(bottom, position.trailingScrollOffset);
      _bottoms.add(bottom);
    }
    _tops.addAll(List.filled(tiles.length, 0));
    var top = double.infinity;
    for (var i = tiles.length - 1; i >= 0; i--) {
      top = math.min(top, geometries[i].scrollOffset);
      _tops[i] = top;
    }
  }

  static (List<SliverGridGeometry?>, double) _place(
    double width,
    int columns,
    List<NoteTileLayout> tiles,
    List<int> order,
    bool fillGaps,
  ) {
    final tracks = List.filled(columns, 0.0);
    final gaps = <({int column, double start, double end})>[];
    final positions = List<SliverGridGeometry?>.filled(tiles.length, null);
    final cell = (width - (columns - 1) * _gap) / columns;
    var bottom = 0.0;
    for (final index in order) {
      final tile = tiles[index];
      var x = 0, y = double.infinity;
      final span = tile.span.clamp(1, columns);
      for (var start = 0; start <= columns - span; start++) {
        var top = 0.0;
        for (var c = start; c < start + span; c++) {
          top = math.max(top, tracks[c]);
        }
        if (top < y) {
          x = start;
          y = top;
        }
      }
      final heightWithGap = tile.height + _gap;
      var pocket = -1;
      if (fillGaps && span == 1) {
        for (var i = 0; i < gaps.length; i++) {
          final gap = gaps[i];
          if (gap.start < y && gap.start + heightWithGap <= gap.end) {
            pocket = i;
            x = gap.column;
            y = gap.start;
          }
        }
      }
      final nextTop = y + heightWithGap;
      if (pocket >= 0) {
        final gap = gaps[pocket];
        if (nextTop < gap.end) {
          gaps[pocket] = (column: x, start: nextTop, end: gap.end);
        } else {
          gaps.removeAt(pocket);
        }
      } else {
        for (var c = x; c < x + span; c++) {
          if (fillGaps && tracks[c] < y) {
            gaps.add((column: c, start: tracks[c], end: y));
          }
          tracks[c] = nextTop;
        }
      }
      positions[index] = SliverGridGeometry(
        scrollOffset: y,
        crossAxisOffset: x * (cell + _gap),
        mainAxisExtent: tile.height,
        crossAxisExtent: cell * span + _gap * (span - 1),
      );
      bottom = math.max(bottom, y + tile.height);
    }
    return (positions, bottom);
  }

  int _firstAfter(List<double> values, double offset) {
    var low = 0, high = values.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (values[middle] < offset) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) => _firstAfter(
    _bottoms,
    scrollOffset,
  ).clamp(0, math.max(0, geometries.length - 1));
  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) => _firstAfter(
    _tops,
    scrollOffset + .001,
  ).clamp(0, math.max(0, geometries.length - 1));
  @override
  SliverGridGeometry getGeometryForChildIndex(int index) => geometries[index];
  @override
  double computeMaxScrollOffset(int childCount) =>
      childCount == 0 ? 0 : _bottoms[childCount - 1];
}
