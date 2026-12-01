part of 'oc_painter.dart';

/// 发型：后发（身体之后）+ 前发（脸上）。
/// 全部为贝塞尔曲线，带渐变、发丝高光与发梢分束。
extension _OcHairPainting on OcPainter {
  Color get _hairLightC => look.hairLight;
  Color get _hairBaseC => look.hairBase;
  Color get _hairShadeC => look.hairShade;

  Paint _hairPaint(Rect rect) => _grad(
        [_hairLightC, _hairBaseC, _hairShadeC],
        rect,
        angle: 88,
        stops: const [0.0, 0.5, 1.0],
      );

  double get _sway => pose.hairSway + pose.hairFlow * 0.5;

  void _drawHairBack(Canvas canvas) {
    final hair = look.hair;
    if (hair == null) return;
    final style = hair.style;
    final volume = hair.p('volume', 1.0);
    final length = hair.p('length', 1.0);

    canvas.save();
    canvas.translate(180, 60);
    canvas.rotate(_sway * 0.9);
    canvas.translate(-180, -60);

    switch (style) {
      case 'long_straight':
        _longBack(canvas, volume, length, wavy: false);
        break;
      case 'wavy_long':
        _longBack(canvas, volume, length, wavy: true);
        break;
      case 'hime':
        _longBack(canvas, volume * 0.96, length * 1.02, wavy: false);
        _sideLock(canvas, 180 - 46 * volume, 96, true);
        _sideLock(canvas, 180 + 46 * volume, 96, false);
        break;
      case 'twintails':
        _capBack(canvas, volume);
        _tail(canvas, 180 - 42 * volume, 62, -1, length);
        _tail(canvas, 180 + 42 * volume, 62, 1, length);
        break;
      case 'ponytail':
        _capBack(canvas, volume);
        _ponytail(canvas, volume, length);
        break;
      case 'braid':
        _capBack(canvas, volume);
        _braid(canvas, volume, length);
        break;
      case 'bun':
        _capBack(canvas, volume);
        _bun(canvas, volume);
        break;
      case 'short_messy':
        _shortBack(canvas, volume, spiky: true);
        break;
      case 'pixie':
        _shortBack(canvas, volume, spiky: false);
        break;
      default: // bob
        _bobBack(canvas, volume, length);
    }
    canvas.restore();

    _hairShine(canvas);
  }

  void _longBack(Canvas canvas, double volume, double length, {required bool wavy}) {
    final bottom = 300 + 190 * length;
    final w = 58 * volume;
    final path = Path()
      ..moveTo(180 - w + 2, 78)
      ..cubicTo(180 - w - 6, 44, 180 - w * 0.5, 22, 180, 22)
      ..cubicTo(180 + w * 0.5, 22, 180 + w + 6, 44, 180 + w - 2, 78)
      ..cubicTo(180 + w + 4, 150, 180 + w + 10, 240, 180 + w + (wavy ? 14 : 6), bottom - 60)
      ..cubicTo(180 + w + (wavy ? 6 : 0), bottom - 20, 180 + w * 0.6, bottom, 180 + w * 0.5, bottom - 6)
      ..cubicTo(180 + w * 0.2, bottom - 26, 180 - w * 0.2, bottom - 26, 180 - w * 0.5, bottom - 6)
      ..cubicTo(180 - w * 0.6, bottom, 180 - w - (wavy ? 6 : 0), bottom - 20, 180 - w - (wavy ? 14 : 6), bottom - 60)
      ..cubicTo(180 - w - 10, 240, 180 - w - 4, 150, 180 - w + 2, 78)
      ..close();
    canvas.drawPath(path, _hairPaint(Rect.fromLTRB(180 - w, 22, 180 + w, bottom)));
    if (wavy) {
      for (var i = 0; i < 3; i++) {
        final y = 200.0 + i * 70;
        canvas.drawPath(
          Path()
            ..moveTo(180 - w * 0.82, y)
            ..cubicTo(180 - w * 0.55, y + 26, 180 - w * 0.95, y + 52, 180 - w * 0.6, y + 76),
          _line(_hairShadeC.withOpacity(0.22), 3.0),
        );
      }
    }
    // 发梢分束
    for (var i = -2; i <= 2; i++) {
      final x = 180 + i * 18.0;
      canvas.drawPath(
        Path()
          ..moveTo(x, bottom - 52)
          ..quadraticBezierTo(x + i * 2.0, bottom - 20, x + i * 1.2, bottom - 4),
        _line(_hairShadeC.withOpacity(0.25), 2.2),
      );
    }
  }

