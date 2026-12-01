import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_paths.dart';
import '../core/app_settings.dart';
import '../core/app_theme.dart';
import '../core/audio_controller.dart';
import '../core/hash_utils.dart';
import '../core/native_bridge.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/update_service.dart';
import 'download_page.dart';
import 'update_gate.dart';
import 'update_notes_page.dart';

/// 资源管理：当前版本、在线下载、手动导入、版本回滚、多线路。
class ResourceManagePage extends StatefulWidget {
  const ResourceManagePage({super.key, this.notice});

  /// 下载失败后固定展示的提示文案。
  final String? notice;

  @override
  State<ResourceManagePage> createState() => _ResourceManagePageState();
}

class _ResourceManagePageState extends State<ResourceManagePage> {
  UpdateManifest? _manifest;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshManifest());
  }

  Future<void> _refreshManifest() async {
    setState(() => _loading = true);
    final result = await UpdateService.instance.check();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _manifest = result.manifest;
      _error = result.outcome == CheckOutcome.networkError ? result.message : null;
    });
  }

  Future<void> _checkUpdate() async {
    await UpdateGate.manualCheck(context);
    if (mounted) await _refreshManifest();
  }

  Future<void> _importZip() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = await NativeBridge.instance.pickFile();
      if (path == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: OcLoading(label: '正在校验并导入资源包')),
      );
      final result = await ResourceRepository.instance.installZip(File(path), origin: 'import');
      if (!mounted) return;
      Navigator.of(context).pop();
      if (result.ok) {
        await _refreshManifest();
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: Icon(Icons.check_circle_rounded, color: Colors.green.shade500, size: 36),
            title: const Text('导入成功'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '资源包版本 v${result.version}',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text('全应用的部件、剧情、日记与关卡已刷新。', textAlign: TextAlign.center),
                if (result.warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    result.warnings.join('\n'),
                    style: Theme.of(ctx).textTheme.labelSmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('好'),
              ),
            ],
          ),
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: Icon(Icons.report_gmailerrorred_rounded, color: Colors.orange.shade700, size: 36),
            title: const Text('导入失败'),
            content: Text(result.message, textAlign: TextAlign.center),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('知道了')),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rollback() async {
    final repo = ResourceRepository.instance;
    final prev = repo.previous;
    if (prev == null) {
      showToast(context, '还没有可以回滚的历史版本', error: true);
      return;
    }
    final ok = await showOcConfirm(
      context,
      title: '回滚到 v${prev.packVersion}？',
      message: '当前版本 v${repo.current?.packVersion} 会被保留，随时可以再切回来。'
          '回滚后应用会立刻使用旧版本的部件、剧情与关卡。',
      confirmText: '确认回滚',
      icon: Icons.history_rounded,
    );
    if (!ok) return;
    final result = await repo.rollback();
    if (!mounted) return;
    if (result.ok) {
      await AudioController.instance.playBgm(repo.pack?.bgmPath('main'), restart: true);
      if (!mounted) return;
      showToast(context, result.message);
      await _refreshManifest();
    } else {
      showToast(context, result.message, error: true);
    }
  }

  Future<void> _verify() async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: OcLoading(label: '正在校验资源完整性')),
    );
    final report = await ResourceRepository.instance.verifyAll();
    if (!mounted) return;
    Navigator.of(context).pop();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          report.ok ? Icons.verified_rounded : Icons.warning_amber_rounded,
          color: report.ok ? Colors.green.shade500 : Colors.orange.shade700,
          size: 36,
        ),
        title: Text(report.ok ? '校验通过' : '资源存在问题'),
        content: Text(
          report.problems.isEmpty
              ? report.summary
              : '${report.summary}\n\n${report.problems.take(8).join('\n')}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('关闭')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ResourceRepository.instance;
    final pack = repo.pack;
    final current = repo.current;

    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refreshManifest,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                OcAppBar(
                  title: '资源管理',
                  subtitle: current == null ? '未安装资源包' : '当前 v${current.packVersion}',
                  actions: [
                    IconButton(
                      onPressed: _checkUpdate,
                      icon: const Icon(Icons.sync_rounded),
                      tooltip: '检查更新',
                    ),
                  ],
                ),
                if (widget.notice != null) _noticeBanner(context, widget.notice!),
                if (_error != null) _offlineBanner(context, _error!),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: _currentCard(context, current, pack),
                ),
                const SectionHeader(title: '操作', caption: '全部离线可用，除在线下载'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _action(
                              context,
                              icon: Icons.cloud_download_rounded,
                              title: '在线下载',
                              subtitle: _manifest == null ? '需要联网' : 'v${_manifest!.packVersion}',
                              onTap: () {
                                final m = _manifest;
                                if (m == null) {
                                  showToast(context, '无法获取清单，请检查网络或服务器地址', error: true);
                                  return;
                                }
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => DownloadPage(manifest: m)),
                                ).then((_) => _refreshManifest());
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _action(
                              context,
                              icon: Icons.file_upload_outlined,
                              title: '手动导入',
                              subtitle: '选择 ZIP 资源包',
                              onTap: _importZip,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _action(
                              context,
                              icon: Icons.history_rounded,
                              title: '版本回滚',
                              subtitle: repo.previous == null ? '暂无历史版本' : 'v${repo.previous!.packVersion}',
                              onTap: _rollback,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _action(
                              context,
                              icon: Icons.fact_check_outlined,
                              title: '完整性校验',
                              subtitle: '全量 SHA-256',
                              onTap: _verify,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _action(
                              context,
                              icon: Icons.receipt_long_rounded,
                              title: '下载日志',
                              subtitle: '导出失败记录',
                              onTap: () async {
                                final path = await DownloadLog.export();
                                if (path == null) {
                                  if (context.mounted) {
                                    showToast(context, '导出失败', error: true);
                                  }
                                  return;
                                }
                                await NativeBridge.instance.shareFile(path,
                                    mime: 'text/plain', title: '下载日志');
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _action(
                              context,
                              icon: Icons.link_rounded,
                              title: '服务器地址',
                              subtitle: '自定义 manifest',
                              onTap: () => _editServer(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: '下载线路', caption: '由 manifest 下发，不在应用内写死'),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: OcLoading(label: '正在读取清单'),
                  )
                else if (_manifest == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: OcCard(
                      child: Row(
                        children: [
                          Icon(Icons.cloud_off_rounded, color: context.scheme.onSurfaceVariant),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '暂时读不到线路列表。\n${_error ?? '请检查网络连接'}',
                              style: context.texts.bodySmall?.copyWith(
                                color: context.scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _linesCard(context, _manifest!),
                  ),
                if (repo.previous != null) ...[
                  const SectionHeader(title: '上一个版本', caption: '保留在本机，可随时回滚'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _previousCard(context, repo.previous!),
                  ),
                ],
                const SectionHeader(title: '存储位置'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: OcCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '资源包解压在应用的永久目录，不占用系统缓存；'
                          '系统清理缓存不会影响已安装的资源。',
                          style: context.texts.bodySmall?.copyWith(
                            color: context.scheme.onSurfaceVariant,
                            height: 1.65,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SelectableText(
                          AppPaths.instance.packs,
                          style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: OcListTile(
                    icon: Icons.article_outlined,
                    title: '更新说明',
                    subtitle: '查看本版本与历史更新内容',
                    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const UpdateNotesPage()),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _noticeBanner(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.scheme.errorContainer.withOpacity(0.55),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.scheme.error.withOpacity(0.2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: context.scheme.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: context.texts.bodySmall?.copyWith(
                  color: context.scheme.onErrorContainer,
                  height: 1.55,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _offlineBanner(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.scheme.surfaceContainerHigh.withOpacity(0.7),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 16, color: context.scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: context.texts.labelSmall?.copyWith(color: context.scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _currentCard(BuildContext context, InstallRecord? current, pack) {
    final scheme = context.scheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [context.oc.heroStart, context.oc.heroEnd],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      current == null ? '尚未安装资源包' : '资源包 v${current.packVersion}',
                      style: context.texts.titleMedium?.copyWith(color: Colors.white),
                    ),
                    Text(
                      current == null ? '去下面的在线下载或手动导入' : pack?.name ?? 'OC屋 资源包',
                      style: context.texts.labelSmall?.copyWith(
                        color: Colors.white.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
              if (current != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '格式 v${current.formatVersion}',
                    style: context.texts.labelSmall?.copyWith(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 9.5,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _darkStat(context, '部件', '${pack?.parts.length ?? 0}'),
              _darkStat(context, '剧情', '${pack?.chapters.length ?? 0} 章'),
              _darkStat(context, '关卡', '${pack?.levels.length ?? 0}'),
              _darkStat(context, '日记', '${pack?.diary.length ?? 0} 篇'),
            ],
          ),
          if (current != null) ...[
            const SizedBox(height: 14),
            Text(
              '安装于 ${_dateText(current.installedAt)} · ${HashUtils.sizeText(current.totalBytes)} · ${current.files.length} 文件',
              style: context.texts.labelSmall?.copyWith(
                color: Colors.white.withOpacity(0.5),
                fontSize: 9.5,
              ),
            ),
          ],
          if (scheme.brightness == Brightness.dark) const SizedBox.shrink(),
        ],
      ),
    );
  }

  Widget _darkStat(BuildContext context, String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: context.texts.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            style: context.texts.labelSmall?.copyWith(
              color: Colors.white.withOpacity(0.5),
              fontSize: 9.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _previousCard(BuildContext context, InstallRecord prev) {
    return OcCard(
      child: Row(
        children: [
          Icon(Icons.history_rounded, size: 18, color: context.scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('v${prev.packVersion}', style: context.texts.titleSmall),
                Text(
                  '${_dateText(prev.installedAt)} · ${HashUtils.sizeText(prev.totalBytes)}',
                  style: context.texts.labelSmall?.copyWith(
                    color: context.scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: _rollback, child: const Text('回滚')),
        ],
      ),
    );
  }

  Widget _linesCard(BuildContext context, UpdateManifest manifest) {
    final lines = manifest.allLines;
    if (lines.isEmpty) {
      return OcCard(child: Text('清单里没有配置任何线路。', style: context.texts.bodySmall));
    }
    return OcCard(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      child: Column(
        children: [
          for (final line in lines)
            OcListTile(
              icon: line.isPan ? Icons.cloud_outlined : Icons.public_rounded,
              title: line.name,
              subtitle: line.isPan
                  ? (line.available ? '网盘线路 · 点击用浏览器打开' : '本下载通道没有开放哦～')
                  : '直连线路 · 应用内下载',
              tone: line.available ? null : context.scheme.onSurfaceVariant,
              trailing: Icon(
                line.available ? Icons.open_in_new_rounded : Icons.block_rounded,
                size: 15,
                color: context.scheme.onSurfaceVariant,
              ),
              onTap: () => _openLine(context, line),
            ),
        ],
      ),
    );
  }

  Future<void> _openLine(BuildContext context, DownloadChannel line) async {
    if (!line.available) {
      showToast(context, '本下载通道没有开放哦～', icon: Icons.do_not_disturb_on_outlined);
      return;
    }
    if (line.isPan) {
      final ok = await NativeBridge.instance.openUrl(line.url);
      if (!ok && context.mounted) {
        showToast(context, '没有可用的浏览器打开这条线路', error: true);
      }
      return;
    }
    final manifest = _manifest;
    if (manifest == null) return;
    if (context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DownloadPage(manifest: manifest)),
      ).then((_) => _refreshManifest());
    }
  }

  Future<void> _editServer(BuildContext context) async {
    final settings = AppSettings.instance;
    final controller = TextEditingController(text: settings.serverUrl);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('资源服务器地址'),
        content: TextField(
          controller: controller,
          maxLines: 2,
          minLines: 1,
          decoration: const InputDecoration(
            labelText: 'manifest.json 地址',
            hintText: 'https://example.com/manifest.json',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await settings.update(() => settings.serverUrl = result);
    await _refreshManifest();
    if (mounted) showToast(context, '服务器地址已更新');
  }

  Widget _action(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        decoration: BoxDecoration(
          color: context.scheme.surfaceContainerLow.withOpacity(context.isDark ? 0.66 : 0.9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.oc.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 21, color: context.scheme.primary),
            const SizedBox(height: 10),
            Text(title, style: context.texts.titleSmall),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.labelSmall?.copyWith(
                color: context.scheme.onSurfaceVariant,
                fontSize: 9.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dateText(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }
}
