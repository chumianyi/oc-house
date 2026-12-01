import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../core/audio_controller.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/parkour_store.dart';
import '../data/repository.dart';
import '../render/oc_look.dart';
import '../render/oc_painter.dart';

/// 跑酷关卡：强制横屏、全屏、虚拟摇杆 + 跳跃。
class ParkourGamePage extends StatefulWidget {
  const ParkourGamePage({
    super.key,
    required this.level,
    required this.look,
    required this.skinName,
    required this.totalLevels,
  });

  final LevelDef level;
  final OcLook look;
  final String skinName;
  final int totalLevels;

  @override
  State<ParkourGamePage> createState() => _ParkourGamePageState();
}

class _ParkourGamePageState extends State<ParkourGamePage> with SingleTickerProviderStateMixin {
  static const double worldHeight = 560;
  static const double gravity = 2250;
  static const double runSpeed = 330;
  static const double jumpVelocity = 770;
  static const double playerWidth = 44;
  static const double playerHeight = 116;

  late Ticker _ticker;
  Duration _last = Duration.zero;

  double _px = 0;
  double _py = 0;
  double _vx = 0;
  double _vy = 0;
  bool _onGround = false;
  double _coyote = 0;
  double _jumpBuffer = 0;
  double _inputX = 0;
  double _time = 0;
  double _camera = 0;
  bool _facingRight = true;
  bool _paused = false;
  bool _finished = false;
  bool _won = false;
  bool _newBest = false;
  String _failReason = '';
  final Set<int> _collected = {};

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _reset();
    _ticker = createTicker(_onTick)..start();
  }

  void _reset() {
    _px = widget.level.spawnX;
    _py = _groundAt(widget.level.spawnX) ?? widget.level.groundY;
    _vx = 0;
    _vy = 0;
    _time = 0;
    _camera = 0;
    _onGround = true;
    _coyote = 0;
    _jumpBuffer = 0;
    _collected.clear();
    _paused = false;
    _finished = false;
    _won = false;
    _newBest = false;
    _failReason = '';
    _last = Duration.zero;
  }

  double? _groundAt(double x) {
    double? best;
    for (final p in widget.level.platforms) {
      if (x >= p.x && x <= p.x + p.w) {
        if (best == null || p.y < best) best = p.y;
      }
    }
    return best;
  }

  @override
  void dispose() {
    _ticker.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    if (_last == Duration.zero) {
      _last = elapsed;
      return;
    }
    final dt = ((elapsed - _last).inMicroseconds / 1000000).clamp(0.0, 0.034);
    _last = elapsed;
    if (_paused || _finished) {
      return;
    }
    _step(dt);
    setState(() {});
  }

  Rect get _playerRect =>
      Rect.fromLTWH(_px - playerWidth / 2, _py - playerHeight, playerWidth, playerHeight);

  void _step(double dt) {
    _time += dt;

    // 水平加速
    final target = _inputX * runSpeed;
    final accel = _onGround ? 2600.0 : 1900.0;
    if (_vx < target) {
      _vx = math.min(_vx + accel * dt, target);
    } else if (_vx > target) {
      _vx = math.max(_vx - accel * dt, target);
    } else {
      _vx = target;
    }
    if (_inputX.abs() > 0.15) {
      _facingRight = _inputX > 0;
    }

    _vy += gravity * dt;
    if (_jumpBuffer > 0) _jumpBuffer -= dt;
    if (_coyote > 0) _coyote -= dt;
    if (_jumpBuffer > 0 && _coyote > 0) {
      _vy = -jumpVelocity;
      _jumpBuffer = 0;
      _coyote = 0;
      _onGround = false;
      _playSfx('jump');
    }

    // 水平移动 + 侧向碰撞
    _px += _vx * dt;
    for (final p in widget.level.platforms) {
      final r = Rect.fromLTWH(p.x, p.y, p.w, p.h);
      if (!_playerRect.overlaps(r)) continue;
      if (_vx > 0) {
        _px = r.left - playerWidth / 2;
      } else if (_vx < 0) {
        _px = r.right + playerWidth / 2;
      }
      _vx = 0;
    }
    if (_px < 20) {
      _px = 20;
      _vx = 0;
    }

    // 垂直移动 + 落地
    _py += _vy * dt;
    for (final p in widget.level.platforms) {
      final r = Rect.fromLTWH(p.x, p.y, p.w, p.h);
      if (!_playerRect.overlaps(r)) continue;
      if (_vy > 0) {
        _py = r.top;
        _vy = 0;
      } else if (_vy < 0) {
        _py = r.bottom + playerHeight;
        _vy = 0;
      }
    }

    // 贴地检测
    var grounded = false;
    for (final p in widget.level.platforms) {
      final r = Rect.fromLTWH(p.x, p.y, p.w, p.h);
      if (_px + playerWidth / 2 - 6 > r.left &&
          _px - playerWidth / 2 + 6 < r.right &&
          (_py + 3).clamp(r.top - 6, r.top + 3) >= r.top - 6 &&
          _py >= r.top - 6 &&
          _py <= r.top + 4) {
        grounded = true;
        break;
      }
    }
    if (grounded) {
      _onGround = true;
      _coyote = 0.10;
    } else {
      _onGround = false;
    }

    // 金币
    for (var i = 0; i < widget.level.coins.length; i++) {
      if (_collected.contains(i)) continue;
      final c = widget.level.coins[i];
      if ((Offset(_px, _py - playerHeight / 2) - c).distance < 34) {
        _collected.add(i);
        _playSfx('coin');
      }
    }

    // 尖刺
    for (final h in widget.level.hazards) {
      if (_playerRect.overlaps(Rect.fromLTWH(h.x, h.y + 6, h.w, h.h - 6))) {
        _fail('被尖刺扎到了');
        return;
      }
    }

    // 掉出世界
    if (_py > widget.level.groundY + 320) {
      _fail('掉下去了');
      return;
    }

    // 抵达门
    final door = widget.level.door;
    if (_playerRect.overlaps(Rect.fromLTWH(door.x + 10, door.y + 10, door.w - 20, door.h - 10))) {
      _win();
      return;
    }

    // 相机
    final viewW = _viewWidth;
    final targetCam = (_px - viewW * 0.38).clamp(0.0, math.max(0.0, widget.level.length - viewW));
    _camera += (targetCam - _camera) * math.min(1, dt * 9);
  }

  double get _viewWidth {
    final size = MediaQuery.of(context).size;
    final scale = size.height / worldHeight;
    return size.width / scale;
  }

  Future<void> _playSfx(String key) async {
    final pack = ResourceRepository.instance.pack;
    if (pack == null) return;
    await AudioController.instance.sfx(pack.sfxPath(key));
  }

  void _jump() {
    if (_paused || _finished) return;
    _jumpBuffer = 0.12;
  }

  void _fail(String reason) {
    setState(() {
      _finished = true;
      _won = false;
      _failReason = reason;
    });
    _playSfx('fail');
    HapticFeedback.mediumImpact();
  }

  Future<void> _win() async {
    setState(() {
      _finished = true;
      _won = true;
      _time = _time;
    });
    _playSfx('win');
    HapticFeedback.heavyImpact();
    final isBest = await ParkourStore.instance.recordRun(
      levelId: widget.level.id,
      levelIndex: widget.level.index,
      timeMs: (_time * 1000).round(),
      skinName: widget.skinName,
      totalLevels: widget.totalLevels,
    );
    if (mounted) setState(() => _newBest = isBest);
  }

  String get _timeText {
    final ms = (_time * 1000).round();
    final m = ms ~/ 60000;
    final s = (ms ~/ 1000) % 60;
    final cs = (ms % 1000) ~/ 10;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.level;
    final size = MediaQuery.of(context).size;
    final scale = size.height / worldHeight;
    final bgPath = ResourceRepository.instance.pack?.asset(level.background);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askExit();
      },
      child: Scaffold(
        backgroundColor: level.skyTop,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 天空
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [level.skyTop, level.skyBottom],
                ),
              ),
            ),
            // 关卡背景图（视差）
            if (bgPath != null)
              Positioned.fill(
                child: ClipRect(
                  child: Transform.translate(
                    offset: Offset(-_camera * scale * 0.12, 0),
                    child: Image.file(
                      File(bgPath),
                      fit: BoxFit.cover,
                      cacheWidth: 1280,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.06),
                      Colors.transparent,
                      Colors.black.withOpacity(0.22),
                    ],
                  ),
                ),
              ),
            ),
            // 世界
            Positioned.fill(
              child: CustomPaint(
                painter: _WorldPainter(
                  level: level,
                  px: _px,
                  py: _py,
                  camera: _camera,
                  scale: scale,
                  time: _time,
                  collected: _collected,
                  look: widget.look,
                  facingRight: _facingRight,
                  airborne: !_onGround,
                  moving: _inputX.abs() > 0.15,
                ),
              ),
            ),
            // 固定提示
            IgnorePointer(
              child: Align(
                alignment: const Alignment(0, -0.22),
                child: Opacity(
                  opacity: _finished ? 0.0 : 0.34,
                  child: Text(
                    '进入门就成功！',
                    style: TextStyle(
                      fontSize: math.min(26, size.height * 0.058),
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: 6,
                      shadows: [
                        Shadow(color: Colors.black.withOpacity(0.35), blurRadius: 12),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // HUD
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _hudButton(
                      icon: Icons.pause_rounded,
                      onTap: () => setState(() => _paused = true),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.28),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withOpacity(0.14)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            level.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '第 ${level.index} / ${widget.totalLevels} 关',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.55),
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.28),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withOpacity(0.14)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.monetization_on_rounded,
                              size: 14, color: Colors.amber.shade300),
                          const SizedBox(width: 5),
                          Text(
                            '${_collected.length}/${level.coins.length}',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.9),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.28),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withOpacity(0.14)),
                      ),
                      child: Text(
                        _timeText,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 控制
            if (!_finished && !_paused) ...[
              Positioned(
                left: 22,
                bottom: 18,
                child: SafeArea(
                  child: _Joystick(
                    onChanged: (v) => _inputX = v,
                  ),
                ),
              ),
              Positioned(
                right: 26,
                bottom: 22,
                child: SafeArea(
                  child: _JumpButton(onTap: _jump),
                ),
              ),
            ],
            if (_paused) _pauseOverlay(context),
            if (_finished) _resultOverlay(context),
          ],
        ),
      ),
    );
  }

  Widget _hudButton({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.28),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.14)),
        ),
        child: Icon(icon, color: Colors.white.withOpacity(0.9), size: 21),
      ),
    );
  }

  Widget _pauseOverlay(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withOpacity(0.55),
        child: Center(
          child: Container(
            width: 360,
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
            decoration: BoxDecoration(
              color: context.scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('已暂停', style: context.texts.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  '用时 $_timeText · 已收集 ${_collected.length}/${widget.level.coins.length}',
                  style: context.texts.bodySmall?.copyWith(color: context.scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                OcPrimaryButton(
                  label: '继续游戏',
                  icon: Icons.play_arrow_rounded,
                  onPressed: () {
                    setState(() {
                      _paused = false;
                      _last = Duration.zero;
                    });
                  },
                ),
                const SizedBox(height: 10),
                OcSecondaryButton(
                  label: '重新开局',
                  icon: Icons.refresh_rounded,
                  onPressed: () {
                    setState(() => _reset());
                  },
                ),
                const SizedBox(height: 10),
                OcSecondaryButton(
                  label: '返回主界面',
                  icon: Icons.home_outlined,
                  onPressed: _leave,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _leave() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    Navigator.of(context).pop();
  }

  void _askExit() {
    setState(() => _paused = true);
  }

  Widget _resultOverlay(BuildContext context) {
    final scheme = context.scheme;
    final best = ParkourStore.instance.bestTime(widget.level.id);
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withOpacity(0.58),
        child: Center(
          child: Container(
            width: 400,
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 22),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (_won ? scheme.primary : scheme.error).withOpacity(0.12),
                  ),
                  child: Icon(
                    _won ? Icons.flag_rounded : Icons.sentiment_dissatisfied_rounded,
                    color: _won ? scheme.primary : scheme.error,
                    size: 30,
                  ),
                ),
                const SizedBox(height: 14),
                Text(_won ? '通关！' : '这次没跑过去', style: context.texts.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  _won
                      ? (_newBest ? '新纪录 · $_timeText' : '用时 $_timeText')
                      : '$_failReason，再试一次吧',
                  style: context.texts.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (_won) ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _resultStat(context, '本次用时', _timeText),
                      const SizedBox(width: 26),
                      _resultStat(
                        context,
                        '最佳成绩',
                        best == null ? '—' : _fmt(best),
                      ),
                      const SizedBox(width: 26),
                      _resultStat(
                        context,
                        '金币',
                        '${_collected.length}/${widget.level.coins.length}',
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 22),
                if (_won && widget.level.index < widget.totalLevels)
                  OcPrimaryButton(
                    label: '下一关',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: () {
                      final levels = ResourceRepository.instance.pack?.levels ?? const [];
                      final next = levels.where((l) => l.index == widget.level.index + 1).firstOrNull;
                      if (next == null) {
                        _leave();
                        return;
                      }
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => ParkourGamePage(
                            level: next,
                            look: widget.look,
                            skinName: widget.skinName,
                            totalLevels: widget.totalLevels,
                          ),
                        ),
                      );
                    },
                  )
                else
                  OcPrimaryButton(
                    label: _won ? '返回关卡列表' : '再试一次',
                    icon: _won ? Icons.arrow_back_rounded : Icons.refresh_rounded,
                    onPressed: () {
                      if (_won) {
                        _leave();
                      } else {
                        setState(() => _reset());
                      }
                    },
                  ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _won
                      ? () => setState(() => _reset())
                      : _leave,
                  child: Text(_won ? '重新挑战' : '返回关卡列表'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fmt(int ms) {
    final m = ms ~/ 60000;
    final s = (ms ~/ 1000) % 60;
    final cs = (ms % 1000) ~/ 10;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
  }

  Widget _resultStat(BuildContext context, String label, String value) {
    return Column(
      children: [
        Text(value, style: context.texts.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(
          label,
          style: context.texts.labelSmall?.copyWith(
            color: context.scheme.onSurfaceVariant,
            fontSize: 9.5,
          ),
        ),
      ],
    );
  }
}

/// 虚拟摇杆。
class _Joystick extends StatefulWidget {
  const _Joystick({required this.onChanged});

  final ValueChanged<double> onChanged;

  @override
  State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  Offset _knob = Offset.zero;
  static const double _radius = 52;

  void _update(Offset local, Offset center) {
    final delta = local - center;
    final len = delta.distance;
    final clamped = len <= _radius ? delta : delta / len * _radius;
    setState(() => _knob = clamped);
    final dx = (clamped.dx / _radius).clamp(-1.0, 1.0);
    widget.onChanged(dx.abs() < 0.14 ? 0 : dx);
  }

  void _reset() {
    setState(() => _knob = Offset.zero);
    widget.onChanged(0);
  }

  @override
  Widget build(BuildContext context) {
    const size = 132.0;
    const center = Offset(size / 2, size / 2);
    return GestureDetector(
      onPanStart: (d) => _update(d.localPosition, center),
      onPanUpdate: (d) => _update(d.localPosition, center),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(0.10),
          border: Border.all(color: Colors.white.withOpacity(0.22), width: 1.4),
        ),
        child: Stack(
          children: [
            Center(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.10),
                ),
              ),
            ),
            Center(
              child: Transform.translate(
                offset: _knob,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withOpacity(0.95),
                        Colors.white.withOpacity(0.72),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    size: 18,
                    color: Colors.black.withOpacity(0.35),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JumpButton extends StatefulWidget {
  const _JumpButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_JumpButton> createState() => _JumpButtonState();
}

class _JumpButtonState extends State<_JumpButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _down = true);
        widget.onTap();
      },
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: const Duration(milliseconds: 90),
        child: Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFE2C2), Color(0xFFE9A178)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFE9A178).withOpacity(0.4),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.keyboard_double_arrow_up_rounded,
                  size: 26, color: Color(0xFF4A2A22)),
              Text(
                '跳跃',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF4A2A22).withOpacity(0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 世界绘制。
class _WorldPainter extends CustomPainter {
  _WorldPainter({
    required this.level,
    required this.px,
    required this.py,
    required this.camera,
    required this.scale,
    required this.time,
    required this.collected,
    required this.look,
    required this.facingRight,
    required this.airborne,
    required this.moving,
  });

  final LevelDef level;
  final double px;
  final double py;
  final double camera;
  final double scale;
  final double time;
  final Set<int> collected;
  final OcLook look;
  final bool facingRight;
  final bool airborne;
  final bool moving;

  Offset _toScreen(double x, double y) => Offset((x - camera) * scale, y * scale);

  @override
  void paint(Canvas canvas, Size size) {
    _drawParallax(canvas, size);
    _drawPlatforms(canvas);
    _drawHazards(canvas);
    _drawCoins(canvas, size);
    _drawDoor(canvas, size);
    _drawCharacter(canvas);
  }

  void _drawParallax(Canvas canvas, Size size) {
    final horizon = level.groundY;
    // 远山
    for (var layer = 0; layer < 2; layer++) {
      final path = Path();
      final baseY = (horizon - 40 - layer * 26) * scale;
      path.moveTo(0, baseY);
      final step = 120.0 * scale;
      var x = 0.0;
      var i = 0;
      while (x < size.width + step) {
        final seed = math.sin((i + layer * 7) * 1.7) * 0.5 + 0.5;
        final h = (40 + seed * 70) * scale;
        final midX = x + step * 0.5;
        path.quadraticBezierTo(midX, baseY - h * 1.4, x + step, baseY - h * 0.2);
        x += step;
        i++;
      }
      path.lineTo(size.width, size.height);
      path.lineTo(0, size.height);
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white.withOpacity(0.05 + layer * 0.035)
          ..isAntiAlias = true,
      );
    }
  }

  void _drawPlatforms(Canvas canvas) {
    final topPaint = Paint()..isAntiAlias = true;
    for (final p in level.platforms) {
      final rect = Rect.fromLTWH(p.x * scale - camera * scale, p.y * scale, p.w * scale, p.h * scale);
      if (rect.right < -20 || rect.left > 4000) continue;
      final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height + 40 * scale),
        Radius.circular(6 * scale),
      );
      canvas.drawRRect(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(rect.left, rect.top),
            Offset(rect.left, rect.top + 60 * scale),
            [const Color(0xFF4A3B33), const Color(0xFF2A211D)],
          ),
      );
      // 顶面
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rect.left, rect.top, rect.width, 6 * scale),
          Radius.circular(3 * scale),
        ),
        topPaint..color = const Color(0xFFE9C9A8).withOpacity(0.9),
      );
      // 草叶
      final blades = (p.w / 26).clamp(1, 40).toInt();
      for (var i = 0; i < blades; i++) {
        final gx = rect.left + (i + 0.5) * (rect.width / blades);
        final sway = math.sin(time * 2 + i + p.x) * 2 * scale;
        canvas.drawPath(
          Path()
            ..moveTo(gx, rect.top)
            ..quadraticBezierTo(gx + sway, rect.top - 6 * scale, gx + sway * 1.4, rect.top - 11 * scale),
          Paint()
            ..color = const Color(0xFF7E8F63).withOpacity(0.55)
            ..strokeWidth = 1.4 * scale
            ..style = PaintingStyle.stroke,
        );
      }
    }
  }

  void _drawHazards(Canvas canvas) {
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        const Offset(0, 30),
        [const Color(0xFFE06A5A), const Color(0xFF8E3A32)],
      );
    for (final h in level.hazards) {
      final left = h.x * scale - camera * scale;
      final top = (h.y + 6) * scale;
      final w = h.w * scale;
      final spikeH = math.min(h.h * scale, 26 * scale);
      final count = (h.w / 18).clamp(1, 60).toInt();
      final unit = w / count;
      for (var i = 0; i < count; i++) {
        final x0 = left + i * unit;
        canvas.drawPath(
          Path()
            ..moveTo(x0, top + spikeH)
            ..lineTo(x0 + unit / 2, top)
            ..lineTo(x0 + unit, top + spikeH)
            ..close(),
          paint,
        );
      }
      canvas.drawRect(
        Rect.fromLTWH(left, top + spikeH - 2 * scale, w, 4 * scale),
        Paint()..color = const Color(0xFF5E2A24),
      );
    }
  }

  void _drawCoins(Canvas canvas, Size size) {
    for (var i = 0; i < level.coins.length; i++) {
      if (collected.contains(i)) continue;
      final c = level.coins[i];
      final pos = _toScreen(c.dx, c.dy + math.sin(time * 3 + i) * 4);
      if (pos.dx < -30 || pos.dx > size.width + 30) continue;
      final r = 9 * scale;
      canvas.drawCircle(
        pos,
        r * 1.6,
        Paint()
          ..shader = ui.Gradient.radial(pos, r * 1.6, [
            const Color(0xFFFFE7A8).withOpacity(0.35),
            Colors.transparent,
          ]),
      );
      canvas.drawCircle(pos, r, Paint()..color = const Color(0xFFF3C25C));
      canvas.drawCircle(pos, r * 0.62, Paint()..color = const Color(0xFFFFE29C));
      canvas.drawCircle(
        pos,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 * scale
          ..color = const Color(0xFFB08331),
      );
    }
  }

  void _drawDoor(Canvas canvas, Size size) {
    final d = level.door;
    final left = d.x * scale - camera * scale;
    if (left < -200 || left > size.width + 200) return;
    final rect = Rect.fromLTWH(left, d.y * scale, d.w * scale, d.h * scale);
    final glow = Rect.fromCenter(
      center: rect.center,
      width: rect.width * 2.6,
      height: rect.height * 1.6,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = ui.Gradient.radial(rect.center, rect.width * 1.3, [
          const Color(0xFFFFE9C4).withOpacity(0.45),
          Colors.transparent,
        ]),
    );
    final doorPath = Path()
      ..moveTo(rect.left, rect.bottom)
      ..lineTo(rect.left, rect.top + rect.width * 0.5)
      ..arcToPoint(
        Offset(rect.right, rect.top + rect.width * 0.5),
        radius: Radius.circular(rect.width * 0.5),
      )
      ..lineTo(rect.right, rect.bottom)
      ..close();
    canvas.drawPath(
      doorPath,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(rect.left, rect.top),
          Offset(rect.left, rect.bottom),
          [const Color(0xFFFFF4DE), const Color(0xFFF0C79A)],
        ),
    );
    canvas.drawPath(
      doorPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * scale
        ..color = const Color(0xFF6B4A3A),
    );
    // 门里的小人剪影
    canvas.drawCircle(
      Offset(rect.center.dx, rect.top + rect.height * 0.42),
      rect.width * 0.09,
      Paint()..color = const Color(0xFF7A5140).withOpacity(0.55),
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.center.dx - rect.width * 0.13, rect.bottom)
        ..cubicTo(
          rect.center.dx - rect.width * 0.13,
          rect.bottom - rect.height * 0.3,
          rect.center.dx + rect.width * 0.13,
          rect.bottom - rect.height * 0.3,
          rect.center.dx + rect.width * 0.13,
          rect.bottom,
        )
        ..close(),
      Paint()..color = const Color(0xFF7A5140).withOpacity(0.55),
    );
  }

  void _drawCharacter(Canvas canvas) {
    final pose = airborne ? OcPose.jump(time) : (moving ? OcPose.run(time) : OcPose.idle(time));
    final s = scale * 0.30;
    canvas.save();
    canvas.translate(px * scale - camera * scale, py * scale);
    if (!facingRight) {
      canvas.scale(-s, s);
    } else {
      canvas.scale(s, s);
    }
    // 设计坐标里脚底在 y≈524
    canvas.translate(-180, -524);
    final painter = OcPainter(look: look, pose: pose, preview: false, showShadow: false);
    painter.paint(canvas, const Size(OcPainter.designWidth, OcPainter.designHeight));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WorldPainter old) => true;
}
