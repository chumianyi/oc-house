import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'oc_look.dart';
import 'oc_painter.dart';

/// 带待机动画的角色显示组件。
///
/// 动画由 ticker 驱动，只重绘 CustomPaint 自身，不触发整页重建。
class OcAvatar extends StatefulWidget {
  const OcAvatar({
    super.key,
    required this.look,
    this.animate = true,
    this.preview = false,
    this.simpleMode = false,
    this.showShadow = true,
    this.speed = 1,
    this.poseBuilder,
  });

  final OcLook look;
  final bool animate;
  final bool preview;
  final bool simpleMode;
  final bool showShadow;
  final double speed;

  /// 自定义姿态曲线（骨骼预览页用它切换待机 / 奔跑 / 跳跃）。
  final OcPose Function(double t)? poseBuilder;

  @override
  State<OcAvatar> createState() => _OcAvatarState();
}

class _OcAvatarState extends State<OcAvatar> with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _clock = ValueNotifier<double>(0);
  Ticker? _ticker;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _ticker = createTicker((elapsed) {
        _clock.value = elapsed.inMicroseconds / 1000000 * widget.speed;
      })..start();
    }
  }

  @override
  void didUpdateWidget(covariant OcAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && _ticker == null) {
      _ticker = createTicker((elapsed) {
        _clock.value = elapsed.inMicroseconds / 1000000 * widget.speed;
      })..start();
    } else if (!widget.animate && _ticker != null) {
      _ticker!.dispose();
      _ticker = null;
      _clock.value = 0;
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) {
      return CustomPaint(
        painter: OcPainter(
          look: widget.look,
          pose: OcPose.rest,
          preview: widget.preview,
          simpleMode: widget.simpleMode,
          showShadow: widget.showShadow,
        ),
        size: Size.infinite,
      );
    }
    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: _clock,
        builder: (context, t, _) {
          final pose = widget.simpleMode
              ? OcPose.rest
              : (widget.poseBuilder?.call(t) ?? OcPose.idle(t));
          return CustomPaint(
            painter: OcPainter(
              look: widget.look,
              pose: pose,
              preview: widget.preview,
              simpleMode: widget.simpleMode,
              showShadow: widget.showShadow,
            ),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

/// 把 OC 渲染成 PNG 字节（透明背景），用于图片导出与分享。
class OcExporter {
  OcExporter._();

  static Future<Uint8List?> renderPng(
    OcLook look, {
    int width = 900,
    int height = 1500,
    bool simpleMode = false,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final painter = OcPainter(
      look: look,
      pose: OcPose.rest,
      preview: false,
      simpleMode: simpleMode,
      showShadow: false,
    );
    painter.paint(canvas, Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return null;
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    } finally {
      picture.dispose();
    }
  }
}
