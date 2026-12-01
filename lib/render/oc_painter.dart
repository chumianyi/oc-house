import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'oc_look.dart';

part 'oc_face_painter.dart';
part 'oc_hair_painter.dart';

/// 2D 骨骼角色渲染器。
///
/// 设计坐标系 360 × 600，所有部件以 `OcRig` 的骨骼关键点为锚，
/// 逐级套用 canvas 变换 —— 这是一套真正的层级骨骼，而不是贴图位移。
class OcPainter extends CustomPainter {
  OcPainter({
    required this.look,
    this.pose = OcPose.rest,
    this.preview = false,
    this.simpleMode = false,
    this.showShadow = true,
  });

  final OcLook look;
  final OcPose pose;

  /// 缩略图模式：关闭外发光与部分细节以提升列表滚动性能。
  final bool preview;

  /// 骨骼资源缺失时的降级渲染。
  final bool simpleMode;

  final bool showShadow;

  static const double designWidth = OcRig.width;
  static const double designHeight = OcRig.height;

  double _t = 0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final scale = math.min(size.width / designWidth, size.height / designHeight);
    final dx = (size.width - designWidth * scale) / 2;
    final dy = (size.height - designHeight * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);
    canvas.clipRect(const Rect.fromLTWH(-2, -2, designWidth + 4, designHeight + 4));

    if (showShadow && !preview) {
      _drawGroundShadow(canvas);
    }

    canvas.translate(0, pose.offsetY);

    if (simpleMode) {
      _drawSimple(canvas);
      canvas.restore();
      return;
    }

    // ---- 髋部（根骨骼） ----
    _bone(canvas, OcRig.hips, pose.hips, () {
      _drawLegs(canvas);
      // ---- 胸腔 ----
      _bone(canvas, OcRig.chest, pose.chest, () {
        _drawTorso(canvas);
        _drawArms(canvas);
        // ---- 颈 → 头 ----
        _bone(canvas, OcRig.neck, pose.neck, () {
          _bone(canvas, OcRig.head, pose.head, () {
            _drawHairBack(canvas);
            _drawHead(canvas);
            _drawEars(canvas);
            _drawFace(canvas);
            _drawHairFront(canvas);
          });
        });
      });
    });

