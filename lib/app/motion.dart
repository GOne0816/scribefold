import 'package:flutter/material.dart';

/// Short, shared timings; accessibility's reduced-motion preference wins.
abstract final class NexaMotion {
  static const quick = Duration(milliseconds: 180);
  static const open = Duration(milliseconds: 220);
  static const close = Duration(milliseconds: 180);
  static const curve = Curves.easeOutCubic;

  static Duration duration(BuildContext context, Duration value) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;
}

/// Bypass AnimatedSize entirely with reduced motion. A zero-duration size
/// controller can synchronously dirty its render object during layout.
class NexaAnimatedSize extends StatelessWidget {
  final Widget child;
  final AlignmentGeometry alignment;
  const NexaAnimatedSize({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          duration: NexaMotion.quick,
          curve: NexaMotion.curve,
          alignment: alignment,
          child: child,
        );
}

/// Animate paint only. A card keeps its identity when sorting or selecting, so
/// existing cards don't fade in again after each note update or filter change.
class CardEntrance extends StatefulWidget {
  final bool animate;
  final int index;
  final Widget child;
  const CardEntrance({
    super.key,
    required this.animate,
    required this.index,
    required this.child,
  });

  @override
  State<CardEntrance> createState() => _CardEntranceState();
}

class _CardEntranceState extends State<CardEntrance>
    with SingleTickerProviderStateMixin {
  late final bool animate = widget.animate;
  late final int delay = widget.index.clamp(0, 6) * 20;
  late final controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 280 + delay),
    value: animate ? 0 : 1,
  );
  late final progress = CurvedAnimation(
    parent: controller,
    curve: Interval(delay / (280 + delay), 1, curve: NexaMotion.curve),
  );
  bool started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!animate) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.value = 1;
    } else if (!started) {
      controller.forward();
    }
    started = true;
  }

  @override
  void dispose() {
    if (animate) {
      progress.dispose();
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !animate
      // Recycled cards never animate. Don't allocate tickers, opacity or
      // translation render objects while flinging through the grid.
      ? RepaintBoundary(child: widget.child)
      : FadeTransition(
          opacity: progress,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .035),
              end: Offset.zero,
            ).animate(progress),
            child: RepaintBoundary(child: widget.child),
          ),
        );
}

/// Only the new rail accepts input/semantics during the cross-fade. Fixed
/// height and paint transforms keep buttons and the keyboard from jumping.
class PillMenuTransition extends StatelessWidget {
  final Widget child;
  const PillMenuTransition({super.key, required this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: AnimatedSwitcher(
      duration: NexaMotion.duration(context, NexaMotion.quick),
      switchInCurve: NexaMotion.curve,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [
          for (final child in previous)
            IgnorePointer(child: ExcludeSemantics(child: child)),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(.035, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: child,
    ),
  );
}

/// Reveal a small surface diagonally outward from its bottom-right control.
class NexaAnchorReveal extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;
  const NexaAnchorReveal({
    super.key,
    required this.animation,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: animation,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(.065, .13),
        end: Offset.zero,
      ).animate(animation),
      child: ScaleTransition(
        alignment: Alignment.bottomRight,
        scale: Tween(begin: .92, end: 1.0).animate(animation),
        child: child,
      ),
    ),
  );
}

/// Move one stable, full-size page layer. No scaled glyphs, opacity/saveLayer,
/// animated typography, shared-element overlay or preview/editor swap.
class NotePageTransition extends StatelessWidget {
  final Animation<double> animation;
  final Color color;
  final String noteId;
  final Widget child;
  final bool fromCreateButton;
  const NotePageTransition({
    super.key,
    required this.animation,
    required this.color,
    required this.noteId,
    required this.child,
    this.fromCreateButton = false,
  });
  @override
  Widget build(BuildContext context) => ColoredBox(
    key: ValueKey('note-transition-$noteId'),
    color: color,
    child: MediaQuery.disableAnimationsOf(context)
        ? child
        : ClipRect(
            child: SlideTransition(
              position: Tween<Offset>(
                begin: fromCreateButton
                    ? const Offset(.075, .055)
                    : const Offset(0, .025),
                end: Offset.zero,
              ).animate(CurveTween(curve: NexaMotion.curve).animate(animation)),
              child: RepaintBoundary(child: child),
            ),
          ),
  );
}
