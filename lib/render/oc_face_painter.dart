part of 'oc_painter.dart';

/// 头部、耳朵与五官。
extension _OcFacePainting on OcPainter {
  void _drawHead(Canvas canvas) {
    final face = look.face;
    final style = face?.style ?? 'oval';
    final w = 40.0 * (face?.p('width', 1.0) ?? 1.0);
    final top = 34.0 + (face?.p('height', 0.0) ?? 0.0) * 8;
    final chinY = 146.0 + (face?.p('chin', 0.0) ?? 0.0) * 8;
    final cheek = face?.p('cheek', 0.0) ?? 0.0;

    final path = Path();
    switch (style) {
      case 'round':
        path
          ..moveTo(180 - w, 80)
          ..cubicTo(180 - w - 2, 46, 180 - w * 0.55, top - 3, 180, top - 3)
          ..cubicTo(180 + w * 0.55, top - 3, 180 + w + 2, 46, 180 + w, 80)
          ..cubicTo(180 + w + 2, 112, 180 + w * 0.62, chinY - 2, 180, chinY + 4)
          ..cubicTo(180 - w * 0.62, chinY - 2, 180 - w - 2, 112, 180 - w, 80)
          ..close();
        break;
      case 'sharp':
        path
          ..moveTo(180 - w, 82)
          ..cubicTo(180 - w + 1, 46, 180 - w * 0.56, top, 180, top)
          ..cubicTo(180 + w * 0.56, top, 180 + w - 1, 46, 180 + w, 82)
          ..cubicTo(180 + w - 4, 108, 180 + w * 0.4, chinY - 6, 180, chinY + 6)
          ..cubicTo(180 - w * 0.4, chinY - 6, 180 - w + 4, 108, 180 - w, 82)
          ..close();
        break;
      case 'soft':
        path
          ..moveTo(180 - w, 78)
          ..cubicTo(180 - w - 1, 44, 180 - w * 0.52, top - 2, 180, top - 2)
          ..cubicTo(180 + w * 0.52, top - 2, 180 + w + 1, 44, 180 + w, 78)
          ..cubicTo(180 + w, 116, 180 + w * 0.72, chinY - 4, 180, chinY + 2)
          ..cubicTo(180 - w * 0.72, chinY - 4, 180 - w, 116, 180 - w, 78)
          ..close();
        break;
      default: // oval
        path
          ..moveTo(180 - w, 78)
          ..cubicTo(180 - w, 45, 180 - w * 0.56, top, 180, top)
          ..cubicTo(180 + w * 0.56, top, 180 + w, 45, 180 + w, 78)
          ..cubicTo(180 + w, 112, 180 + w * 0.58, chinY - 2, 180, chinY)
          ..cubicTo(180 - w * 0.58, chinY - 2, 180 - w, 112, 180 - w, 78)
          ..close();
    }

    final rect = Rect.fromLTRB(180 - w, top, 180 + w, chinY);
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 0.95,
          colors: [look.skinLight, look.skinBase, look.skinShade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(rect),
    );
    // 颧骨柔光
    if (cheek > 0) {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(180, 118), width: w * 1.1, height: 26),
        _fill(look.skinLight.withOpacity(0.18 * cheek)),
      );
    }
    // 下颌阴影
    canvas.drawPath(
      Path()
        ..moveTo(180 - w * 0.6, chinY - 16)
        ..cubicTo(180 - w * 0.3, chinY - 2, 180 + w * 0.3, chinY - 2, 180 + w * 0.6, chinY - 16)
        ..cubicTo(180 + w * 0.24, chinY + 2, 180 - w * 0.24, chinY + 2, 180 - w * 0.6, chinY - 16)
        ..close(),
      _fill(look.skinShade.withOpacity(0.16)),
    );
    // 发际线阴影
    canvas.drawPath(
      Path()
        ..moveTo(180 - w * 0.92, 66)
        ..cubicTo(180 - w * 0.5, 46, 180 + w * 0.5, 46, 180 + w * 0.92, 66)
        ..cubicTo(180 + w * 0.4, 54, 180 - w * 0.4, 54, 180 - w * 0.92, 66)
        ..close(),
      _fill(look.skinShade.withOpacity(0.10)),
    );
  }

  void _drawEars(Canvas canvas) {
    final ears = look.ears;
    final style = ears?.style ?? 'human';
    final base = ears?.base ?? look.skinBase;
    final shade = ears?.shade ?? look.skinShade;
    final pink = ears?.light ?? const Color(0xFFE9A9A2);

    for (final s in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(180 + s * 39, 92);
      canvas.scale(s, 1);

      switch (style) {
        case 'elf':
          final p = Path()
            ..moveTo(0, -12)
            ..cubicTo(16, -18, 24, -26, 26, -34)
            ..cubicTo(16, -20, 8, -6, 2, 12)
            ..cubicTo(-2, 6, -2, -4, 0, -12)
            ..close();
          canvas.drawPath(p, _fill(base));
          canvas.drawPath(
            Path()
              ..moveTo(4, -12)
              ..cubicTo(12, -18, 18, -24, 20, -28),
            _line(shade.withOpacity(0.5), 1.4),
          );
          break;
        case 'cat':
          final p = Path()
            ..moveTo(-2, -4)
            ..cubicTo(8, -12, 16, -34, 14, -46)
            ..cubicTo(4, -36, -4, -22, -6, -8)
            ..close();
          canvas.drawPath(p, _fill(base));
          canvas.drawPath(
            Path()
              ..moveTo(2, -12)
              ..cubicTo(8, -22, 11, -32, 12, -38),
            _line(pink.withOpacity(0.75), 3.4),
          );
          break;
        case 'bunny':
          final p = Path()
            ..moveTo(-1, -2)
            ..cubicTo(6, -16, 12, -46, 8, -62)
            ..cubicTo(-2, -48, -8, -24, -7, -4)
            ..close();
          canvas.drawPath(p, _fill(base));
          canvas.drawPath(
            Path()
              ..moveTo(1, -14)
              ..cubicTo(6, -28, 8, -44, 7, -52),
            _line(pink.withOpacity(0.7), 3.0),
          );
          break;
        default:
          canvas.drawPath(
            Path()
              ..moveTo(-2, -14)
              ..cubicTo(10, -16, 14, -6, 12, 4)
              ..cubicTo(10, 14, 2, 18, -2, 12)
              ..close(),
            _grad([base, look.skinBase, shade],
                const Rect.fromLTWH(-4, -16, 20, 36), angle: 100),
          );
          canvas.drawPath(
            Path()
              ..moveTo(2, -8)
              ..cubicTo(8, -6, 8, 4, 3, 9),
            _line(shade.withOpacity(0.42), 1.4),
          );
      }
      canvas.restore();
    }
  }

  void _drawFace(Canvas canvas) {
    _drawBrows(canvas);
    _drawEyes(canvas);
    _drawNose(canvas);
    _drawMouth(canvas);
    _drawBlush(canvas);
  }

  void _drawBrows(Canvas canvas) {
    final eyes = look.eyes;
    final style = eyes?.style ?? 'round';
    final color = look.hairShade.withOpacity(0.82);
    final lift = style == 'sharp' ? -2.0 : (style == 'droopy' ? 1.5 : 0.0);
    final thick = style == 'sharp' ? 3.4 : 4.2;

    for (final s in [-1.0, 1.0]) {
      final path = Path();
      if (s < 0) {
        path
          ..moveTo(180 - 33, 76 + lift)
          ..cubicTo(180 - 26, 70 + lift, 180 - 16, 70 + lift, 180 - 8, 75 + lift);
      } else {
        path
          ..moveTo(180 + 33, 76 + lift)
          ..cubicTo(180 + 26, 70 + lift, 180 + 16, 70 + lift, 180 + 8, 75 + lift);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = thick
          ..color = color
          ..isAntiAlias = true,
      );
    }
  }

  void _drawEyes(Canvas canvas) {
    final eyes = look.eyes;
    final style = eyes?.style ?? 'round';
    final blink = pose.blink;
    final open = (1 - blink).clamp(0.0, 1.0);

    for (final s in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(180 + s * 19, 97);
      canvas.scale(s, 1);
      canvas.scale(1, open <= 0.05 ? 0.05 : open);

      final shape = _eyeShape(style);
      final eyeRect = Rect.fromLTWH(-17, -16, 34, 32);

      // 眼白
      canvas.drawPath(
        shape,
        Paint()
          ..isAntiAlias = true
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFF3E9E6)],
          ).createShader(eyeRect),
      );

      // 虹膜
      canvas.save();
      canvas.clipPath(shape);
      final irisRect = Rect.fromCenter(
        center: const Offset(0, 1.5),
        width: 23 * (eyes?.p('iris', 1.0) ?? 1.0),
        height: 26,
      );
      canvas.drawOval(
        irisRect,
        Paint()
          ..isAntiAlias = true
          ..shader = RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 0.85,
            colors: [look.eyeLight, look.eyeBase, look.eyeShade, look.eyeShade],
            stops: const [0.0, 0.42, 0.86, 1.0],
          ).createShader(irisRect),
      );
      // 瞳
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 2), width: 10, height: 14),
        _fill(look.eyeShade.withOpacity(0.92)),
      );
      // 下缘反光
      canvas.drawArc(
        Rect.fromCenter(center: const Offset(0, 3), width: 21, height: 22),
        0.35,
        2.44,
        false,
        _line(look.eyeLight.withOpacity(0.62), 2.4),
      );
      // 高光
      canvas.drawCircle(
        const Offset(-5.5, -6.5),
        4.2,
        _fill(Colors.white.withOpacity(0.95)),
      );
      canvas.drawCircle(
        const Offset(5.0, 7.0),
        1.9,
        _fill(Colors.white.withOpacity(0.7)),
      );
      if (style == 'star') {
        _drawSparkle(canvas, const Offset(4.5, -7), 3.4, Colors.white);
      }
      canvas.restore();

      // 上眼线
      canvas.drawPath(_eyeLid(style), _line(const Color(0xFF2A1D1A), style == 'sharp' ? 3.0 : 3.6));
      // 眼尾小勾
      canvas.drawPath(
        Path()
          ..moveTo(15, -6)
          ..cubicTo(18, -9, 20, -10, 21, -9),
        _line(const Color(0xFF2A1D1A), 2.2),
      );
      // 下眼线
      canvas.drawPath(
        Path()
          ..moveTo(-10, 14)
          ..cubicTo(-3, 17, 8, 16, 14, 11),
        _line(look.skinShade.withOpacity(0.55), 1.4),
      );
      // 卧蚕
      canvas.drawPath(
        Path()
          ..moveTo(-10, 19)
          ..cubicTo(-2, 23, 8, 22, 13, 18),
        _line(look.skinLight.withOpacity(0.9), 2.6),
      );
      canvas.restore();
    }
  }

  void _drawSparkle(Canvas canvas, Offset center, double r, Color color) {
    final p = Path()
      ..moveTo(center.dx, center.dy - r)
      ..cubicTo(center.dx + r * 0.22, center.dy - r * 0.22, center.dx + r * 0.22, center.dy - r * 0.22, center.dx + r, center.dy)
      ..cubicTo(center.dx + r * 0.22, center.dy + r * 0.22, center.dx + r * 0.22, center.dy + r * 0.22, center.dx, center.dy + r)
      ..cubicTo(center.dx - r * 0.22, center.dy + r * 0.22, center.dx - r * 0.22, center.dy + r * 0.22, center.dx - r, center.dy)
      ..cubicTo(center.dx - r * 0.22, center.dy - r * 0.22, center.dx - r * 0.22, center.dy - r * 0.22, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(p, _fill(color));
  }

  Path _eyeShape(String style) {
    final p = Path();
    switch (style) {
      case 'almond':
        p
          ..moveTo(-16, 2)
          ..cubicTo(-13, -13, 4, -17, 15, -8)
          ..cubicTo(18, -4, 17, 8, 10, 13)
          ..cubicTo(0, 19, -11, 12, -16, 2)
          ..close();
        break;
      case 'cat':
        p
          ..moveTo(-16, 5)
          ..cubicTo(-12, -10, 4, -17, 16, -11)
          ..cubicTo(19, -8, 18, 8, 9, 13)
          ..cubicTo(-1, 18, -12, 13, -16, 5)
          ..close();
        break;
      case 'droopy':
        p
          ..moveTo(-17, -2)
          ..cubicTo(-13, -14, 2, -15, 12, -8)
          ..cubicTo(17, -4, 16, 8, 8, 13)
          ..cubicTo(-2, 18, -13, 11, -17, -2)
          ..close();
        break;
      case 'sharp':
        p
          ..moveTo(-17, 3)
          ..cubicTo(-14, -9, 0, -14, 16, -7)
          ..cubicTo(18, -2, 16, 6, 10, 10)
          ..cubicTo(0, 15, -13, 11, -17, 3)
          ..close();
        break;
      case 'sleepy':
        p
          ..moveTo(-16, 3)
          ..cubicTo(-12, -6, 4, -9, 16, -5)
          ..cubicTo(18, -2, 17, 8, 9, 12)
          ..cubicTo(-1, 17, -12, 11, -16, 3)
          ..close();
        break;
      case 'gentle':
        p
          ..moveTo(-16, 1)
          ..cubicTo(-13, -12, 3, -16, 14, -9)
          ..cubicTo(18, -3, 16, 8, 9, 13)
          ..cubicTo(-1, 18, -12, 11, -16, 1)
          ..close();
        break;
      case 'star':
        p
          ..moveTo(-16, 0)
          ..cubicTo(-14, -14, 3, -18, 15, -9)
          ..cubicTo(18, -3, 17, 9, 9, 14)
          ..cubicTo(-1, 19, -12, 11, -16, 0)
          ..close();
        break;
      default: // round
        p
          ..moveTo(-16, 0)
          ..cubicTo(-16, -14, -4, -18, 6, -16)
          ..cubicTo(16, -14, 19, -4, 17, 4)
          ..cubicTo(14, 13, 2, 17, -6, 14)
          ..cubicTo(-13, 11, -16, 6, -16, 0)
          ..close();
    }
    return p;
  }

  Path _eyeLid(String style) {
    switch (style) {
      case 'cat':
        return Path()
          ..moveTo(-17, 4)
          ..cubicTo(-13, -12, 5, -19, 17, -12);
      case 'droopy':
        return Path()
          ..moveTo(-17, -2)
          ..cubicTo(-12, -15, 4, -16, 14, -8);
      case 'sharp':
        return Path()
          ..moveTo(-17, 3)
          ..cubicTo(-13, -10, 2, -15, 17, -7);
      case 'sleepy':
        return Path()
          ..moveTo(-17, 3)
          ..cubicTo(-12, -7, 5, -11, 17, -6);
      default:
        return Path()
          ..moveTo(-17, 1)
          ..cubicTo(-14, -14, 4, -19, 17, -9);
    }
  }

  void _drawNose(Canvas canvas) {
    canvas.drawPath(
      Path()
        ..moveTo(180 + 2, 108)
        ..cubicTo(180 + 4, 112, 180 + 1, 114, 180 - 2, 113),
      _line(look.skinShade.withOpacity(0.55), 1.8),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(180, 112), width: 5, height: 2.4),
      _fill(Colors.white.withOpacity(0.35)),
    );
  }

  void _drawMouth(Canvas canvas) {
    final mouth = look.mouth;
    final style = mouth?.style ?? 'smile';
    final lip = mouth?.base ?? const Color(0xFFC97F72);
    final dark = mouth?.shade ?? const Color(0xFF9E5B52);
    const y = 126.0;

    switch (style) {
      case 'open':
        final p = Path()
          ..moveTo(180 - 9, y - 1)
          ..cubicTo(180 - 6, y + 9, 180 + 6, y + 9, 180 + 9, y - 1)
          ..cubicTo(180 + 4, y + 2, 180 - 4, y + 2, 180 - 9, y - 1)
          ..close();
        canvas.drawPath(p, _fill(dark));
        canvas.drawPath(
          Path()
            ..moveTo(180 - 5, y + 4)
            ..cubicTo(180 - 2, y + 7, 180 + 2, y + 7, 180 + 5, y + 4),
          _fill(lip.withOpacity(0.9)),
        );
        break;
      case 'pout':
        canvas.drawPath(
          Path()
            ..moveTo(180 - 7, y)
            ..cubicTo(180 - 3, y + 5, 180 + 3, y + 5, 180 + 7, y)
            ..cubicTo(180 + 3, y + 2, 180 - 3, y + 2, 180 - 7, y)
            ..close(),
          _fill(lip),
        );
        canvas.drawPath(
          Path()
            ..moveTo(180 - 7, y)
            ..cubicTo(180 - 3, y + 5, 180 + 3, y + 5, 180 + 7, y),
          _line(dark.withOpacity(0.6), 1.6),
        );
        break;
      case 'neutral':
        canvas.drawPath(
          Path()
            ..moveTo(180 - 7, y + 1)
            ..cubicTo(180 - 3, y + 2.5, 180 + 3, y + 2.5, 180 + 7, y + 1),
          _line(lip, 2.4),
        );
        break;
      case 'cat':
        canvas.drawPath(
          Path()
            ..moveTo(180 - 9, y - 1)
            ..cubicTo(180 - 6, y + 5, 180 - 2, y + 5, 180, y + 1)
            ..cubicTo(180 + 2, y + 5, 180 + 6, y + 5, 180 + 9, y - 1),
          _line(lip, 2.2),
        );
        break;
      case 'soft':
        canvas.drawPath(
          Path()
            ..moveTo(180 - 6, y + 1)
            ..cubicTo(180 - 2, y + 4, 180 + 2, y + 4, 180 + 6, y + 1),
          _line(lip, 2.2),
        );
        canvas.drawPath(
          Path()
            ..moveTo(180 - 3, y + 4)
            ..cubicTo(180 - 1, y + 5.5, 180 + 1, y + 5.5, 180 + 3, y + 4),
          _line(lip.withOpacity(0.4), 1.2),
        );
        break;
      default: // smile
        canvas.drawPath(
          Path()
            ..moveTo(180 - 8, y)
            ..cubicTo(180 - 4, y + 6, 180 + 4, y + 6, 180 + 8, y),
          _line(lip, 2.6),
        );
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(180, y + 2.6), width: 8, height: 2.4),
          _fill(Colors.white.withOpacity(0.42)),
        );
    }
  }

  void _drawBlush(Canvas canvas) {
    final eyes = look.eyes;
    final strength = eyes?.p('blush', 0.7) ?? 0.7;
    if (strength <= 0.01) return;
    for (final s in [-1.0, 1.0]) {
      final rect = Rect.fromCenter(
        center: Offset(180 + s * 26, 116),
        width: 26,
        height: 13,
      );
      canvas.drawOval(
        rect,
        Paint()
          ..isAntiAlias = true
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFE98B7E).withOpacity(0.42 * strength),
              const Color(0xFFE98B7E).withOpacity(0.0),
            ],
            stops: const [0.1, 1.0],
          ).createShader(rect),
      );
      // 三点腮红纹
      for (var i = 0; i < 3; i++) {
        canvas.drawPath(
          Path()
            ..moveTo(180 + s * (22 + i * 4), 113)
            ..lineTo(180 + s * (20 + i * 4), 119),
          _line(const Color(0xFFD9705F).withOpacity(0.30 * strength), 1.5),
        );
      }
    }
  }
}
