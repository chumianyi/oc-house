
import 'package:flutter/material.dart';

import '../core/app_paths.dart';
import '../core/app_theme.dart';
import '../core/hash_utils.dart';
import '../core/ui.dart';
import '../data/downloader.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/update_service.dart';
import 'resource_manage_page.dart';

/// 资源下载页：进度 / 速度 / 取消 / 重试 / 多线路切换 / 差分更新。
class DownloadPage extends StatefulWidget {
  const DownloadPage({
    super.key,
    required this.manifest,
    this.preferDelta = true,
  });

  final UpdateManifest manifest;
  final bool preferDelta;

  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _DownloadPageState extends State<DownloadPage> {
  DownloadSession? _session;
  DeltaUpdater? _delta;
  DownloadStatus _status = const DownloadStatus();
  DeltaStatus _deltaStatus = const DeltaStatus();
  bool _busy = false;
  bool _finished = false;
  bool _useDelta = false;
  String? _fatal;

  @override
  void initState() {
    super.initState();
    _useDelta = widget.preferDelta && _deltaAvailable;
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  bool get _deltaAvailable =>
      ResourceRepository.instance.current != null &&
      widget.manifest.files.isNotEmpty &&
      widget.manifest.rawBase.isNotEmpty;

  int get _deltaBytes {
    final local = ResourceRepository.instance.current;
    if (local == null) return 0;
    var total = 0;
    for (final f in widget.manifest.files) {
      final old = local.files[f.path];
      if (old == null || old.sha256 != f.sha256 || old.size != f.size) {
        total += f.size;
      }
    }
    return total;
  }

  int get _deltaFileCount {
    final local = ResourceRepository.instance.current;
    if (local == null) return 0;
    var count = 0;
    for (final f in widget.manifest.files) {
      final old = local.files[f.path];
      if (old == null || old.sha256 != f.sha256 || old.size != f.size) count++;
    }
    return count;
  }

  @override
  void dispose() {
    _session?.cancel();
    _delta?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _fatal = null;
      _finished = false;
    });
    if (_useDelta) {
      await _runDelta();
    } else {
      await _runFull();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _runDelta() async {
    final updater = DeltaUpdater(manifest: widget.manifest);
    _delta = updater;
    updater.status.addListener(() {
      if (mounted) setState(() => _deltaStatus = updater.status.value);
    });
    final ok = await updater.run();
    if (!mounted) return;
    if (!ok) {
      if (updater.status.value.phase == 'failed') {
        showToast(context, '差分更新没有完成，已自动切换为完整下载', error: true);
        _useDelta = false;
        setState(() {});
        await _runFull();
      }
      return;
    }
    setState(() => _deltaStatus = updater.status.value.copyWith(phase: 'installing', message: '正在切换资源版本'));
    final result = await ResourceRepository.instance.adoptDirectory(
      AppPaths.instance.packDir(widget.manifest.packVersion),
      origin: 'delta',
    );
    if (!mounted) return;
    if (result.ok) {
      await _onInstalled(result.version ?? widget.manifest.packVersion);
    } else {
      _fatal = result.message;
      await _showCorrupt(result.message);
    }
  }

  Future<void> _runFull() async {
    final session = DownloadSession(
      manifest: widget.manifest,
      onLineMessage: (msg) {
        if (mounted) debugPrint(msg);
      },
    );
    _session = session;
    session.status.addListener(() {
      if (mounted) setState(() => _status = session.status.value);
    });
    try {
      final file = await session.start();
      if (!mounted) return;
      setState(() => _status = _status.copyWith(phase: DownloadPhase.verifying, message: '正在解压安装'));
      final result = await ResourceRepository.instance.installZip(file, origin: 'update');
      if (!mounted) return;
      if (result.ok) {
        try {
          await file.delete();
        } catch (_) {}
        await _onInstalled(result.version ?? widget.manifest.packVersion);
      } else {
        _fatal = result.message;
        await _showCorrupt(result.message);
      }
    } on DownloadException catch (e) {
      if (!mounted) return;
      if (e.kind == DownloadErrorKind.canceled) {
        setState(() => _status = _status.copyWith(
              phase: DownloadPhase.canceled,
              message: '已取消，可随时继续',
            ));
        return;
      }
      if (e.kind == DownloadErrorKind.hashMismatch) {
        await _showCorrupt('资源包损坏：SHA-256 校验不通过');
        return;
      }
      await _fail(e.message);
    } catch (e) {
      if (!mounted) return;
      await _fail('$e');
    }
  }

  Future<void> _onInstalled(String version) async {
    setState(() {
      _finished = true;
      _status = _status.copyWith(phase: DownloadPhase.done, message: '安装完成');
    });
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.check_circle_rounded, color: Colors.green.shade500, size: 40),
        title: const Text('资源包已就绪'),
        content: Text(
          '已切换到 v$version。\n跑酷关卡、OC 日记、主线剧情与全部换装部件都已更新。',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('开始探索'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _showCorrupt(String? detail) async {
    final again = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.broken_image_rounded, color: Colors.orange.shade700, size: 38),
        title: const Text('资源包损坏'),
        content: Text(
          '${detail ?? '校验没有通过'}\n\n临时文件已经删除，可以重新下载，或换一条线路再试。',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('去资源管理'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('重新下载'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (again == true) {
      _useDelta = false;
      await _start();
    } else {
      _goResource();
    }
  }

  Future<void> _fail(String message) async {
    setState(() {
      _status = _status.copyWith(phase: DownloadPhase.failed, message: message, speed: 0);
    });
    _goResource();
  }

  void _goResource() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => const ResourceManagePage(
          notice: '嗯，可能下载失败了，您可以试试下方的下载线路。',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final manifest = widget.manifest;
    final progress = _useDelta ? _deltaStatus.byteProgress : _status.progress;
    final percent = (progress * 100).clamp(0, 100);

    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          child: Column(
            children: [
              OcAppBar(
                title: '资源下载',
                subtitle: 'v${manifest.packVersion} · ${manifest.sizeText}',
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
                  child: Column(
                    children: [
                      OcCard(
                        padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
                        glow: true,
                        child: Column(
                          children: [
                            SizedBox(
                              width: 168,
                              height: 168,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox.expand(
                                    child: CircularProgressIndicator(
                                      value: _finished ? 1 : (progress > 0 ? progress : null),
                                      strokeWidth: 9,
                                      strokeCap: StrokeCap.round,
                                      backgroundColor: scheme.surfaceContainerHighest,
                                    ),
                                  ),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _finished ? '完成' : '${percent.toStringAsFixed(0)}%',
                                        style: context.texts.displaySmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -1,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _phaseText(),
                                        style: context.texts.labelSmall?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 22),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                StatTile(
                                  label: '已下载',
                                  value: _useDelta
                                      ? HashUtils.sizeText(_deltaStatus.doneBytes)
                                      : _status.receivedText,
                                  icon: Icons.download_rounded,
                                ),
                                StatTile(
                                  label: _useDelta ? '需下载' : '总大小',
                                  value: _useDelta
                                      ? HashUtils.sizeText(_deltaStatus.totalBytes)
                                      : _status.totalText,
                                  icon: Icons.data_usage_rounded,
                                ),
                                StatTile(
                                  label: '速度',
                                  value: _useDelta ? '—' : _status.speedText,
                                  icon: Icons.speed_rounded,
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            if (_useDelta)
                              _deltaInfo(context)
                            else
                              _lineInfo(context),
                          ],
                        ),
                      ),
                      if (_deltaAvailable && !_finished) ...[
                        const SizedBox(height: 14),
                        _modeSwitch(context),
                      ],
                      const SizedBox(height: 14),
                      _queueCard(context),
                      const SizedBox(height: 14),
                      _tips(context),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OcSecondaryButton(
                        label: _finished ? '返回' : '取消下载',
                        icon: _finished ? Icons.arrow_back_rounded : Icons.close_rounded,
                        onPressed: () {
                          if (_finished) {
                            Navigator.of(context).pop(true);
                          } else {
                            _session?.cancel();
                            _delta?.cancel();
                            setState(() {});
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OcPrimaryButton(
                        label: _finished ? '完成' : '重试 / 换线路',
                        icon: Icons.refresh_rounded,
                        busy: _busy && !_finished,
                        onPressed: _finished
                            ? () => Navigator.of(context).pop(true)
                            : () {
                                _session?.cancel();
                                _delta?.cancel();
                                _start();
                              },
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

  String _phaseText() {
    if (_finished) return '安装完成';
    if (_useDelta) {
      final phase = _deltaStatus.phase;
      switch (phase) {
        case 'copying':
          return '准备差分目录';
        case 'downloading':
          return '差分文件 ${_deltaStatus.doneFiles}/${_deltaStatus.totalFiles}';
        case 'verifying':
          return '校验中';
        case 'installing':
          return '切换版本';
        case 'failed':
          return '差分失败';
        default:
          return '准备中';
      }
    }
    switch (_status.phase) {
      case DownloadPhase.connecting:
        return '连接线路';
      case DownloadPhase.downloading:
        return _status.message.isEmpty ? '下载中' : _status.message;
      case DownloadPhase.verifying:
        return 'SHA-256 校验';
      case DownloadPhase.canceled:
        return '已取消';
      case DownloadPhase.failed:
        return '下载失败';
      default:
        return '准备中';
    }
  }

  Widget _deltaInfo(BuildContext context) {
    final scheme = context.scheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withOpacity(0.14)),
      ),
      child: Row(
        children: [
          Icon(Icons.call_split_rounded, size: 16, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '差分更新：只下载 $_deltaFileCount 个变更文件（${HashUtils.sizeText(_deltaBytes)}）',
              style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lineInfo(BuildContext context) {
    final scheme = context.scheme;
    final line = _status.lineName.isEmpty ? '正在选择线路' : _status.lineName;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withOpacity(0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.oc.hairline),
      ),
      child: Row(
        children: [
          Icon(
            _status.phase == DownloadPhase.downloading ? Icons.cloud_download_rounded : Icons.lan_rounded,
            size: 16,
            color: scheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _status.lineCount > 0 ? '$line（第 ${_status.lineIndex}/${_status.lineCount} 条线路）' : line,
              style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (_status.phase == DownloadPhase.downloading)
            Text(
              '可断点续传',
              style: context.texts.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  Widget _modeSwitch(BuildContext context) {
    return OcCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: _modeTile(
              context,
              title: '差分更新',
              caption: '${_deltaFileCount} 个文件 · ${HashUtils.sizeText(_deltaBytes)}',
              selected: _useDelta,
              onTap: () {
                if (_busy) return;
                setState(() => _useDelta = true);
                _start();
              },
            ),
          ),
          Expanded(
            child: _modeTile(
              context,
              title: '完整下载',
              caption: widget.manifest.sizeText,
              selected: !_useDelta,
              onTap: () {
                if (_busy) return;
                setState(() => _useDelta = false);
                _start();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeTile(
    BuildContext context, {
    required String title,
    required String caption,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = context.scheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                  size: 15,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: context.texts.labelLarge?.copyWith(
                    color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(left: 21),
              child: Text(
                caption,
                style: context.texts.labelSmall?.copyWith(
                  color: (selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant)
                      .withOpacity(0.75),
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _queueCard(BuildContext context) {
    final lines = widget.manifest.channels.where((c) => c.url.isNotEmpty).toList();
    if (lines.isEmpty) return const SizedBox.shrink();
    final scheme = context.scheme;
    return OcCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.format_list_numbered_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 8),
              Text('下载线路队列', style: context.texts.titleSmall),
              const Spacer(),
              Text(
                '失败自动切换',
                style: context.texts.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...List.generate(lines.length, (i) {
            final line = lines[i];
            final active = _status.lineId == line.id;
            final passed = _status.lineIndex > i + 1;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active
                          ? scheme.primary.withOpacity(0.16)
                          : scheme.surfaceContainerHigh.withOpacity(0.7),
                    ),
                    child: active
                        ? SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: scheme.primary,
                            ),
                          )
                        : Text(
                            '${i + 1}',
                            style: context.texts.labelSmall?.copyWith(fontSize: 9),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      line.name,
                      style: context.texts.bodySmall?.copyWith(
                        color: active ? scheme.onSurface : scheme.onSurfaceVariant,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (passed)
                    Icon(Icons.check_rounded, size: 13, color: scheme.onSurfaceVariant.withOpacity(0.5))
                  else if (active)
                    Text('使用中', style: context.texts.labelSmall?.copyWith(color: scheme.primary))
                  else
                    Text('排队', style: context.texts.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _tips(BuildContext context) {
    final scheme = context.scheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.verified_user_outlined, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '下载完成后会自动执行 SHA-256 校验；校验或解压失败会删除临时文件并保留重试入口。'
            '已下载的部分会保留，可断点续传。',
            style: context.texts.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.6,
            ),
          ),
        ),
      ],
    );
  }
}