  void _bobBack(Canvas canvas, double volume, double length) {
    final w = 56 * volume;
    final bottom = 150 + 22 * length;
    final path = Path()
      ..moveTo(180 - w, 80)
      ..cubicTo(180 - w - 4, 42, 180 - w * 0.48, 20, 180, 20)
      ..cubicTo(180 + w * 0.48, 20, 180 + w + 4, 42, 180 + w, 80)
      ..cubicTo(180 + w + 4, 110, 180 + w + 6, bottom - 26, 180 + w - 6, bottom)
      ..cubicTo(180 + w * 0.5, bottom + 12, 180 + w * 0.2, bottom - 6, 180, bottom - 2)
      ..cubicTo(180 - w * 0.2, bottom - 6, 180 - w * 0.5, bottom + 12, 180 - w + 6, bottom)
      ..cubicTo(180 - w - 6, bottom - 26, 180 - w - 4, 110, 180 - w, 80)
      ..close();
    canvas.drawPath(path, _hairPaint(Rect.fromLTRB(180 - w, 20, 180 + w, bottom)));
  }

  void _capBack(Canvas canvas, double volume) {
    final w = 54 * volume;
    final path = Path()
      ..moveTo(180 - w, 78)
      ..cubicTo(180 - w - 4, 40, 180 - w * 0.48, 18, 180, 18)
      ..cubicTo(180 + w * 0.48, 18, 180 + w + 4, 40, 180 + w, 78)
      ..cubicTo(180 + w - 2, 96, 180 + w * 0.5, 106, 180, 106)
      ..cubicTo(180 - w * 0.5, 106, 180 - w + 2, 96, 180 - w, 78)
      ..close();
    canvas.drawPath(path, _hairPaint(Rect.fromLTRB(180 - w, 18, 180 + w, 106)));
  }

  void _shortBack(Canvas canvas, double volume, {required bool spiky}) {
    final w = 54 * volume;
    final path = Path()
      ..moveTo(180 - w, 76)
      ..cubicTo(180 - w - 4, 40, 180 - w * 0.48, 16, 180, 16)
      ..cubicTo(180 + w * 0.48, 16, 180 + w + 4, 40, 180 + w, 76)
      ..cubicTo(180 + w - 2, 96, 180 + w * 0.7, 110, 180 + w * 0.55, 118);
    if (spiky) {
      path
        ..lineTo(180 + w * 0.42, 106)
        ..lineTo(180 + w * 0.3, 120)
        ..lineTo(180 + w * 0.16, 104)
        ..lineTo(180, 118)
        ..lineTo(180 - w * 0.16, 104)
        ..lineTo(180 - w * 0.3, 120)
        ..lineTo(180 - w * 0.42, 106)
        ..lineTo(180 - w * 0.55, 118);
    }
    path
      ..cubicTo(180 - w * 0.7, 110, 180 - w + 2, 96, 180 - w, 76)
      ..close();
    canvas.drawPath(path, _hairPaint(Rect.fromLTRB(180 - w, 16, 180 + w, 120)));
  }

  void _sideLock(Canvas canvas, double x, double top, bool left) {
    final s = left ? -1.0 : 1.0;
    final path = Path()
      ..moveTo(x, top)
      ..cubicTo(x + s * 12, top + 40, x + s * 10, top + 90, x + s * 2, top + 128)
      ..cubicTo(x - s * 6, top + 132, x - s * 12, top + 120, x - s * 12, top + 100)
      ..cubicTo(x - s * 12, top + 60, x - s * 8, top + 26, x, top)
      ..close();
    canvas.drawPath(path, _hairPaint(Rect.fromLTWH(x - 16, top, 34, 130)));
  }

