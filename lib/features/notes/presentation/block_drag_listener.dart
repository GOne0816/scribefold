import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'block_drag_feedback.dart';

/// Hold-to-drag keeps native text selection in focused editors. Once a direction
/// wins, only that axis reaches Flutter's reorder engine for this pointer.
class BlockDragListener extends ReorderableDragStartListener {
  const BlockDragListener({
    super.key,
    required super.index,
    required super.child,
    super.enabled,
  });
  @override
  MultiDragGestureRecognizer createRecognizer() =>
      _BlockDragRecognizer(debugOwner: this);
}

class _BlockDragRecognizer extends DelayedMultiDragGestureRecognizer {
  _BlockDragRecognizer({super.debugOwner})
    : super(delay: const Duration(milliseconds: 650));

  @override
  set onStart(GestureMultiDragStartCallback? callback) {
    super.onStart = callback == null
        ? null
        : (position) {
            final delegate = callback(position);
            return delegate == null
                ? null
                : _AxisLockedDrag(delegate, position);
          };
  }
}

class _AxisLockedDrag extends Drag {
  final Drag delegate;
  final Offset origin;
  Offset distance = Offset.zero;
  double forwardedY = 0;
  BlockDragAxis axis = BlockDragAxis.undecided;
  _AxisLockedDrag(this.delegate, this.origin);

  @override
  void update(DragUpdateDetails details) {
    distance += details.delta;
    axis = BlockDragMotion.resolveAxis(axis, distance);
    // A visual transform alone is insufficient: the reorder list would still
    // move neighbouring gaps and edge-scroll on every vertical update.
    if (axis != BlockDragAxis.vertical) return;
    final dy = distance.dy - forwardedY;
    forwardedY = distance.dy;
    delegate.update(
      DragUpdateDetails(
        sourceTimeStamp: details.sourceTimeStamp,
        delta: Offset(0, dy),
        globalPosition: origin + Offset(0, forwardedY),
      ),
    );
  }

  @override
  void end(DragEndDetails details) => delegate.end(details);
  @override
  void cancel() => delegate.cancel();
}
