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
  final String? Function(String) excerpt;
  final Widget Function(BuildContext, Note, int) cardBuilder;
  const LazyBentoGrid({
    super.key,
    required this.notes,
    required this.cache,
    this.layoutToken,
    required this.excerpt,
    required this.cardBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final indices = {
      for (var i = 0; i < notes.length; i++) 'note-tile-${notes[i].id}': i,
    };
    return SliverGrid(
      gridDelegate: BentoGridDelegate(
        notes: notes,
        layoutToken: layoutToken,
        cache: cache,
        scaler: MediaQuery.textScalerOf(context),
        direction: Directionality.of(context),
        excerpt: excerpt,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) => SizedBox(
          key: ValueKey('note-tile-${notes[index].id}'),
          child: cardBuilder(context, notes[index], index),
        ),
        childCount: notes.length,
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
  final NoteLayoutCache cache;
  final TextScaler scaler;
  final TextDirection direction;
  final String? Function(String) excerpt;
  BentoGridLayout? _layout;
  double? _width;
  BentoGridDelegate({
    required this.notes,
    this.layoutToken,
    required this.cache,
    required this.scaler,
    required this.direction,
    required this.excerpt,
  });

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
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
        layoutToken != oldDelegate.layoutToken;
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
  final List<SliverGridGeometry> geometries = [];
  final List<double> _bottoms = [], _tops = [];
  BentoGridLayout({
    required double width,
    required int columns,
    required List<NoteTileLayout> tiles,
    bool reverse = false,
  }) {
    final tracks = List.filled(columns, 0.0);
    final cell = (width - (columns - 1) * 12) / columns;
    var bottom = 0.0;
    for (final tile in tiles) {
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
      final extent = cell * span + 12 * (span - 1);
      final left = x * (cell + 12);
      geometries.add(
        SliverGridGeometry(
          scrollOffset: y,
          crossAxisOffset: reverse ? width - left - extent : left,
          mainAxisExtent: tile.height,
          crossAxisExtent: extent,
        ),
      );
      for (var c = x; c < x + span; c++) {
        tracks[c] = y + tile.height + 12;
      }
      bottom = math.max(bottom, y + tile.height);
      _bottoms.add(bottom);
    }
    _tops.addAll(List.filled(tiles.length, 0));
    var top = double.infinity;
    for (var i = tiles.length - 1; i >= 0; i--) {
      top = math.min(top, geometries[i].scrollOffset);
      _tops[i] = top;
    }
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