  void _tail(Canvas canvas, double x, double top, double dir, double length) {
    final bottom = 250 + 190 * length;
    final path = Path()
      ..moveTo(x, top)
      ..cubicTo(x + dir * 30, top + 40, x + dir * 48, top + 110, x + dir * 40, top + 180)
      ..cubicTo(x + dir * 36, bottom - 90, x + dir * 34, bottom - 30, x + dir * 22, bottom)
      ..cubicTo(x + dir * 10, bottom - 4, x + dir * 4, bottom - 40, x + dir * 8, bottom - 100)
      ..cubicTo(x + dir * 12, top + 160, x + dir * 4, top + 90, x - dir * 6, top + 20)
      ..close();
    canvas.drawPath(path, _hairPaint(Rect.fromLTRB(x - 10, top, x + dir * 50, bottom)));
    // 发圈
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x + dir * 2, top + 4), width: 22, height: 10),
      _fill(look.clothBase.withOpacity(0.9)),
    );
    for (var i = 0; i < 3; i++) {
      final y = top + 90 + i * 60.0;
      canvas.drawPath(
        Path()
          ..moveTo(x + dir * 30, y)
          ..quadraticBezierTo(x + dir * 36, y + 24, x + dir * 28, y + 40),
        _line(_hairShadeC.withOpacity(0.22), 2.0),
      );
    }
  }

  void _ponytail(Canvas canvas, double volume, double length) {
    final bottom = 240 + 200 * length;
    final path = Path()
      ..moveTo(180 + 34 * volume, 34)
      ..cubicTo(180 + 90 * volume, 40, 180 + 92 * volume, 110, 180 + 74 * volume, 170)
      ..cubicTo(180 + 62 * volume, bottom - 60, 180 + 50 * volume, bottom - 10, 180 + 34 * volume, bottom)
      ..cubicTo(180 + 30 * volume, bottom - 50, 180 + 40 * volume, bottom - 110, 180 + 42 * volume, 160)
      ..cubicTo(180 + 44 * volume, 110, 180 + 30 * volume, 70, 180 + 20 * volume, 44)
      ..close();
    canvas.drawPath(path, _hairPaint(Rect.fromLTRB(180, 30, 180 + 96 * volume, bottom)));
    canvas.drawOval(
      Rect.fromCenter(center: Offset(180 + 40 * volume, 40), width: 26, height: 14),
      _fill(look.clothBase.withOpacity(0.9)),
    );
  }

  void _braid(Canvas canvas, double volume, double length) {
    final startX = 180 + 40 * volume;
    const startY = 70.0;
    final segments = (8 * length).clamp(4, 12).toInt();
    for (var i = 0; i < segments; i++) {
      final t = i / segments;
      final y = startY + t * 300 * length;
      final x = startX + math.sin(t * 3.4) * 12 - t * 6;
      final r = 13.0 - t * 5;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: r * 2.2, height: r * 1.5),
        _fill(i.isEven ? _hairBaseC : _hairLightC.withOpacity(0.92)),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: r * 2.2, height: r * 1.5),
        _line(_hairShadeC.withOpacity(0.35), 1.2),
      );
    }
    canvas.drawCircle(
      Offset(startX + math.sin(3.4) * 12 - 6, startY + 300 * length + 6),
      5,
      _fill(look.clothBase),
    );
  }

  void _bun(Canvas canvas, double volume) {
    canvas.drawCircle(
      Offset(180, 22),
      24 * volume,
      _hairPaint(Rect.fromCircle(center: const Offset(180, 22), radius: 26 * volume)),
    );
    canvas.drawCircle(
      const Offset(180, 22),
      24 * volume,
      _line(_hairShadeC.withOpacity(0.35), 1.4),
    );
    canvas.drawPath(
      Path()
        ..moveTo(180 - 12, 30)
        ..cubicTo(180 - 4, 8, 180 + 10, 8, 180 + 16, 24),
      _line(_hairLightC.withOpacity(0.5), 2.2),
    );
  }

  void _hairShine(Canvas canvas) {
    if (preview) return;
    canvas.save();
    canvas.translate(180, 60);
    canvas.rotate(_sway * 0.9);
    canvas.translate(-180, -60);
    final shine = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5
      ..shader = LinearGradient(
        colors: [
          _hairLightC.withOpacity(0.0),
          _hairLightC.withOpacity(0.55),
          _hairLightC.withOpacity(0.0),
        ],
      ).createShader(const Rect.fromLTWH(130, 30, 100, 60));
    canvas.drawPath(
      Path()
        ..moveTo(148, 58)
        ..cubicTo(160, 36, 196, 32, 212, 50),
      shine,
    );
    canvas.restore();
  }

  void _drawHairFront(Canvas canvas) {
    final hair = look.hair;
    if (hair == null) return;
    final style = hair.style;
    final volume = hair.p('volume', 1.0);
    final bangs = hair.p('bangs', 1).round();

    canvas.save();
    canvas.translate(180, 52);
    canvas.rotate(_sway * 1.15);
    canvas.translate(-180, -52);

    final paint = _hairPaint(const Rect.fromLTRB(120, 16, 240, 150));

    // 刘海主体
    switch (bangs) {
      case 0: // 齐刘海
        final p = Path()
          ..moveTo(180 - 54 * volume, 74)
          ..cubicTo(180 - 54 * volume, 30, 180 - 30 * volume, 14, 180, 14)
          ..cubicTo(180 + 30 * volume, 14, 180 + 54 * volume, 30, 180 + 54 * volume, 74)
          ..cubicTo(180 + 40 * volume, 62, 180 + 20 * volume, 58, 180, 58)
          ..cubicTo(180 - 20 * volume, 58, 180 - 40 * volume, 62, 180 - 54 * volume, 74)
          ..close();
        canvas.drawPath(p, paint);
        // 发梢锯齿
        for (var i = -2; i <= 2; i++) {
          final x = 180 + i * 16.0;
          canvas.drawPath(
            Path()
              ..moveTo(x, 58)
              ..lineTo(x + 4, 66)
              ..lineTo(x + 8, 58),
            _line(_hairShadeC.withOpacity(0.3), 1.6),
          );
        }
        break;
      case 2: // 中分
        final left = Path()
          ..moveTo(180, 16)
          ..cubicTo(180 - 26 * volume, 16, 180 - 54 * volume, 34, 180 - 56 * volume, 76)
          ..cubicTo(180 - 46 * volume, 60, 180 - 30 * volume, 54, 180 - 12 * volume, 66)
          ..cubicTo(180 - 6 * volume, 46, 180 - 4 * volume, 28, 180, 16)
          ..close();
        final right = Path()
          ..moveTo(180, 16)
          ..cubicTo(180 + 26 * volume, 16, 180 + 54 * volume, 34, 180 + 56 * volume, 76)
          ..cubicTo(180 + 46 * volume, 60, 180 + 30 * volume, 54, 180 + 12 * volume, 66)
          ..cubicTo(180 + 6 * volume, 46, 180 + 4 * volume, 28, 180, 16)
          ..close();
        canvas.drawPath(left, paint);
        canvas.drawPath(right, paint);
        break;
      case 3: // 斜刘海
        final p = Path()
          ..moveTo(180 - 54 * volume, 76)
          ..cubicTo(180 - 52 * volume, 30, 180 - 24 * volume, 12, 180 + 6 * volume, 14)
          ..cubicTo(180 + 34 * volume, 16, 180 + 54 * volume, 34, 180 + 52 * volume, 70)
          ..cubicTo(180 + 30 * volume, 40, 180 - 6 * volume, 34, 180 - 54 * volume, 76)
          ..close();
        canvas.drawPath(p, paint);
        break;
      default: // 碎刘海
        final p = Path()
          ..moveTo(180 - 54 * volume, 72)
          ..cubicTo(180 - 54 * volume, 30, 180 - 30 * volume, 14, 180, 14)
          ..cubicTo(180 + 30 * volume, 14, 180 + 54 * volume, 30, 180 + 54 * volume, 72)
          ..cubicTo(180 + 40 * volume, 52, 180 + 26 * volume, 70, 180 + 14 * volume, 50)
          ..cubicTo(180 + 4 * volume, 74, 180 - 10 * volume, 52, 180 - 22 * volume, 72)
          ..cubicTo(180 - 34 * volume, 52, 180 - 44 * volume, 62, 180 - 54 * volume, 72)
          ..close();
        canvas.drawPath(p, paint);
    }

    // 鬓发
    if (style != 'pixie' && style != 'short_messy') {
      _frontLock(canvas, 180 - 50 * volume, 76, -1, paint);
      _frontLock(canvas, 180 + 50 * volume, 76, 1, paint);
    } else {
      _frontLock(canvas, 180 - 48 * volume, 74, -1, paint, short: true);
      _frontLock(canvas, 180 + 48 * volume, 74, 1, paint, short: true);
    }

    if (style == 'hime') {
      _frontLock(canvas, 180 - 44 * volume, 70, -1, paint, blunt: true);
      _frontLock(canvas, 180 + 44 * volume, 70, 1, paint, blunt: true);
    }
    canvas.restore();
  }

  void _frontLock(Canvas canvas, double x, double top, double s, Paint paint,
      {bool short = false, bool blunt = false}) {
    final len = short ? 52.0 : (blunt ? 128.0 : 96.0);
    final path = Path()..moveTo(x, top);
    if (blunt) {
      path
        ..cubicTo(x + s * 10, top + 30, x + s * 12, top + 90, x + s * 10, top + len)
        ..lineTo(x - s * 8, top + len)
        ..cubicTo(x - s * 10, top + 80, x - s * 8, top + 30, x, top)
        ..close();
    } else {
      path
        ..cubicTo(x + s * 12, top + 26, x + s * 14, top + 62, x + s * 2, top + len)
        ..cubicTo(x - s * 8, top + len - 10, x - s * 12, top + 50, x, top)
        ..close();
    }
    canvas.drawPath(path, paint);
    canvas.drawPath(path, _line(_hairShadeC.withOpacity(0.18), 1.0));
  }
}
