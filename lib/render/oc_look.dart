import 'dart:math' as math;
import 'dart:ui';

import '../data/models.dart';
import '../data/pack.dart';

/// 一套完整的 OC 外观快照：分类 → 部件。
class OcLook {
  OcLook(this.parts);

  final Map<PartCategory, OcPart> parts;

  OcPart? operator [](PartCategory c) => parts[c];

  OcPart? get body => parts[PartCategory.body];
  OcPart? get face => parts[PartCategory.face];
  OcPart? get hair => parts[PartCategory.hair];
  OcPart? get eyes => parts[PartCategory.eyes];
  OcPart? get mouth => parts[PartCategory.mouth];
  OcPart? get ears => parts[PartCategory.ears];
  OcPart? get outfit => parts[PartCategory.outfit];
  OcPart? get top => parts[PartCategory.top];
  OcPart? get bottom => parts[PartCategory.bottom];
  OcPart? get shoes => parts[PartCategory.shoes];

  /// 套装存在时覆盖上衣/裤子。
  bool get hasOutfit => outfit != null;

  Color get skinBase => body?.base ?? const Color(0xFFF0D3BE);
  Color get skinLight => body?.light ?? const Color(0xFFFBE8DA);
  Color get skinShade => body?.shade ?? const Color(0xFFD9B49D);

  Color get hairBase => hair?.base ?? const Color(0xFF3E2E2A);
  Color get hairLight => hair?.light ?? const Color(0xFF5C453E);
  Color get hairShade => hair?.shade ?? const Color(0xFF251A17);

  Color get eyeBase => eyes?.base ?? const Color(0xFF5B7C99);
  Color get eyeLight => eyes?.light ?? const Color(0xFF9DC0D8);
  Color get eyeShade => eyes?.shade ?? const Color(0xFF2F4A61);

  Color get clothBase => (outfit ?? top)?.base ?? const Color(0xFF9C5C4B);
  Color get clothLight => (outfit ?? top)?.light ?? const Color(0xFFC77E68);
  Color get clothShade => (outfit ?? top)?.shade ?? const Color(0xFF6E3C31);

  Color get bottomBase => bottom?.base ?? const Color(0xFF4A4458);
  Color get bottomLight => bottom?.light ?? const Color(0xFF6A637C);
  Color get bottomShade => bottom?.shade ?? const Color(0xFF2E2A38);

  Color get shoeBase => shoes?.base ?? const Color(0xFF3B3330);
  Color get shoeLight => shoes?.light ?? const Color(0xFF5C514C);
  Color get shoeShade => shoes?.shade ?? const Color(0xFF231D1B);

  bool sameAs(OcLook other) {
    for (final c in PartCategory.values) {
      if (parts[c]?.id != other.parts[c]?.id) return false;
    }
    return true;
  }

  static OcLook fromSelection(Map<PartCategory, String> selection, ResourcePack pack) {
    final result = <PartCategory, OcPart>{};
    selection.forEach((cat, id) {
      final part = pack.part(cat, id);
      if (part != null) result[cat] = part;
    });
    return OcLook(result);
  }
}

/// 骨骼姿态：每个值都是弧度，0 表示静止姿态。
class OcPose {
  const OcPose({
    this.hips = 0,
    this.chest = 0,
    this.neck = 0,
    this.head = 0,
    this.shoulderL = 0,
    this.shoulderR = 0,
    this.elbowL = 0,
    this.elbowR = 0,
    this.thighL = 0,
    this.thighR = 0,
    this.shinL = 0,
    this.shinR = 0,
    this.hairSway = 0,
    this.hairFlow = 0,
    this.breath = 0,
    this.blink = 0,
    this.squash = 0,
    this.offsetY = 0,
  });

  final double hips;
  final double chest;
  final double neck;
  final double head;
  final double shoulderL;
  final double shoulderR;
  final double elbowL;
  final double elbowR;
  final double thighL;
  final double thighR;
  final double shinL;
  final double shinR;
  final double hairSway;
  final double hairFlow;

  /// -1 ~ 1 的呼吸相位。
  final double breath;

  /// 0 = 睁眼，1 = 闭眼。
  final double blink;
  final double squash;
  final double offsetY;

