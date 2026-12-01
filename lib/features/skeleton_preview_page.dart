import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/ui.dart';
import '../render/oc_avatar.dart';
import '../render/oc_look.dart';
import '../render/oc_painter.dart';

/// 骨骼动画独立预览：可切换待机 / 奔跑 / 跳跃，显示骨骼连线。
class SkeletonPreviewPage extends StatefulWidget {
  const SkeletonPreviewPage({super.key, required this.look});

  final OcLook look;

  @override
  State<SkeletonPreviewPage> createState() => _SkeletonPreviewPageState();
}

class _SkeletonPreviewPageState extends State<SkeletonPreviewPage> {
  int _mode = 0;
  double _speed = 1;
  bool _showBones = false;

  OcPose _pose(double t) {
    switch (_mode) {
      case 1:
        return OcPose.run(t, speedFactor: 1);
      case 2:
        return OcPose.jump(t);
      default:
        return OcPose.idle(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          child: Column(
            children: [
              OcAppBar(
                title: '骨骼动画预览',
                subtitle: '2D 骨骼 · ${widget.look.parts.length} 部件绑定',
                actions: [
                  IconButton(
                    onPressed: () => setState(() => _showBones = !_showBones),
                    icon: Icon(
                      _showBones ? Icons.visibility_rounded : Icons.visibility_outlined,
                    ),
                    tooltip: '显示骨骼',
                  ),
                ],
              ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: OcAvatar(
                          look: widget.look,
                          speed: _speed,
                          poseBuilder: _pose,
                        ),
                      ),
                    ),
                    if (_showBones)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _BonePainter(color: scheme.primary),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 16,
                      bottom: 12,
                      child: Pill(
                        text: _showBones ? '骨骼可视：开' : '骨骼可视：关',
                        icon: Icons.account_tree_rounded,
                        dense: true,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: context.oc.hairline),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('待机'), icon: Icon(Icons.self_improvement_rounded, size: 17)),
                        ButtonSegment(value: 1, label: Text('奔跑'), icon: Icon(Icons.directions_run_rounded, size: 17)),
                        ButtonSegment(value: 2, label: Text('跳跃'), icon: Icon(Icons.arrow_upward_rounded, size: 17)),
                      ],
                      selected: {_mode},
                      showSelectedIcon: false,
                      onSelectionChanged: (v) => setState(() => _mode = v.first),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.speed_rounded, size: 17, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Text('速度', style: context.texts.labelMedium),
                        Expanded(
                          child: Slider(
                            value: _speed,
                            min: 0.2,
                            max: 2.2,
                            divisions: 20,
                            onChanged: (v) => setState(() => _speed = v),
                          ),
                        ),
                        SizedBox(
                          width: 42,
                          child: Text(
                            '${_speed.toStringAsFixed(1)}x',
                            textAlign: TextAlign.right,
                            style: context.texts.labelMedium,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(
                        '动画由髋部、脊柱、颈、头、肩、肘、膝等骨骼逐级驱动；'
                        '头发与衣摆带有相位滞后，呼吸会让胸腔与肩线轻微起伏。',
                        style: context.texts.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BonePainter extends CustomPainter {
  _BonePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const dw = OcPainter.designWidth;
    const dh = OcPainter.designHeight;
    final scale = size.height / dh;
    final dx = (size.width - dw * scale) / 2;
    canvas.save();
    canvas.translate(dx, 0);
    canvas.scale(scale);

    final paint = Paint()
      ..color = color.withOpacity(0.55)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    void link(Offset a, Offset b) => canvas.drawLine(a, b, paint);

    // 躯干
    link(OcRig.hips, OcRig.chest);
    link(OcRig.chest, OcRig.neck);
    link(OcRig.neck, OcRig.head);
    link(OcRig.chest, OcRig.shoulderL);
    link(OcRig.chest, OcRig.shoulderR);
    link(OcRig.shoulderL, OcRig.elbowL);
    link(OcRig.elbowL, OcRig.wristL);
    link(OcRig.shoulderR, OcRig.elbowR);
    link(OcRig.elbowR, OcRig.wristR);
    link(OcRig.hips, OcRig.hipL);
    link(OcRig.hips, OcRig.hipR);
    link(OcRig.hipL, OcRig.kneeL);
    link(OcRig.kneeL, OcRig.ankleL);
    link(OcRig.hipR, OcRig.kneeR);
    link(OcRig.kneeR, OcRig.ankleR);

    final joint = Paint()..color = color.withOpacity(0.9);
    for (final p in [
      OcRig.hips,
      OcRig.chest,
      OcRig.neck,
      OcRig.head,
      OcRig.shoulderL,
      OcRig.shoulderR,
      OcRig.elbowL,
      OcRig.elbowR,
      OcRig.wristL,
      OcRig.wristR,
      OcRig.hipL,
      OcRig.hipR,
      OcRig.kneeL,
      OcRig.kneeR,
      OcRig.ankleL,
      OcRig.ankleR,
    ]) {
      canvas.drawCircle(p, 3.2, joint);
      canvas.drawCircle(p, 5.6, Paint()..color = color.withOpacity(0.18));
    }

    // 头部骨
    canvas.drawCircle(
      const Offset(180, 90),
      44,
      Paint()
        ..color = color.withOpacity(0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BonePainter old) => old.color != color;
}
