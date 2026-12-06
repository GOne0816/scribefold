import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// The note palette supplies one stable card finish in reading and editing.
class DetailsCardSurface extends StatelessWidget {
  final Widget child;
  final bool cardFace;
  const DetailsCardSurface({
    super.key,
    required this.child,
    this.cardFace = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: cardFace
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(
                    colors.surfaceContainer,
                    colors.primary,
                    dark ? .24 : .16,
                  )!,
                  Color.lerp(colors.surfaceContainerLow, colors.primary, .07)!,
                  Color.lerp(colors.surfaceContainer, colors.primary, .14)!,
                ],
                stops: [.0, .64, 1],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(
                    colors.surfaceContainerLow,
                    colors.primary,
                    dark ? .17 : .12,
                  )!,
                  Color.lerp(colors.surfaceContainerLow, colors.primary, .045)!,
                ],
              ),
        border: Border.all(
          color: colors.primary.withValues(alpha: cardFace ? .35 : .28),
        ),
        borderRadius: BorderRadius.circular(noteCardCornerRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(noteCardCornerRadius),
        child: Stack(
          children: [
            if (cardFace)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: CustomPaint(painter: _CardSheen(colors.primary)),
                  ),
                ),
              )
            else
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

class _CardSheen extends CustomPainter {
  const _CardSheen(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final plane = Path()
      ..moveTo(w * .70, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * .58)
      ..lineTo(w * .43, h)
      ..close();
    final sheen = LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: [color.withValues(alpha: .12), color.withValues(alpha: 0)],
    );
    canvas.drawPath(
      plane,
      Paint()..shader = sheen.createShader(Offset.zero & size),
    );
    canvas.drawLine(
      Offset(w * .70, 0),
      Offset(w * .43, h),
      Paint()
        ..color = color.withValues(alpha: .12)
        ..strokeWidth = .7,
    );
  }

  @override
  bool shouldRepaint(_CardSheen oldDelegate) => color != oldDelegate.color;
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
