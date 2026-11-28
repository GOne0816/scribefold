import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Horizontal intent stays relative to the held point, not a screen-edge target.
/// A vertical gesture remains a reorder even if the finger later drifts sideways.
enum BlockDragAxis { undecided, vertical, horizontal }

class BlockDragMotion {
  static const threshold = 72.0;
  final Offset delta;
  final BlockDragAxis axis;
  const BlockDragMotion({
    this.delta = Offset.zero,
    this.axis = BlockDragAxis.undecided,
  });
  static BlockDragAxis resolveAxis(BlockDragAxis current, Offset delta) {
    if (current != BlockDragAxis.undecided || delta.distance <= 18) {
      return current;
    }
    return delta.dx.abs() > delta.dy.abs() * 1.2
        ? BlockDragAxis.horizontal
        : BlockDragAxis.vertical;
  }

  bool get horizontal => axis == BlockDragAxis.horizontal;
  bool get copy => horizontal && delta.dx <= -threshold;
  bool get delete => horizontal && delta.dx >= threshold;
  bool get armed => copy || delete;
}

/// Same constraints and child as the document: painting the lift outside its
/// bounds avoids changing line wraps, indents or the text's leading edge.
class BlockDragFeedback extends StatelessWidget {
  final ValueListenable<BlockDragMotion> motion;
  final Widget child;
  const BlockDragFeedback({
    super.key,
    required this.motion,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder<BlockDragMotion>(
      valueListenable: motion,
      child: child,
      builder: (context, value, child) {
        final copy = value.delta.dx < 0;
        final accent = value.horizontal
            ? (copy ? colors.primary : colors.error)
            : colors.primary;
        final fill = Color.lerp(colors.surface, colors.primary, .07)!;
        final travel = value.horizontal
            ? value.delta.dx.clamp(-112.0, 112.0)
            : 0.0;
        return ClipRRect(
          key: const ValueKey('drag-feedback'),
          clipper: const _LiftedBlockClip(),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                left: -6,
                right: -6,
                top: -3,
                bottom: -3,
                child: ColoredBox(
                  key: const ValueKey('drag-feedback-surface'),
                  color: value.horizontal
                      ? Color.lerp(
                          colors.surface,
                          accent,
                          value.armed ? .28 : .14,
                        )!
                      : fill,
                ),
              ),
              if (value.horizontal && travel.abs() > 0)
                Positioned(
                  top: -3,
                  bottom: -3,
                  right: copy ? -6 : null,
                  left: copy ? null : -6,
                  width: travel.abs(),
                  child: _SwipeAction(
                    copy: copy,
                    armed: value.armed,
                    accent: accent,
                  ),
                ),
              Transform.translate(
                offset: Offset(travel, 0),
                child: CustomPaint(
                  painter: _LiftedBlockPaint(fill, accent, value.horizontal),
                  child: child,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Centre the action within the revealed area, never the entire block. Narrow
/// reveals show a complete icon; the label joins only when it fits at text scale.
class _SwipeAction extends StatelessWidget {
  final bool copy, armed;
  final Color accent;
  const _SwipeAction({
    required this.copy,
    required this.armed,
    required this.accent,
  });
  @override
  Widget build(BuildContext context) {
    final label = copy ? 'Copy' : 'Delete';
    final style = TextStyle(
      color: Theme.of(context).colorScheme.onSurface,
      fontFamily: 'Roboto',
      fontSize: 12,
      height: 1.1,
      fontWeight: FontWeight.w600,
    );
    final measure = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final labelWidth = measure.width;
    measure.dispose();
    return ClipRect(
      child: Semantics(
        liveRegion: true,
        excludeSemantics: true,
        label: armed
            ? 'Release to ${label.toLowerCase()}'
            : 'Swipe ${copy ? 'left' : 'right'} to ${label.toLowerCase()}',
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            key: const ValueKey('swipe-action-slot'),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  copy ? Icons.copy_rounded : Icons.delete_outline_rounded,
                  key: const ValueKey('swipe-action-icon'),
                  size: 18,
                  color: accent,
                ),
                if (constraints.maxWidth >= labelWidth + 18 + 6 + 16) ...[
                  const SizedBox(width: 6),
                  Text(
                    label,
                    key: const ValueKey('swipe-action-label'),
                    style: style,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LiftedBlockClip extends CustomClipper<RRect> {
  const _LiftedBlockClip();
  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    Rect.fromLTRB(-6, -3, size.width + 6, size.height + 3),
    const Radius.circular(12),
  );
  @override
  bool shouldReclip(_LiftedBlockClip oldClipper) => false;
}

class _LiftedBlockPaint extends CustomPainter {
  final Color fill, accent;
  final bool horizontal;
  const _LiftedBlockPaint(this.fill, this.accent, this.horizontal);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(-6, -3, size.width + 6, size.height + 3),
      const Radius.circular(12),
    );
    canvas.drawRRect(rect, Paint()..color = fill);
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = accent.withValues(alpha: horizontal ? .35 : .25),
    );
  }

  @override
  bool shouldRepaint(_LiftedBlockPaint old) =>
      old.fill != fill || old.accent != accent || old.horizontal != horizontal;
}
