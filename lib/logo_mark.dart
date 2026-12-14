import 'package:flutter/material.dart';

/// The iRecorder logo: a red recording dot with two grey ripple rings in a white circle (same geometry as
/// the launcher icon).
class LogoMark extends StatelessWidget {
  final double size;

  const LogoMark({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    Paint ring(double w, Color col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * size.width / 108 * 1.5
      ..color = col;
    // The launcher shows a 72 dp window of its 108 dp icon, so the mark is scaled by 1.5 to fill the circle.
    final k = size.width / 108 * 1.5;
    canvas.drawCircle(c, 30.5 * k, ring(2.2, const Color(0xFFC4C4C4)));
    canvas.drawCircle(c, 23.5 * k, ring(2.8, const Color(0xFF7A7A7A)));
    canvas.drawCircle(c, 15 * k, Paint()..color = const Color(0xFFE60000));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
