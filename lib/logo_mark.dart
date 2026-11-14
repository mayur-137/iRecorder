import 'package:flutter/material.dart';

/// The iRecorder logo: a red recording dot with two grey ripple rings in a white circle (like the launcher
/// icon, 108 x 108 grid).
class LogoMark extends StatelessWidget {
  final double size;

  const LogoMark({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 108;
    final c = Offset(54 * k, 54 * k);
    canvas.drawCircle(c, 54 * k, Paint()..color = Colors.white);

    Paint ring(double w, Color col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * k
      ..color = col;
    // The launcher shows a 72 dp window of the 108 dp icon, so the mark is scaled up to fill this circle.
    const s = 1.5;
    canvas.drawCircle(c, 30.5 * k * s, ring(2.2 * s, const Color(0xFFC4C4C4)));
    canvas.drawCircle(c, 23.5 * k * s, ring(2.8 * s, const Color(0xFF7A7A7A)));
    canvas.drawCircle(c, 15 * k * s, Paint()..color = const Color(0xFFE60000));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
