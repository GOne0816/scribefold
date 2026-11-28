import 'package:flutter/material.dart';

class ScribefoldMark extends StatelessWidget {
  const ScribefoldMark({super.key});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: const SizedBox.square(
      dimension: 64,
      child: CustomPaint(painter: _MarkPainter()),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 108, size.height / 108);
    final paint = Paint()..isAntiAlias = true;
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 108, 108),
      paint..color = const Color(0xff272347),
    );
    final page = Path()
      ..moveTo(34, 29)
      ..lineTo(62, 29)
      ..lineTo(76, 43)
      ..lineTo(76, 75)
      ..quadraticBezierTo(76, 80, 71, 80)
      ..lineTo(34, 80)
      ..quadraticBezierTo(29, 80, 29, 75)
      ..lineTo(29, 34)
      ..quadraticBezierTo(29, 29, 34, 29)
      ..close();
    canvas.drawPath(page, paint..color = const Color(0xfff7f3eb));
    canvas.drawPath(
      Path()
        ..moveTo(62, 29)
        ..lineTo(62, 43)
        ..lineTo(76, 43)
        ..close(),
      paint..color = const Color(0xffb8a8fc),
    );
    paint
      ..color = const Color(0xff413a67)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(40, 56), const Offset(65, 56), paint);
    canvas.drawLine(const Offset(40, 67), const Offset(57, 67), paint);
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) => false;
}