    canvas.restore();
  }

  // ───────────────────────── 通用工具 ─────────────────────────

  /// 以 pivot 为轴心施加旋转的骨骼分组。
  void _bone(Canvas c, Offset pivot, double angle, VoidCallback body) {
    if (angle.abs() < 0.0001) {
      body();
      return;
    }
    c.save();
    c.translate(pivot.dx, pivot.dy);
    c.rotate(angle);
    c.translate(-pivot.dx, -pivot.dy);
    body();
    c.restore();
  }

  Paint _fill(Color color) => Paint()
    ..style = PaintingStyle.fill
    ..color = color
    ..isAntiAlias = true;

  Paint _grad(List<Color> colors, Rect rect,
      {double angle = 90, List<double>? stops}) {
    final rad = angle * math.pi / 180;
    final begin = Alignment(math.cos(rad), math.sin(rad));
    return Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..shader = LinearGradient(
        begin: begin,
        end: Alignment(-begin.x, -begin.y),
        colors: colors,
        stops: stops,
      ).createShader(rect);
  }

  Paint _radial(List<Color> colors, Rect rect, {Alignment center = Alignment.center, List<double>? stops}) {
    return Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..shader = RadialGradient(colors: colors, center: center, stops: stops, radius: 0.75)
          .createShader(rect);
  }

  Paint _line(Color color, double width, {StrokeCap cap = StrokeCap.round}) => Paint()
    ..style = PaintingStyle.stroke
    ..color = color
    ..strokeWidth = width
    ..strokeCap = cap
    ..isAntiAlias = true;

  /// 由上到下、由亮到暗的布料渐变。
  Paint _clothPaint(Color base, Color light, Color shade, Rect rect) {
    return _grad(
      [light, base, shade],
      rect,
      angle: 92,
      stops: const [0.0, 0.55, 1.0],
    );
  }

  void _drawGroundShadow(Canvas canvas) {
    final rect = Rect.fromCenter(center: const Offset(180, 528), width: 170, height: 26);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0x33000000), const Color(0x00000000)],
          stops: const [0.2, 1.0],
        ).createShader(rect),
    );
  }

  /// 降级渲染：骨骼缺失时用最简洁的几何体保证“能看见人”。
  void _drawSimple(Canvas canvas) {
    final skin = look.skinBase;
    final cloth = look.clothBase;
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(146, 140, 68, 40), const Radius.circular(16)),
      _fill(skin),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(126, 176, 108, 140), const Radius.circular(34)),
      _fill(cloth),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(150, 300, 26, 190), const Radius.circular(13)),
      _fill(look.bottomBase),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(184, 300, 26, 190), const Radius.circular(13)),
      _fill(look.bottomBase),
    );
    canvas.drawCircle(const Offset(180, 96), 46, _fill(skin));
    _drawSimpleFace(canvas);
  }

  void _drawSimpleFace(Canvas canvas) {
    final eye = look.eyeBase;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(163, 94), width: 12, height: 8),
      _fill(eye),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(197, 94), width: 12, height: 8),
      _fill(eye),
    );
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(180, 116), width: 18, height: 10),
      0.1,
      2.9,
      false,
      _line(const Color(0xFF8D5C4C), 2.4),
    );
  }

  // ───────────────────────── 腿与鞋 ─────────────────────────

  void _drawLegs(Canvas canvas) {
    final body = look.body;
    final legScale = body?.p('legLength', 1.0) ?? 1.0;
    final thickness = body?.p('legWidth', 1.0) ?? 1.0;

    for (final side in [0, 1]) {
      final s = side == 0 ? -1.0 : 1.0;
      final hip = side == 0 ? OcRig.hipL : OcRig.hipR;
      final thighAngle = side == 0 ? pose.thighL : pose.thighR;
      final shinAngle = side == 0 ? pose.shinL : pose.shinR;

      canvas.save();
      canvas.translate(hip.dx, hip.dy);
      canvas.rotate(thighAngle);

      final thighLen = 100 * legScale;
      final thighPath = _taper(thighLen, 18.5 * thickness, 13.5 * thickness, bulge: 1.08);
      final thighRect = Rect.fromLTWH(-20, 0, 40, thighLen);
      canvas.drawPath(
        thighPath,
        _grad(
          [look.skinLight, look.skinBase, look.skinShade],
          thighRect,
          angle: 88,
          stops: const [0.0, 0.45, 1.0],
        ),
      );

      canvas.translate(0, thighLen);
      canvas.rotate(shinAngle);
      final shinLen = 108 * legScale;
      final shinPath = _taper(shinLen, 12.5 * thickness, 8.2 * thickness, bulge: 1.02);
      canvas.drawPath(
        shinPath,
        _grad(
          [look.skinLight, look.skinBase, look.skinShade],
          Rect.fromLTWH(-14, 0, 28, shinLen),
          angle: 92,
        ),
      );

      _drawShoe(canvas, s, shinLen);
      canvas.restore();
    }
  }

  /// 以脚踝为原点绘制鞋子（向下为 +Y）。
  void _drawShoe(Canvas canvas, double s, double shinLen) {
    final shoe = look.shoes;
    final style = shoe?.style ?? 'mary';
    final base = look.shoeBase;
    final light = look.shoeLight;
    final shade = look.shoeShade;
    final rect = Rect.fromLTWH(-16, shinLen - 2, 44, 38);

    final paint = _grad([light, base, shade], rect, angle: 95, stops: const [0.0, 0.5, 1.0]);
    final dark = _line(shade.withOpacity(0.55), 1.4);

    switch (style) {
      case 'boots':
        final path = Path()
          ..moveTo(-11, shinLen - 40)
          ..lineTo(11, shinLen - 40)
          ..lineTo(13, shinLen + 2)
          ..cubicTo(24, shinLen + 4, 30, shinLen + 12, 29, shinLen + 20)
          ..cubicTo(28, shinLen + 27, 20, shinLen + 29, 6, shinLen + 29)
          ..lineTo(-10, shinLen + 29)
          ..cubicTo(-14, shinLen + 26, -13, shinLen + 8, -11, shinLen - 40)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, dark);
        canvas.drawLine(Offset(-11, shinLen - 36), Offset(11, shinLen - 36), _line(shade.withOpacity(0.7), 2.4));
        break;
      case 'sneakers':
        final path = Path()
          ..moveTo(-10, shinLen - 6)
          ..lineTo(10, shinLen - 6)
          ..cubicTo(22, shinLen, 30, shinLen + 10, 28, shinLen + 20)
          ..cubicTo(27, shinLen + 27, 18, shinLen + 28, 4, shinLen + 28)
          ..lineTo(-10, shinLen + 28)
          ..cubicTo(-14, shinLen + 22, -13, shinLen + 4, -10, shinLen - 6)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, dark);
        canvas.drawPath(
          Path()
            ..moveTo(-10, shinLen + 20)
            ..cubicTo(0, shinLen + 24, 18, shinLen + 24, 28, shinLen + 19),
          _line(Colors.white.withOpacity(0.85), 4.2),
        );
        break;
      case 'mary':
        final path = Path()
          ..moveTo(-9, shinLen - 2)
          ..lineTo(9, shinLen - 2)
          ..cubicTo(20, shinLen + 3, 25, shinLen + 12, 24, shinLen + 19)
          ..cubicTo(23, shinLen + 26, 14, shinLen + 27, 2, shinLen + 27)
          ..lineTo(-9, shinLen + 27)
          ..cubicTo(-13, shinLen + 21, -12, shinLen + 4, -9, shinLen - 2)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, dark);
        canvas.drawLine(Offset(-8, shinLen - 1), Offset(8, shinLen - 1), _line(light, 2.6));
        break;
      case 'loafers':
        final path = Path()
          ..moveTo(-9, shinLen + 2)
          ..lineTo(9, shinLen + 2)
          ..cubicTo(21, shinLen + 6, 27, shinLen + 14, 25, shinLen + 22)
          ..cubicTo(24, shinLen + 27, 15, shinLen + 28, 2, shinLen + 28)
          ..lineTo(-9, shinLen + 28)
          ..cubicTo(-13, shinLen + 22, -12, shinLen + 8, -9, shinLen + 2)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, dark);
        canvas.drawPath(
          Path()
            ..moveTo(-2, shinLen + 8)
            ..quadraticBezierTo(2, shinLen + 4, 7, shinLen + 9),
          _line(shade.withOpacity(0.6), 2),
        );
        break;
      default: // sandals
        final path = Path()
          ..moveTo(-9, shinLen + 2)
          ..lineTo(9, shinLen + 2)
          ..cubicTo(20, shinLen + 8, 25, shinLen + 16, 23, shinLen + 22)
          ..cubicTo(22, shinLen + 26, 14, shinLen + 27, 2, shinLen + 27)
          ..lineTo(-9, shinLen + 27)
          ..cubicTo(-13, shinLen + 22, -12, shinLen + 9, -9, shinLen + 2)
          ..close();
        canvas.drawPath(path, _grad([light, base, shade], rect, angle: 95));
        canvas.drawPath(path, dark);
        canvas.drawLine(Offset(-9, shinLen + 9), Offset(9, shinLen + 7), _line(base, 3.2));
    }
  }

  /// 锥形肢体路径（顶部平、底部圆）。
  Path _taper(double len, double rTop, double rBot, {double bulge = 1.0}) {
    final p = Path()
      ..moveTo(-rTop, 0)
      ..cubicTo(-rTop * bulge, len * 0.36, -rBot * 1.05, len * 0.74, -rBot, len)
      ..cubicTo(-rBot * 0.92, len + rBot * 1.15, rBot * 0.92, len + rBot * 1.15, rBot, len)
      ..cubicTo(rBot * 1.05, len * 0.74, rTop * bulge, len * 0.36, rTop, 0)
      ..close();
    return p;
  }

  // ───────────────────────── 躯干与服装 ─────────────────────────

  void _drawTorso(Canvas canvas) {
    final body = look.body;
    final shoulder = 52.0 * (body?.p('shoulder', 1.0) ?? 1.0);
    final hipW = 40.0 * (body?.p('hip', 1.0) ?? 1.0);

    // 脖子
    final neckRect = const Rect.fromLTWH(164, 128, 32, 44);
    canvas.drawPath(
      Path()
        ..moveTo(166, 126)
        ..lineTo(194, 126)
        ..cubicTo(195, 146, 194, 158, 196, 168)
        ..lineTo(164, 168)
        ..cubicTo(166, 158, 165, 146, 166, 126)
        ..close(),
      _grad([look.skinLight, look.skinBase, look.skinShade], neckRect, angle: 90),
    );
    // 下巴投影
    canvas.drawPath(
      Path()
        ..moveTo(163, 148)
        ..cubicTo(172, 162, 188, 162, 197, 148)
        ..cubicTo(193, 166, 167, 166, 163, 148)
        ..close(),
      _fill(look.skinShade.withOpacity(0.45)),
    );

    // 躯干皮肤（被衣服覆盖前的底色，露肤款会用到）
    final skinPath = _torsoPath(shoulder, 32, hipW);
    canvas.drawPath(
      skinPath,
      _grad([look.skinLight, look.skinBase, look.skinShade],
          const Rect.fromLTWH(110, 160, 140, 160), angle: 90),
    );

    if (look.hasOutfit) {
      _drawOutfit(canvas, shoulder, hipW);
    } else {
      _drawBottom(canvas, hipW);
      _drawTop(canvas, shoulder, hipW);
    }
  }

  Path _torsoPath(double shoulderW, double waistW, double hipW) {
    return Path()
      ..moveTo(180 - 18, 158)
      ..cubicTo(180 - 36, 162, 180 - shoulderW + 2, 166, 180 - shoulderW, 186)
      ..cubicTo(180 - shoulderW + 1, 214, 180 - waistW - 3, 238, 180 - waistW, 262)
      ..cubicTo(180 - waistW + 1, 282, 180 - hipW + 2, 288, 180 - hipW, 306)
      ..lineTo(180 + hipW, 306)
      ..cubicTo(180 + hipW - 2, 288, 180 + waistW - 1, 282, 180 + waistW, 262)
      ..cubicTo(180 + waistW + 3, 238, 180 + shoulderW - 1, 214, 180 + shoulderW, 186)
      ..cubicTo(180 + shoulderW - 2, 166, 180 + 36, 162, 180 + 18, 158)
      ..close();
  }

  void _drawBottom(Canvas canvas, double hipW) {
    final bottom = look.bottom;
    if (bottom == null) return;
    final style = bottom.style;
    final base = look.bottomBase;
    final light = look.bottomLight;
    final shade = look.bottomShade;
    final paint = _clothPaint(base, light, shade, const Rect.fromLTWH(130, 250, 100, 220));
    final line = _line(shade.withOpacity(0.5), 1.3);

    switch (style) {
      case 'skirt':
        final path = Path()
          ..moveTo(180 - hipW - 2, 258)
          ..lineTo(180 + hipW + 2, 258)
          ..cubicTo(180 + hipW + 22, 300, 180 + hipW + 30, 330, 180 + hipW + 34, 356)
          ..cubicTo(180 + 30, 372, 180 - 30, 372, 180 - hipW - 34, 356)
          ..cubicTo(180 - hipW - 30, 330, 180 - hipW - 22, 300, 180 - hipW - 2, 258)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        _foldLines(canvas, const [150.0, 180.0, 210.0], 274, 352, shade.withOpacity(0.22));
        _drawLegsSkinUnder(canvas);
        break;
      case 'pleated':
        final path = Path()
          ..moveTo(180 - hipW - 2, 256)
          ..lineTo(180 + hipW + 2, 256)
          ..cubicTo(180 + hipW + 26, 300, 180 + hipW + 32, 330, 180 + hipW + 36, 352)
          ..cubicTo(180 + 30, 366, 180 - 30, 366, 180 - hipW - 36, 352)
          ..cubicTo(180 - hipW - 32, 330, 180 - hipW - 26, 300, 180 - hipW - 2, 256)
          ..close();
        canvas.drawPath(path, paint);
        for (var i = -3; i <= 3; i++) {
          final x0 = 180 + i * (hipW - 4) / 3;
          final x1 = 180 + i * (hipW + 26) / 3;
          canvas.drawPath(
            Path()
              ..moveTo(x0, 262)
              ..lineTo(x1, 352),
            _line(shade.withOpacity(0.28), 2.2),
          );
        }
        canvas.drawPath(path, line);
        _drawLegsSkinUnder(canvas);
        break;
      case 'shorts':
        final path = Path()
          ..moveTo(180 - hipW - 2, 258)
          ..lineTo(180 + hipW + 2, 258)
          ..cubicTo(180 + hipW + 4, 286, 180 + hipW + 2, 306, 180 + hipW, 322)
          ..lineTo(180 + 6, 322)
          ..cubicTo(180 + 4, 310, 180 - 4, 310, 180 - 6, 322)
          ..lineTo(180 - hipW, 322)
          ..cubicTo(180 - hipW - 2, 306, 180 - hipW - 4, 286, 180 - hipW - 2, 258)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        canvas.drawLine(const Offset(180, 262), const Offset(180, 312), _line(shade.withOpacity(0.25), 1.6));
        break;
      case 'wide':
        final path = Path()
          ..moveTo(180 - hipW - 2, 256)
          ..lineTo(180 + hipW + 2, 256)
          ..cubicTo(180 + hipW + 6, 320, 180 + hipW + 12, 400, 180 + hipW + 14, 470)
          ..lineTo(180 + 8, 476)
          ..cubicTo(180 + 4, 400, 180 - 2, 340, 180 - 4, 320)
          ..cubicTo(180 - 6, 340, 180 - 8, 400, 180 - 12, 476)
          ..lineTo(180 - hipW - 14, 470)
          ..cubicTo(180 - hipW - 12, 400, 180 - hipW - 6, 320, 180 - hipW - 2, 256)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        canvas.drawLine(const Offset(180, 264), const Offset(180, 316), _line(shade.withOpacity(0.22), 1.6));
        break;
      default: // pants
        final path = Path()
          ..moveTo(180 - hipW - 2, 256)
          ..lineTo(180 + hipW + 2, 256)
          ..cubicTo(180 + hipW + 6, 330, 180 + hipW + 6, 420, 180 + hipW + 2, 500)
          ..lineTo(180 + 8, 502)
          ..cubicTo(180 + 6, 420, 180 + 4, 350, 180 - 2, 316)
          ..cubicTo(180 - 8, 350, 180 - 10, 420, 180 - 12, 502)
          ..lineTo(180 - hipW - 2, 500)
          ..cubicTo(180 - hipW - 6, 420, 180 - hipW - 6, 330, 180 - hipW - 2, 256)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        canvas.drawLine(const Offset(180, 262), const Offset(180, 314), _line(shade.withOpacity(0.25), 1.6));
        _crease(canvas, const Offset(158, 340), const Offset(166, 470), shade.withOpacity(0.16));
        _crease(canvas, const Offset(200, 340), const Offset(194, 470), shade.withOpacity(0.16));
    }
  }

  void _drawLegsSkinUnder(Canvas canvas) {
    // 裙装下腿部已由 _drawLegs 绘制，这里只补一层柔光，避免重复绘制。
  }

  void _foldLines(Canvas canvas, List<double> xs, double top, double bottom, Color color) {
    for (final x in xs) {
      canvas.drawPath(
        Path()
          ..moveTo(x, top)
          ..quadraticBezierTo(x + (x - 180) * 0.08, (top + bottom) / 2, x + (x - 180) * 0.16, bottom),
        _line(color, 1.6),
      );
    }
  }

  void _crease(Canvas canvas, Offset a, Offset b, Color color) {
    canvas.drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo((a.dx + b.dx) / 2 + 3, (a.dy + b.dy) / 2, b.dx, b.dy),
      _line(color, 1.8),
    );
  }

  void _drawTop(Canvas canvas, double shoulderW, double hipW) {
    final top = look.top;
    if (top == null) {
      // 没有上衣：至少给一件内搭，避免出现裸体。
      _sleeveless(canvas, shoulderW, hipW, const Color(0xFFEFE3D6), const Color(0xFFFFF7ED), const Color(0xFFD8C6B4));
      return;
    }
    final base = look.clothBase;
    final light = look.clothLight;
    final shade = look.clothShade;
    final rect = Rect.fromLTWH(120, 160, 120, 150);
    final paint = _clothPaint(base, light, shade, rect);
    final line = _line(shade.withOpacity(0.45), 1.35);
    final sleeve = top.p('sleeve', 1);

    switch (top.style) {
      case 'shirt':
        final path = Path()
          ..moveTo(180 - 20, 158)
          ..cubicTo(180 - 38, 160, 180 - shoulderW, 164, 180 - shoulderW - 2, 188)
          ..cubicTo(180 - shoulderW - 4, 208, 180 - 46, 214, 180 - 44, 232)
          ..cubicTo(180 - 42, 258, 180 - 38, 280, 180 - 36, 292)
          ..lineTo(180 + 36, 292)
          ..cubicTo(180 + 38, 280, 180 + 42, 258, 180 + 44, 232)
          ..cubicTo(180 + 46, 214, 180 + shoulderW + 4, 208, 180 + shoulderW + 2, 188)
          ..cubicTo(180 + shoulderW, 164, 180 + 38, 160, 180 + 20, 158)
          ..cubicTo(180 + 14, 172, 180 - 14, 172, 180 - 20, 158)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        // 领口与门襟
        canvas.drawPath(
          Path()
            ..moveTo(180 - 19, 159)
            ..lineTo(180 - 30, 186)
            ..lineTo(180, 214)
            ..lineTo(180 + 30, 186)
            ..lineTo(180 + 19, 159)
            ..cubicTo(180 + 14, 174, 180 - 14, 174, 180 - 19, 159),
          _fill(light.withOpacity(0.9)),
        );
        canvas.drawLine(const Offset(180, 214), const Offset(180, 290), _line(shade.withOpacity(0.25), 1.4));
        _drawButtons(canvas, 180, 224, 286, shade.withOpacity(0.55));
        break;
      case 'sweater':
        final path = Path()
          ..moveTo(180 - 22, 156)
          ..cubicTo(180 - 44, 158, 180 - shoulderW - 6, 166, 180 - shoulderW - 6, 192)
          ..cubicTo(180 - shoulderW - 6, 226, 180 - 42, 268, 180 - 40, 300)
          ..cubicTo(180 - 20, 308, 180 + 20, 308, 180 + 40, 300)
          ..cubicTo(180 + 42, 268, 180 + shoulderW + 6, 226, 180 + shoulderW + 6, 192)
          ..cubicTo(180 + shoulderW + 6, 166, 180 + 44, 158, 180 + 22, 156)
          ..cubicTo(180 + 16, 176, 180 - 16, 176, 180 - 22, 156)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        // 罗纹领
        canvas.drawPath(
          Path()
            ..moveTo(180 - 22, 156)
            ..cubicTo(180 - 16, 178, 180 + 16, 178, 180 + 22, 156)
            ..lineTo(180 + 18, 172)
            ..cubicTo(180 + 12, 186, 180 - 12, 186, 180 - 18, 172)
            ..close(),
          _fill(shade.withOpacity(0.55)),
        );
        _foldLines(canvas, const [152.0, 208.0], 200, 292, shade.withOpacity(0.18));
        break;
      case 'blouse':
        final path = Path()
          ..moveTo(180 - 18, 158)
          ..cubicTo(180 - 40, 158, 180 - shoulderW, 164, 180 - shoulderW + 2, 186)
          ..cubicTo(180 - shoulderW + 2, 206, 180 - 48, 212, 180 - 46, 230)
          ..cubicTo(180 - 44, 256, 180 - 40, 276, 180 - 42, 294)
          ..cubicTo(180 - 18, 302, 180 + 18, 302, 180 + 42, 294)
          ..cubicTo(180 + 40, 276, 180 + 44, 256, 180 + 46, 230)
          ..cubicTo(180 + 48, 212, 180 + shoulderW - 2, 206, 180 + shoulderW - 2, 186)
          ..cubicTo(180 + shoulderW, 164, 180 + 40, 158, 180 + 18, 158)
          ..cubicTo(180 + 10, 176, 180 - 10, 176, 180 - 18, 158)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        // 荷叶边领
        final ruffle = Path()..moveTo(180 - 20, 160);
        for (var i = 0; i < 6; i++) {
          final x = 180 - 20 + i * 7.0;
          ruffle.quadraticBezierTo(x + 3.5, 176 + (i.isEven ? 4 : -1), x + 7, 168);
        }
        canvas.drawPath(ruffle, _line(light, 3.2));
        canvas.drawPath(
          Path()
            ..moveTo(180, 210)
            ..cubicTo(172, 224, 176, 240, 186, 246),
          _line(shade.withOpacity(0.3), 1.6),
        );
        break;
      case 'jacket':
        final path = Path()
          ..moveTo(180 - 20, 154)
          ..cubicTo(180 - 42, 156, 180 - shoulderW - 8, 164, 180 - shoulderW - 8, 192)
          ..cubicTo(180 - shoulderW - 8, 230, 180 - 50, 268, 180 - 48, 306)
          ..lineTo(180 - 10, 306)
          ..cubicTo(180 - 14, 280, 180 - 16, 250, 180 - 8, 220)
          ..cubicTo(180 - 16, 200, 180 - 22, 180, 180 - 26, 164)
          ..cubicTo(180 + 26, 164, 180 + 22, 180, 180 + 16, 200)
          ..cubicTo(180 + 8, 250, 180 + 14, 280, 180 + 10, 306)
          ..lineTo(180 + 48, 306)
          ..cubicTo(180 + 50, 268, 180 + shoulderW + 8, 230, 180 + shoulderW + 8, 192)
          ..cubicTo(180 + shoulderW + 8, 164, 180 + 42, 156, 180 + 20, 154)
          ..cubicTo(180 + 12, 172, 180 - 12, 172, 180 - 20, 154)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        // 内搭
        canvas.drawPath(
          Path()
            ..moveTo(180 - 8, 168)
            ..lineTo(180 - 16, 210)
            ..lineTo(180, 300)
            ..lineTo(180 + 16, 210)
            ..lineTo(180 + 8, 168)
            ..close(),
          _fill(light.withOpacity(0.92)),
        );
        _drawButtons(canvas, 160, 220, 292, shade.withOpacity(0.5));
        _drawButtons(canvas, 200, 220, 292, shade.withOpacity(0.5));
        break;
      case 'vest':
        final path = Path()
          ..moveTo(180 - 24, 160)
          ..cubicTo(180 - 40, 164, 180 - shoulderW + 4, 168, 180 - shoulderW + 4, 190)
          ..cubicTo(180 - shoulderW + 2, 226, 180 - 40, 268, 180 - 38, 304)
          ..lineTo(180 - 6, 300)
          ..lineTo(180, 214)
          ..lineTo(180 + 6, 300)
          ..lineTo(180 + 38, 304)
          ..cubicTo(180 + 40, 268, 180 + shoulderW - 2, 226, 180 + shoulderW - 4, 190)
          ..cubicTo(180 + shoulderW - 4, 168, 180 + 40, 164, 180 + 24, 160)
          ..cubicTo(180 + 14, 178, 180 - 14, 178, 180 - 24, 160)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        canvas.drawPath(
          Path()
            ..moveTo(180 - 22, 162)
            ..cubicTo(180 - 12, 180, 180 + 12, 180, 180 + 22, 162),
          _line(light.withOpacity(0.8), 3.0),
        );
        break;
      default: // tee
        final path = Path()
          ..moveTo(180 - 26, 158)
          ..cubicTo(180 - 40, 160, 180 - shoulderW, 166, 180 - shoulderW, 188)
          ..cubicTo(180 - shoulderW, 210, 180 - 48, 216, 180 - 46, 238)
          ..lineTo(180 - 44, 300)
          ..cubicTo(180 - 20, 308, 180 + 20, 308, 180 + 44, 300)
          ..lineTo(180 + 46, 238)
          ..cubicTo(180 + 48, 216, 180 + shoulderW, 210, 180 + shoulderW, 188)
          ..cubicTo(180 + shoulderW, 166, 180 + 40, 160, 180 + 26, 158)
          ..cubicTo(180 + 16, 178, 180 - 16, 178, 180 - 26, 158)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(path, line);
        canvas.drawPath(
          Path()
            ..moveTo(180 - 25, 160)
            ..cubicTo(180 - 14, 182, 180 + 14, 182, 180 + 25, 160),
          _line(shade.withOpacity(0.35), 2.2),
        );
    }

    if (sleeve > 0) _drawSleeves(canvas, shoulderW, base, light, shade, sleeve);
  }

  void _sleeveless(Canvas canvas, double shoulderW, double hipW, Color base, Color light, Color shade) {
    final path = _torsoPath(shoulderW - 4, 34, hipW - 2);
    canvas.drawPath(path, _clothPaint(base, light, shade, const Rect.fromLTWH(120, 160, 120, 150)));
    canvas.drawPath(path, _line(shade.withOpacity(0.4), 1.3));
  }

  void _drawButtons(Canvas canvas, double x, double startY, double endY, Color color) {
    for (var y = startY; y <= endY; y += 26) {
      canvas.drawCircle(Offset(x, y), 2.4, _fill(color));
    }
  }

  /// 袖子随手臂骨骼绘制（在手臂绘制时调用）。
  void _drawSleeves(Canvas canvas, double shoulderW, Color base, Color light, Color shade, double sleeve) {
    for (final side in [0, 1]) {
      final s = side == 0 ? -1.0 : 1.0;
      final shoulder = side == 0 ? OcRig.shoulderL : OcRig.shoulderR;
      final angle = side == 0 ? pose.shoulderL : pose.shoulderR;
      final elbow = side == 0 ? pose.elbowL : pose.elbowR;

      canvas.save();
      canvas.translate(shoulder.dx, shoulder.dy);
      canvas.rotate(angle + (side == 0 ? -0.06 : 0.06));

      if (sleeve >= 0.99) {
        final upper = _taper(94, 17, 12.5, bulge: 1.04);
        canvas.drawPath(upper, _clothPaint(base, light, shade, const Rect.fromLTWH(-20, 0, 40, 94)));
        canvas.drawPath(upper, _line(shade.withOpacity(0.4), 1.2));
        canvas.translate(0, 92);
        canvas.rotate(elbow);
        final fore = _taper(80, 12, 10);
        canvas.drawPath(fore, _clothPaint(base, light, shade, const Rect.fromLTWH(-14, 0, 28, 80)));
        canvas.drawPath(fore, _line(shade.withOpacity(0.35), 1.1));
        // 袖口
        canvas.drawPath(
          Path()
            ..moveTo(-10, 74)
            ..cubicTo(-4, 79, 4, 79, 10, 74)
            ..lineTo(10, 80)
            ..cubicTo(4, 85, -4, 85, -10, 80)
            ..close(),
          _fill(shade.withOpacity(0.5)),
        );
      } else if (sleeve >= 0.5) {
        final upper = _taper(46, 18, 15, bulge: 1.06);
        canvas.drawPath(upper, _clothPaint(base, light, shade, const Rect.fromLTWH(-22, 0, 44, 46)));
        canvas.drawPath(upper, _line(shade.withOpacity(0.4), 1.2));
      } else {
        final cap = Path()
          ..moveTo(-18, -2)
          ..cubicTo(-20, 16, -12, 26, 0, 26)
          ..cubicTo(12, 26, 20, 16, 18, -2)
          ..close();
        canvas.drawPath(cap, _clothPaint(base, light, shade, const Rect.fromLTWH(-20, 0, 40, 28)));
      }
      canvas.restore();
    }
  }

  void _drawArms(Canvas canvas) {
    for (final side in [0, 1]) {
      final shoulder = side == 0 ? OcRig.shoulderL : OcRig.shoulderR;
      final angle = side == 0 ? pose.shoulderL : pose.shoulderR;
      final elbow = side == 0 ? pose.elbowL : pose.elbowR;
      canvas.save();
      canvas.translate(shoulder.dx, shoulder.dy);
      canvas.rotate(angle + (side == 0 ? -0.06 : 0.06));
      final upper = _taper(94, 15.5, 11.5, bulge: 1.04);
      canvas.drawPath(
        upper,
        _grad([look.skinLight, look.skinBase, look.skinShade],
            const Rect.fromLTWH(-18, 0, 36, 94), angle: 94),
      );
      canvas.translate(0, 92);
      canvas.rotate(elbow);
      final fore = _taper(78, 11.2, 8.4);
      canvas.drawPath(
        fore,
        _grad([look.skinLight, look.skinBase, look.skinShade],
            const Rect.fromLTWH(-12, 0, 24, 78), angle: 96),
      );
      // 手
      canvas.drawPath(
        Path()
          ..moveTo(-8, 74)
          ..cubicTo(-10, 86, -6, 96, 0, 96)
          ..cubicTo(6, 96, 10, 86, 8, 74)
          ..close(),
        _fill(look.skinBase),
      );
      canvas.restore();
    }
  }

  void _drawOutfit(Canvas canvas, double shoulderW, double hipW) {
    final outfit = look.outfit!;
    final base = look.clothBase;
    final light = look.clothLight;
    final shade = look.clothShade;
    final style = outfit.style;
    final line = _line(shade.withOpacity(0.45), 1.4);

    switch (style) {
      case 'dress':
        final path = Path()
          ..moveTo(180 - 20, 158)
          ..cubicTo(180 - 38, 160, 180 - shoulderW, 166, 180 - shoulderW, 188)
          ..cubicTo(180 - shoulderW + 2, 216, 180 - 40, 244, 180 - 38, 262)
          ..cubicTo(180 - 56, 320, 180 - 70, 380, 180 - 74, 420)
          ..cubicTo(180 - 30, 436, 180 + 30, 436, 180 + 74, 420)
          ..cubicTo(180 + 70, 380, 180 + 56, 320, 180 + 38, 262)
          ..cubicTo(180 + 40, 244, 180 + shoulderW - 2, 216, 180 + shoulderW, 188)
          ..cubicTo(180 + shoulderW, 166, 180 + 38, 160, 180 + 20, 158)
          ..cubicTo(180 + 14, 174, 180 - 14, 174, 180 - 20, 158)
          ..close();
        canvas.drawPath(path, _clothPaint(base, light, shade, const Rect.fromLTWH(100, 150, 160, 290)));
        canvas.drawPath(path, line);
        // 腰带
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(180 - 40, 252, 80, 14), const Radius.circular(5)),
          _fill(shade.withOpacity(0.65)),
        );
        _foldLines(canvas, const [150.0, 180.0, 210.0], 276, 414, shade.withOpacity(0.2));
        break;
      case 'coat':
        final path = Path()
          ..moveTo(180 - 22, 152)
          ..cubicTo(180 - 44, 154, 180 - shoulderW - 10, 164, 180 - shoulderW - 10, 194)
          ..cubicTo(180 - shoulderW - 10, 250, 180 - 62, 340, 180 - 64, 430)
          ..lineTo(180 - 8, 430)
          ..cubicTo(180 - 14, 350, 180 - 18, 260, 180 - 10, 210)
          ..cubicTo(180 - 18, 190, 180 - 24, 172, 180 - 26, 160)
          ..cubicTo(180 + 26, 160, 180 + 24, 172, 180 + 18, 190)
          ..cubicTo(180 + 10, 260, 180 + 14, 350, 180 + 8, 430)
          ..lineTo(180 + 64, 430)
          ..cubicTo(180 + 62, 340, 180 + shoulderW + 10, 250, 180 + shoulderW + 10, 194)
          ..cubicTo(180 + shoulderW + 10, 164, 180 + 44, 154, 180 + 22, 152)
          ..cubicTo(180 + 12, 170, 180 - 12, 170, 180 - 22, 152)
          ..close();
        canvas.drawPath(path, _clothPaint(base, light, shade, const Rect.fromLTWH(100, 145, 160, 300)));
        canvas.drawPath(path, line);
        canvas.drawPath(
          Path()
            ..moveTo(180 - 10, 168)
            ..lineTo(180 - 20, 230)
            ..lineTo(180, 420)
            ..lineTo(180 + 20, 230)
            ..lineTo(180 + 10, 168)
            ..close(),
          _fill(light.withOpacity(0.55)),
        );
        _drawButtons(canvas, 164, 240, 400, shade.withOpacity(0.5));
        _drawButtons(canvas, 196, 240, 400, shade.withOpacity(0.5));
        break;
      case 'hoodie':
        final path = Path()
          ..moveTo(180 - 24, 152)
          ..cubicTo(180 - 46, 156, 180 - shoulderW - 8, 166, 180 - shoulderW - 8, 196)
          ..cubicTo(180 - shoulderW - 8, 250, 180 - 50, 320, 180 - 48, 372)
          ..cubicTo(180 - 20, 384, 180 + 20, 384, 180 + 48, 372)
          ..cubicTo(180 + 50, 320, 180 + shoulderW + 8, 250, 180 + shoulderW + 8, 196)
          ..cubicTo(180 + shoulderW + 8, 166, 180 + 46, 156, 180 + 24, 152)
          ..cubicTo(180 + 16, 172, 180 - 16, 172, 180 - 24, 152)
          ..close();
        canvas.drawPath(path, _clothPaint(base, light, shade, const Rect.fromLTWH(110, 145, 140, 240)));
        canvas.drawPath(path, line);
        // 帽子
        canvas.drawPath(
          Path()
            ..moveTo(180 - 38, 162)
            ..cubicTo(180 - 44, 196, 180 - 20, 212, 180, 212)
            ..cubicTo(180 + 20, 212, 180 + 44, 196, 180 + 38, 162)
            ..cubicTo(180 + 26, 186, 180 - 26, 186, 180 - 38, 162)
            ..close(),
          _fill(shade.withOpacity(0.55)),
        );
        // 抽绳
        canvas.drawLine(const Offset(172, 200), const Offset(170, 238), _line(light.withOpacity(0.9), 2.2));
        canvas.drawLine(const Offset(188, 200), const Offset(190, 238), _line(light.withOpacity(0.9), 2.2));
        canvas.drawCircle(const Offset(170, 240), 2.6, _fill(light));
        canvas.drawCircle(const Offset(190, 240), 2.6, _fill(light));
        // 口袋
        canvas.drawPath(
          Path()
            ..moveTo(180 - 32, 300)
            ..quadraticBezierTo(180, 320, 180 + 32, 300),
          _line(shade.withOpacity(0.35), 2.0),
        );
        break;
      case 'suit':
        final path = Path()
          ..moveTo(180 - 22, 154)
          ..cubicTo(180 - 42, 156, 180 - shoulderW - 4, 166, 180 - shoulderW - 4, 194)
          ..cubicTo(180 - shoulderW - 4, 240, 180 - 52, 300, 180 - 50, 350)
          ..lineTo(180 - 46, 420)
          ..lineTo(180 - 6, 420)
          ..cubicTo(180 - 12, 340, 180 - 16, 250, 180 - 8, 208)
          ..cubicTo(180 - 16, 190, 180 - 20, 172, 180 - 24, 158)
          ..cubicTo(180 + 24, 158, 180 + 20, 172, 180 + 16, 190)
          ..cubicTo(180 + 8, 250, 180 + 12, 340, 180 + 6, 420)
          ..lineTo(180 + 46, 420)
          ..lineTo(180 + 50, 350)
          ..cubicTo(180 + 52, 300, 180 + shoulderW + 4, 240, 180 + shoulderW + 4, 194)
          ..cubicTo(180 + shoulderW + 4, 166, 180 + 42, 156, 180 + 22, 154)
          ..cubicTo(180 + 12, 172, 180 - 12, 172, 180 - 22, 154)
          ..close();
        canvas.drawPath(path, _clothPaint(base, light, shade, const Rect.fromLTWH(110, 145, 140, 280)));
        canvas.drawPath(path, line);
        canvas.drawPath(
          Path()
            ..moveTo(180 - 6, 170)
            ..lineTo(180 - 14, 210)
            ..lineTo(180, 330)
            ..lineTo(180 + 14, 210)
            ..lineTo(180 + 6, 170)
            ..close(),
          _fill(light.withOpacity(0.9)),
        );
        // 领带
        canvas.drawPath(
          Path()
            ..moveTo(180, 196)
            ..lineTo(180 - 7, 214)
            ..lineTo(180, 262)
            ..lineTo(180 + 7, 214)
            ..close(),
          _fill(shade),
        );
        break;
      case 'robe':
        final path = Path()
          ..moveTo(180 - 18, 156)
          ..cubicTo(180 - 40, 158, 180 - shoulderW - 6, 168, 180 - shoulderW - 6, 200)
          ..cubicTo(180 - shoulderW - 8, 270, 180 - 72, 380, 180 - 78, 470)
          ..cubicTo(180 - 26, 486, 180 + 26, 486, 180 + 78, 470)
          ..cubicTo(180 + 72, 380, 180 + shoulderW + 8, 270, 180 + shoulderW + 6, 200)
          ..cubicTo(180 + shoulderW + 6, 168, 180 + 40, 158, 180 + 18, 156)
          ..cubicTo(180 + 10, 176, 180 - 10, 176, 180 - 18, 156)
          ..close();
        canvas.drawPath(path, _clothPaint(base, light, shade, const Rect.fromLTWH(96, 150, 168, 330)));
        canvas.drawPath(path, line);
        // 交领
        canvas.drawPath(
          Path()
            ..moveTo(180 - 18, 158)
            ..cubicTo(180 - 4, 186, 180 + 24, 196, 180 + 54, 196)
            ..lineTo(180 + 58, 214)
            ..cubicTo(180 + 20, 214, 180 - 10, 200, 180 - 26, 178)
            ..close(),
          _fill(light.withOpacity(0.75)),
        );
        canvas.drawPath(
          Path()
            ..moveTo(180 - 60, 320)
            ..cubicTo(180 - 20, 336, 180 + 20, 336, 180 + 60, 320),
          _line(shade.withOpacity(0.4), 6),
        );
        _foldLines(canvas, const [150.0, 210.0], 340, 462, shade.withOpacity(0.18));
        break;
      default: // overall
        final path = Path()
          ..moveTo(180 - 24, 158)
          ..cubicTo(180 - 44, 162, 180 - shoulderW, 168, 180 - shoulderW, 190)
          ..cubicTo(180 - shoulderW + 2, 230, 180 - 44, 290, 180 - 44, 340)
          ..lineTo(180 - 42, 400)
          ..lineTo(180 - 6, 400)
          ..cubicTo(180 - 10, 340, 180 - 12, 280, 180 - 14, 240)
          ..lineTo(180 + 14, 240)
          ..cubicTo(180 + 12, 280, 180 + 10, 340, 180 + 6, 400)
          ..lineTo(180 + 42, 400)
          ..lineTo(180 + 44, 340)
          ..cubicTo(180 + 44, 290, 180 + shoulderW - 2, 230, 180 + shoulderW, 190)
          ..cubicTo(180 + shoulderW, 168, 180 + 44, 162, 180 + 24, 158)
          ..cubicTo(180 + 16, 176, 180 - 16, 176, 180 - 24, 158)
          ..close();
        canvas.drawPath(path, _clothPaint(base, light, shade, const Rect.fromLTWH(110, 150, 140, 260)));
        canvas.drawPath(path, line);
        // 内搭
        canvas.drawPath(
          Path()
            ..moveTo(180 - 14, 200)
            ..lineTo(180 - 10, 300)
            ..lineTo(180 + 10, 300)
            ..lineTo(180 + 14, 200)
            ..close(),
          _fill(light.withOpacity(0.85)),
        );
        // 背带扣
        canvas.drawCircle(const Offset(180 - 22, 214), 4, _fill(shade));
        canvas.drawCircle(const Offset(180 + 22, 214), 4, _fill(shade));
    }
  }

  @override
  bool shouldRepaint(covariant OcPainter oldDelegate) {
    if (oldDelegate.look != look) return true;
    if (oldDelegate.simpleMode != simpleMode) return true;
    if (oldDelegate.preview != preview) return true;
    return oldDelegate.pose != pose;
  }
}
