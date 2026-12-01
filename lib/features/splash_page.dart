import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_paths.dart';
import '../core/app_theme.dart';
import '../core/audio_controller.dart';
import '../core/brand.dart';
import '../core/crash_reporter.dart';
import '../core/native_bridge.dart';
import '../core/ui.dart';
import '../data/parkour_store.dart';
import '../data/reader_store.dart';
import '../data/repository.dart';
import '../data/skins_store.dart';
import 'home_page.dart';
import 'resource_missing_page.dart';

/// 启动页：开屏动画与资源初始化、版本检查同步进行。
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  String _step = '正在打开房间的灯';
  double _progress = 0.06;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final started = DateTime.now();
    try {
      if (!NativeBridge.instance.initialized) {
        throw Exception('无法访问应用存储目录');
      }
      setState(() {
        _step = '读取骨骼与部件';
        _progress = 0.24;
      });
      await AppPaths.instance.ensure();
      await SkinsStore.instance.load();
      setState(() {
        _progress = 0.42;
        _step = '装载云端资源包';
      });
      await ResourceRepository.instance.boot();
      setState(() {
        _progress = 0.72;
        _step = '恢复阅读进度与存档';
      });
      await ParkourStore.instance.load();
      await ReaderStore.instance.load();
      setState(() {
        _progress = 0.9;
        _step = '检查资源版本';
      });

      final repo = ResourceRepository.instance;
      if (repo.status == RepoStatus.ready && repo.pack != null) {
        await AudioController.instance
            .playBgm(repo.pack!.bgmPath('main'), restart: true);
      }

      final elapsed = DateTime.now().difference(started).inMilliseconds;
      if (elapsed < 1200) {
        await Future<void>.delayed(Duration(milliseconds: 1200 - elapsed));
      }
      if (!mounted) return;
      setState(() => _progress = 1);
      await Future<void>.delayed(const Duration(milliseconds: 160));
      if (!mounted) return;

      final Widget target = (repo.status == RepoStatus.ready && repo.pack != null)
          ? const HomePage()
          : ResourceMissingPage(
              reason: repo.lastError,
              autoEntered: true,
            );
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 520),
          pageBuilder: (_, animation, __) => FadeTransition(
            opacity: animation,
            child: target,
          ),
        ),
      );
    } catch (e, s) {
      CrashReporter.record('Splash.bootstrap', e, s);
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _progress = 1;
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Spacer(flex: 3),
                FadeTransition(
                  opacity: CurvedAnimation(parent: _c, curve: const Interval(0, 0.6, curve: Curves.easeOut)),
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.86, end: 1).animate(
                      CurvedAnimation(parent: _c, curve: Curves.easeOutBack),
                    ),
                    child: const OcLogo(size: 96),
                  ),
                ),
                const SizedBox(height: 28),
                FadeTransition(
                  opacity: CurvedAnimation(parent: _c, curve: const Interval(0.2, 1, curve: Curves.easeOut)),
                  child: Column(
                    children: [
                      Text('OC屋', style: context.texts.displayMedium),
                      const SizedBox(height: 10),
                      Text(
                        '把想象出来的孩子，放进房间里',
                        style: context.texts.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(flex: 4),
                if (_error == null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: _progress),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOut,
                      builder: (context, value, _) => LinearProgressIndicator(
                        value: value,
                        minHeight: 4,
                        backgroundColor: scheme.surfaceContainerHighest.withOpacity(0.6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: scheme.primary.withOpacity(0.7),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _step,
                        style: context.texts.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ] else
                  OcEmpty(
                    icon: Icons.phonelink_lock_rounded,
                    title: '房间的门打不开',
                    message: '应用无法访问本机存储目录，请检查系统权限后重试。\n\n$_error',
                    action: SizedBox(
                      width: 200,
                      child: OcPrimaryButton(
                        label: '重新尝试',
                        icon: Icons.refresh_rounded,
                        onPressed: () {
                          setState(() {
                            _error = null;
                            _progress = 0.1;
                            _step = '正在重新初始化';
                          });
                          _bootstrap();
                        },
                      ),
                    ),
                  ),
                const Spacer(flex: 2),
                Text(
                  'GPL-3.0 · v1.0.0',
                  style: context.texts.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant.withOpacity(0.6),
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