  static const OcPose rest = OcPose();

  /// 待机：呼吸 + 轻微重心摆动 + 头发滞后摆动 + 眨眼。
  static OcPose idle(double t) {
    final breath = math.sin(t * 1.55);
    final sway = math.sin(t * 0.62);
    final sway2 = math.sin(t * 0.62 - 0.9);
    final blinkPhase = (t + 0.8) % 4.6;
    final blink = blinkPhase < 0.16
        ? math.sin(blinkPhase / 0.16 * math.pi)
        : 0.0;
    return OcPose(
      hips: sway * 0.016,
      chest: -sway * 0.010,
      neck: sway2 * 0.018,
      head: math.sin(t * 0.47 + 0.6) * 0.024 - sway * 0.012,
      shoulderL: 0.035 + breath * 0.012 + sway * 0.012,
      shoulderR: -0.035 + breath * 0.010 - sway * 0.012,
      elbowL: 0.06 + breath * 0.01,
      elbowR: 0.05 + breath * 0.008,
      hairSway: math.sin(t * 0.62 - 1.7) * 0.020,
      hairFlow: breath * 0.012,
      breath: breath,
      blink: blink,
      offsetY: breath * 0.9,
    );
  }

  /// 奔跑循环（跑酷使用）。
  static OcPose run(double t, {double speedFactor = 1}) {
    final phase = t * 10 * speedFactor;
    return OcPose(
      hips: 0.04,
      chest: 0.10,
      neck: -0.05,
      head: -0.04,
      shoulderL: -0.55 + math.sin(phase) * 0.55,
      shoulderR: -0.55 + math.sin(phase + math.pi) * 0.55,
      elbowL: 0.75,
      elbowR: 0.75,
      thighL: math.sin(phase) * 0.72,
      thighR: math.sin(phase + math.pi) * 0.72,
      shinL: 0.45 + math.sin(phase + 1.1) * 0.45,
      shinR: 0.45 + math.sin(phase + math.pi + 1.1) * 0.45,
      hairSway: math.sin(phase - 0.8) * 0.12,
      hairFlow: 0.18,
      offsetY: math.sin(phase * 2) * 2.2,
    );
  }

  /// 空中姿态。
  static OcPose jump(double t) {
    final float = math.sin(t * 3.2);
    return OcPose(
      hips: 0.10,
      chest: 0.14,
      neck: -0.08,
      head: -0.10,
      shoulderL: -1.15,
      shoulderR: -0.95,
      elbowL: 0.55,
      elbowR: 0.40,
      thighL: 0.55,
      thighR: -0.30,
      shinL: 0.85,
      shinR: 0.20,
      hairSway: -0.10 + float * 0.06,
      hairFlow: 0.28,
      offsetY: float * 1.2,
    );
  }
}

/// 骨骼关键点（设计坐标系 360 × 600）。
///
/// 视线以上为头部，肩宽 100，腰宽 62，髋宽 84。
class OcRig {
  const OcRig._();

  static const double width = 360;
  static const double height = 600;

  static const Offset root = Offset(180, 300);
  static const Offset hips = Offset(180, 292);
  static const Offset waist = Offset(180, 258);
  static const Offset chest = Offset(180, 214);
  static const Offset neck = Offset(180, 152);
  static const Offset head = Offset(180, 148);
  static const Offset shoulderL = Offset(128, 168);
  static const Offset shoulderR = Offset(232, 168);
  static const Offset elbowL = Offset(118, 258);
  static const Offset elbowR = Offset(242, 258);
  static const Offset wristL = Offset(113, 344);
  static const Offset wristR = Offset(247, 344);
  static const Offset hipL = Offset(156, 300);
  static const Offset hipR = Offset(204, 300);
  static const Offset kneeL = Offset(153, 400);
  static const Offset kneeR = Offset(207, 400);
  static const Offset ankleL = Offset(152, 500);
  static const Offset ankleR = Offset(208, 500);
  static const Offset ground = Offset(180, 520);

  /// 头部绘制中心（脸颊中心）。
  static const Offset faceCenter = Offset(180, 92);
}
