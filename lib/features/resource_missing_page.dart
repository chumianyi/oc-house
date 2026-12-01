import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/native_bridge.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/update_service.dart';
import 'download_page.dart';
import 'home_page.dart';
import 'import_helper.dart';

/// 资源缺失引导页：首次启动或资源损坏时自动进入。
class ResourceMissingPage extends StatefulWidget {
  const ResourceMissingPage({super.key, this.reason, this.autoEntered = false});

  final String? reason;
  final bool autoEntered;

  @override
  State<ResourceMissingPage> createState() => _ResourceMissingPageState();
}

class _ResourceMissingPageState extends State<ResourceMissingPage> {
  bool _probing = true;
  bool _online = false;
  UpdateManifest? _manifest;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _probe());
  }

  Future<void> _probe() async {
    setState(() {
      _probing = true;
      _error = null;
    });
    final online = await UpdateService.instance.hasNetwork();
    if (!mounted) return;
    if (!online) {
      setState(() {
        _probing = false;
        _online = false;
      });
      return;
    }
    final result = await UpdateService.instance.check();
    if (!mounted) return;
    setState(() {
      _probing = false;
      _online = true;
      if (result.hasUpdate) {
        _manifest = result.manifest;
      } else if (result.manifest != null) {
        _manifest = result.manifest;
        _online = false;
        _error = '服务器上的清单没有可用资源包';
      } else {
        _error = result.message ?? '清单读取失败';
      }
    });
  }

  Future<void> _download() async {
    final manifest = _manifest;
    if (manifest == null) {
      showToast(context, '暂时没有可用的下载线路，试试自己导入', error: true);
      return;
    }
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => DownloadPage(manifest: manifest)),
    );
    if (!mounted) return;
    if (ok == true) {
      await ResourceRepository.instance.boot();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomePage()),
        (route) => false,
      );
    }
  }

  Future<void> _import() async {
    final ok = await importPackWithUi(context);
    if (!mounted || !ok) return;
    await ResourceRepository.instance.boot();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomePage()),
      (route) => false,
    );
  }

  Future<void> _openLine(DownloadChannel line) async {
    if (!line.available) {
      showToast(context, '本下载通道没有开放哦～', icon: Icons.do_not_disturb_on_outlined);
      return;
    }
    if (line.isPan) {
      final ok = await NativeBridge.instance.openUrl(line.url);
      if (!ok && mounted) {
        showToast(context, '没有可用的浏览器打开这条线路', error: true);
      }
      return;
    }
    await _download();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          child: Column(
            children: [
              if (!widget.autoEntered)
                OcAppBar(title: '资源准备', subtitle: '先把屋子里的东西搬进来'),
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
                  children: [
                    const SizedBox(height: 6),
                    Center(
                      child: SizedBox(
                        width: 168,
                        height: 168,
                        child: CustomPaint(painter: _ClosedDoorPainter(color: scheme.primary)),
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (_probing)
                      Column(
                        children: [
                          const SizedBox(height: 8),
                          const OcLoading(label: '正在寻找资源服务器'),
                          const SizedBox(height: 10),
                        ],
                      )
                    else if (!_online)
                      Column(
                        children: [
                          Text(
                            '你的OC世界网络已经断开......',
                            textAlign: TextAlign.center,
                            style: context.texts.titleLarge?.copyWith(height: 1.6),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '本地还没有可用的资源包，房间里的部件、剧情和关卡都还在云上。\n'
                            '连上网络后重试，或者用「自己导入」把资源包搬进来。',
                            textAlign: TextAlign.center,
                            style: context.texts.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.8,
                            ),
                          ),
                        ],
                      )
                    else
                      Column(
                        children: [
                          Text(
                            '房间里还什么都没有',
                            textAlign: TextAlign.center,
                            style: context.texts.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _manifest == null
                                ? '暂时读不到资源清单。\n${_error ?? '请稍后重试，或检查资源服务器地址'}'
                                : '需要先下载一份云端资源包（约 ${_manifest!.sizeText}）。\n'
                                    '下载完成后会自动校验 SHA-256 并解压。',
                            textAlign: TextAlign.center,
                            style: context.texts.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.8,
                            ),
                          ),
                        ],
                      ),
                    if (widget.reason != null && widget.reason!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh.withOpacity(0.7),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded, size: 15, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.reason!,
                                style: context.texts.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    OcPrimaryButton(
                      label: _online ? '在线下载资源包' : '重新连接',
                      icon: _online ? Icons.cloud_download_rounded : Icons.wifi_rounded,
                      busy: _probing,
                      onPressed: _probing
                          ? null
                          : (_online ? _download : _probe),
                    ),
                    const SizedBox(height: 10),
                    OcSecondaryButton(
                      label: '自己导入（选择 ZIP）',
                      icon: Icons.file_upload_outlined,
                      onPressed: _import,
                    ),
                    if (_manifest != null && _manifest!.allLines.isNotEmpty) ...[
                      const SectionHeader(
                        title: '下载线路',
                        caption: '迅雷通道未开放时可换其它线路',
                        padding: EdgeInsets.fromLTRB(0, 24, 0, 8),
                      ),
                      OcCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (final line in _manifest!.allLines)
                              OcListTile(
                                icon: line.isPan ? Icons.cloud_outlined : Icons.public_rounded,
                                title: line.name,
                                subtitle: line.isPan
                                    ? (line.available ? '网盘线路 · 用浏览器打开' : '本下载通道没有开放哦～')
                                    : '直连线路 · 应用内下载',
                                trailing: Icon(
                                  line.available ? Icons.chevron_right_rounded : Icons.block_rounded,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                                onTap: () => _openLine(line),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lock_outline_rounded, size: 14, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '应用不保存任何网盘账号信息；网盘线路只会用系统浏览器打开，'
                            '登录与提取码都在你自己的浏览器里完成。',
                            style: context.texts.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.6,
                            ),
                          ),
                        ),
                      ],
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

/// 一扇关着的门：资源不在本地时，门后面没有光。
class _ClosedDoorPainter extends CustomPainter {
  _ClosedDoorPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final door = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.2, h * 0.14, w * 0.6, h * 0.74),
      topLeft: Radius.circular(w * 0.3),
      topRight: Radius.circular(w * 0.3),
    );
    canvas.drawRRect(
      door,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withOpacity(0.22),
            color.withOpacity(0.06),
          ],
        ).createShader(Rect.fromLTWH(w * 0.2, h * 0.14, w * 0.6, h * 0.74)),
    );
    canvas.drawRRect(
      door,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = color.withOpacity(0.42),
    );
    // 门把手
    canvas.drawCircle(
      Offset(w * 0.66, h * 0.52),
      w * 0.028,
      Paint()..color = color.withOpacity(0.5),
    );
    // 门缝里的暗
    canvas.drawLine(
      Offset(w * 0.5, h * 0.16),
      Offset(w * 0.5, h * 0.86),
      Paint()
        ..color = color.withOpacity(0.16)
        ..strokeWidth = 1.4,
    );
    // 地面阴影
    final groundRect = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.9),
      width: w * 0.78,
      height: h * 0.08,
    );
    canvas.drawOval(
      groundRect,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withOpacity(0.18), Colors.transparent],
        ).createShader(groundRect),
    );
    // 漂浮的小点
    for (var i = 0; i < 7; i++) {
      final angle = i * 0.9;
      final r = w * (0.38 + 0.06 * math.sin(angle));
      canvas.drawCircle(
        Offset(w * 0.5 + math.cos(angle) * r, h * 0.5 + math.sin(angle) * r * 0.8),
        1.2 + (i % 3) * 0.7,
        Paint()..color = color.withOpacity(0.16),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ClosedDoorPainter old) => old.color != color;
}
