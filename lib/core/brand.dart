import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// OC屋 标志：一扇透着暖光的门，门里有个小小的身影。
class OcLogo extends StatelessWidget {
  const OcLogo({super.key, this.size = 44, this.showShadow = true});

  final double size;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A2420), Color(0xFF7B4034), Color(0xFFC97A5B)],
        ),
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: const Color(0xFF7B4034).withOpacity(0.35),
                  blurRadius: size * 0.5,
                  offset: Offset(0, size * 0.16),
                ),
              ]
            : null,
      ),
      child: CustomPaint(painter: _DoorPainter()),
    );
  }
}

class _DoorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final doorRect = Rect.fromLTWH(w * 0.28, h * 0.18, w * 0.44, h * 0.66);
    final door = RRect.fromRectAndCorners(
      doorRect,
      topLeft: Radius.circular(w * 0.22),
      topRight: Radius.circular(w * 0.22),
      bottomLeft: const Radius.circular(2),
      bottomRight: const Radius.circular(2),
    );
    canvas.drawRRect(
      door,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE7C4), Color(0xFFE9A178)],
        ).createShader(doorRect),
    );
    // 门里的身影
    final headCenter = Offset(w * 0.5, h * 0.46);
    canvas.drawCircle(headCenter, w * 0.072, Paint()..color = const Color(0xFF4A2A22));
    final body = Path()
      ..moveTo(w * 0.5 - w * 0.10, h * 0.72)
      ..cubicTo(
        w * 0.5 - w * 0.10, h * 0.58,
        w * 0.5 + w * 0.10, h * 0.58,
        w * 0.5 + w * 0.10, h * 0.72,
      )
      ..close();
    canvas.drawPath(body, Paint()..color = const Color(0xFF4A2A22));
    // 光斑
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.34),
      w * 0.05,
      Paint()..color = const Color(0xFFFFF6E4).withOpacity(0.85),
    );
    // 门框线
    canvas.drawRRect(
      door,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.022
        ..color = Colors.white.withOpacity(0.42),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 背景装饰：漂浮的细线与圆点，用于空状态与封面。
class FloatingDots extends StatefulWidget {
  const FloatingDots({super.key, this.color, this.count = 14});

  final Color? color;
  final int count;

  @override
  State<FloatingDots> createState() => _FloatingDotsState();
}

class _FloatingDotsState extends State<FloatingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.scheme.primary;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          painter: _DotsPainter(progress: _c.value, color: color, count: widget.count),
        ),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter({required this.progress, required this.color, required this.count});

  final double progress;
  final Color color;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < count; i++) {
      final rnd = math.Random(i * 977);
      final baseX = rnd.nextDouble() * size.width;
      final speed = 0.2 + rnd.nextDouble() * 0.5;
      final phase = (progress * speed + rnd.nextDouble()) % 1.0;
      final y = size.height * (1 - phase);
      final radius = 1.2 + rnd.nextDouble() * 2.6;
      final alpha = (math.sin(phase * math.pi) * 0.35).clamp(0.0, 0.35);
      canvas.drawCircle(
        Offset(baseX + math.sin(phase * 6.28 + i) * 12, y),
        radius,
        Paint()..color = color.withOpacity(alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter old) =>
      old.progress != progress || old.color != color;
}
