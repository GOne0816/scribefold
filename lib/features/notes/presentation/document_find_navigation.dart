import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;

Future<void> findNextLayout() {
  WidgetsBinding.instance.ensureVisualUpdate();
  return WidgetsBinding.instance.endOfFrame;
}

/// Seek lazy sliver children without eagerly creating every editor. Start with
/// an index estimate, then correct using actual mounted block positions/heights.
Future<BuildContext?> findBlockContext({
  required ScrollController scroll,
  required List<String> ids,
  required Map<String, GlobalKey> keys,
  required int index,
  required bool Function() current,
}) async {
  if (index < 0 || index >= ids.length) return null;
  var directionBefore = 0, turns = 0;
  for (var attempt = 0; attempt < 80 && current(); attempt++) {
    final target = keys[ids[index]]?.currentContext;
    if (target != null) return target;
    if (!scroll.hasClients) return null;
    final position = scroll.position;
    double step;
    final mounted = <({int index, RenderBox box})>[];
    for (var i = 0; i < ids.length; i++) {
      final render = keys[ids[i]]?.currentContext?.findRenderObject();
      if (render is RenderBox && render.attached && render.hasSize) {
        mounted.add((index: i, box: render));
      }
    }
    if (attempt == 0 || mounted.isEmpty) {
      step =
          position.maxScrollExtent * index / math.max(1, ids.length - 1) -
          position.pixels;
    } else {
      final first = mounted.first, last = mounted.last;
      final direction = index < first.index ? -1 : 1;
      if (directionBefore != 0 && direction != directionBefore) turns++;
      directionBefore = direction;
      final anchor = direction < 0 ? first : last;
      final average = last.index > first.index
          ? (last.box.localToGlobal(Offset.zero).dy -
                    first.box.localToGlobal(Offset.zero).dy) /
                (last.index - first.index)
          : anchor.box.size.height;
      final cap = position.viewportDimension * (turns > 1 ? 1 : 8);
      step = (math.max(28, average) * (index - anchor.index))
          .clamp(-cap, cap)
          .toDouble();
    }
    final next = (position.pixels + step).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    scroll.jumpTo(next);
    await findNextLayout();
  }
  return current() ? keys[ids[index]]?.currentContext : null;
}

RenderParagraph? findParagraph(RenderObject root, {String? text}) {
  RenderParagraph? found;
  void visit(RenderObject object) {
    if (found != null) return;
    if (object is RenderParagraph &&
        (text == null ||
            object.text.toPlainText(includePlaceholders: false) == text)) {
      found = object;
    } else {
      object.visitChildren(visit);
    }
  }

  visit(root);
  return found;
}

/// Native RichText counts decorative link widgets; stored cells don't. Translate
/// source offsets for read-only search geometry without introducing characters.
int _layoutOffset(InlineSpan span, int sourceOffset) {
  var source = 0, layout = 0;
  int? result;
  void visit(InlineSpan span) {
    if (result != null) return;
    if (span is q.DecorativeWidgetSpan) {
      layout++;
      return;
    }
    if (span is TextSpan) {
      final text = span.text ?? '';
      if (sourceOffset <= source + text.length) {
        result = layout + sourceOffset - source;
        return;
      }
      source += text.length;
      layout += text.length;
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child);
      }
    }
  }

  visit(span);
  return result ?? layout;
}

Rect? paragraphFindRect(RenderParagraph render, int start, int end) {
  if (!render.hasSize) return null;
  final boxes = render.getBoxesForSelection(
    TextSelection(
      baseOffset: _layoutOffset(render.text, start),
      extentOffset: _layoutOffset(render.text, end),
    ),
  );
  if (boxes.isEmpty) return null;
  final local = boxes.first.toRect();
  return Rect.fromPoints(
    render.localToGlobal(local.topLeft),
    render.localToGlobal(local.bottomRight),
  );
}
