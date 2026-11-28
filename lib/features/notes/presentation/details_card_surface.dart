import 'package:flutter/material.dart';

/// Opaque gradient and three static strokes, with no images, blur, shadows,
/// shader masks or background animation. The note's existing accent supplies color.
class DetailsCardSurface extends StatelessWidget {
  final Widget child;
  const DetailsCardSurface({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(colors.surface, colors.primary, dark ? .18 : .13)!,
            Color.lerp(colors.surface, colors.primary, dark ? .07 : .04)!,
          ],
        ),
        border: Border.all(color: colors.primary.withValues(alpha: .28)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              right: 0,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: CustomPaint(
                    size: const Size(112, 72),
                    painter: _CardContours(
                      colors.primary.withValues(alpha: .16),
                    ),
                  ),
                ),
              ),
            ),
            Material(type: MaterialType.transparency, child: child),
          ],
        ),
      ),
    );
  }
}

class _CardContours extends CustomPainter {
  final Color color;
  const _CardContours(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (final radius in [44.0, 66.0, 88.0]) {
      canvas.drawCircle(Offset(size.width + 8, -12), radius, paint);
    }
  }

  @override
  bool shouldRepaint(_CardContours oldDelegate) => color != oldDelegate.color;
}
