import 'package:flutter/material.dart';

import '../data/models.dart';
import 'oc_avatar.dart';
import 'oc_look.dart';
import 'oc_painter.dart';

/// 部件缩略图：用同一个角色渲染器裁切出「该部件所在的部位」，
/// 这样每个缩略图看到的都是真实效果，而不是占位色块。
class OcPartThumb extends StatelessWidget {
  const OcPartThumb({
    super.key,
    required this.look,
    required this.category,
  });

  final OcLook look;
  final PartCategory category;

  static Offset _focus(PartCategory c) {
    switch (c) {
      case PartCategory.hair:
        return const Offset(180, 74);
      case PartCategory.eyes:
      case PartCategory.mouth:
      case PartCategory.ears:
      case PartCategory.face:
        return const Offset(180, 104);
      case PartCategory.top:
        return const Offset(180, 226);
      case PartCategory.bottom:
        return const Offset(180, 330);
      case PartCategory.shoes:
        return const Offset(180, 508);
      case PartCategory.body:
        return const Offset(180, 300);
      case PartCategory.outfit:
        return const Offset(180, 290);
    }
  }

  static double _zoom(PartCategory c) {
    switch (c) {
      case PartCategory.hair:
        return 2.1;
      case PartCategory.eyes:
      case PartCategory.mouth:
      case PartCategory.ears:
      case PartCategory.face:
        return 2.9;
      case PartCategory.top:
        return 1.75;
      case PartCategory.bottom:
        return 1.9;
      case PartCategory.shoes:
        return 3.1;
      case PartCategory.body:
        return 1.05;
      case PartCategory.outfit:
        return 1.5;
    }
  }

  @override
  Widget build(BuildContext context) {
    final zoom = _zoom(category);
    final focus = _focus(category);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        return ClipRect(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: w / 2 - focus.dx * zoom,
                top: h / 2 - focus.dy * zoom,
                width: OcPainter.designWidth * zoom,
                height: OcPainter.designHeight * zoom,
                child: CustomPaint(
                  painter: OcPainter(
                    look: look,
                    preview: true,
                    showShadow: false,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 舞台：角色预览区，带柔光与地面。
class OcStage extends StatelessWidget {
  const OcStage({
    super.key,
    required this.look,
    this.animate = true,
    this.simpleMode = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 24),
  });

  final OcLook look;
  final bool animate;
  final bool simpleMode;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: Padding(
            padding: padding,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.15),
                  radius: 0.8,
                  colors: [
                    scheme.primaryContainer.withOpacity(0.45),
                    scheme.primaryContainer.withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: padding,
          child: SizedBox.expand(child: OcAvatar(look: look, animate: animate, simpleMode: simpleMode)),
        ),
      ],
    );
  }
}
