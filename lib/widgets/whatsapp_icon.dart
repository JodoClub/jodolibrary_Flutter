import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Crisp vector WhatsApp speech-bubble + phone handset icon.
class WhatsAppIcon extends StatelessWidget {
  final double size;
  final Color color;

  const WhatsAppIcon({
    super.key,
    this.size = 18,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _WhatsAppPainter(color: color),
    );
  }
}

class _WhatsAppPainter extends CustomPainter {
  final Color color;
  const _WhatsAppPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeWidth = math.max(1.4, w * 0.105);

    final ringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Outer rounded speech bubble with bottom-left tail
    final r = w * 0.39;
    final cx = w * 0.52;
    final cy = h * 0.47;
    final bubblePath = Path();
    // Arc from bottom-left (approx 132 deg) clockwise around ~305 deg
    const startAngle = 2.48; // ~142 deg
    const sweepAngle = 5.42; // ~310 deg
    bubblePath.addArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      startAngle,
      sweepAngle,
    );
    // Tail down-left
    bubblePath.lineTo(w * 0.10, h * 0.90);
    bubblePath.close();
    canvas.drawPath(bubblePath, ringPaint);

    // Phone receiver handset inside bubble
    final handsetPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, w * 0.115)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final handsetPath = Path()
      ..moveTo(w * 0.38, h * 0.33)
      ..quadraticBezierTo(w * 0.34, h * 0.49, w * 0.46, h * 0.58)
      ..quadraticBezierTo(w * 0.56, h * 0.65, w * 0.67, h * 0.60);
    canvas.drawPath(handsetPath, handsetPaint);
  }

  @override
  bool shouldRepaint(covariant _WhatsAppPainter oldDelegate) =>
      oldDelegate.color != color;
}
