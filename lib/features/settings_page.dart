import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_settings.dart';
import '../core/app_theme.dart';
import '../core/audio_controller.dart';
import '../core/crash_reporter.dart';
import '../core/native_bridge.dart';
import '../core/ui.dart';
import '../data/reader_store.dart';
import '../data/repository.dart';
import 'resource_manage_page.dart';
import 'update_notes_page.dart';

/// 设置页：音量、资源、服务器地址、QQ群、日志导出、更新说明。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final AppSettings _settings = AppSettings.instance;

  @override
  Widget build(BuildContext context) {
    final repo = ResourceRepository.instance;
    final pack = repo.pack;
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(0, 0, 0, widget.embedded ? 96 : 30),
            children: [
              OcAppBar(
                title: '设置',
                showBack: !widget.embedded,
                subtitle: '音量 · 资源 · 阅读 · 关于',
              ),
              const SectionHeader(title: '声音', caption: '全局生效'),
              OcCard(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    SwitchListTile(
                      value: _settings.masterSound,
                      onChanged: (v) async {
                        await _settings.update(() => _settings.masterSound = v);
                        await AudioController.instance.applyVolumes();
                        setState(() {});
                      },
                      secondary: Icon(
                        _settings.masterSound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                      ),
                      title: const Text('总音量'),
                      subtitle: Text(_settings.masterSound ? '声音已开启' : '全部静音'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    Divider(color: context.oc.hairline),
                    SwitchListTile(
                      value: _settings.sfxEnabled,
                      onChanged: _settings.masterSound
                          ? (v) async {
                              await _settings.update(() => _settings.sfxEnabled = v);
                              await AudioController.instance.applyVolumes();
                              setState(() {});
                            }
                          : null,
                      secondary: const Icon(Icons.graphic_eq_rounded),
                      title: const Text('音效'),
                      subtitle: const Text('按钮、跳跃、金币、通关提示音'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    Divider(color: context.oc.hairline),
                    _sliderRow(
                      context,
                      icon: Icons.music_note_rounded,
                      label: '背景音乐音量',
                      value: _settings.bgmVolume,
                      enabled: _settings.masterSound,
                      onChanged: (v) async {
                        await _settings.update(() => _settings.bgmVolume = v);
                        await AudioController.instance.applyVolumes();
                        setState(() {});
                      },
                    ),
                    _sliderRow(
                      context,
                      icon: Icons.volume_down_rounded,
                      label: '音效音量',
                      value: _settings.sfxVolume,
                      enabled: _settings.masterSound && _settings.sfxEnabled,
                      onChanged: (v) async {
                        await _settings.update(() => _settings.sfxVolume = v);
                        await AudioController.instance.applyVolumes();
                        setState(() {});
                      },
                    ),
                  ],
                ),
              ),
              SectionHeader(title: '资源', caption: pack == null ? '未安装' : 'v${pack.packVersion}'),
              OcCard(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    OcListTile(
                      icon: Icons.sd_storage_rounded,
                      title: '资源管理',
                      subtitle: pack == null
                          ? '还没有安装资源包'
                          : 'v${pack.packVersion} · ${pack.parts.length} 部件 · ${pack.levels.length} 关卡',
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const ResourceManagePage()))
                          .then((_) => setState(() {})),
                    ),
                    Divider(color: context.oc.hairline, indent: 16, endIndent: 16),
                    OcListTile(
                      icon: Icons.link_rounded,
                      title: '自定义资源服务器',
                      subtitle: _settings.serverUrl,
                      trailing: const Icon(Icons.edit_outlined, size: 17),
                      onTap: () => _editServer(context),
                    ),
                    Divider(color: context.oc.hairline, indent: 16, endIndent: 16),
                    OcListTile(
                      icon: Icons.fact_check_outlined,
                      title: '资源完整性校验',
                      subtitle: '逐个文件比对大小与 SHA-256',
                      onTap: () => _verify(context),
                    ),
                    Divider(color: context.oc.hairline, indent: 16, endIndent: 16),
                    OcListTile(
                      icon: Icons.receipt_long_rounded,
                      title: '导出下载失败日志',
                      subtitle: '排查网络与线路问题',
                      onTap: () => _exportDownloadLog(context),
                    ),
                  ],
                ),
              ),
              const SectionHeader(title: '阅读', caption: '主线剧情与 OC 日记'),
              OcCard(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _sliderRow(
                      context,
                      icon: Icons.format_size_rounded,
                      label: '正文字号',
                      value: (_settings.readerFontSize - 15) / 13,
                      enabled: true,
                      labelValue: '${_settings.readerFontSize.round()}',
                      onChanged: (v) async {
                        await _settings.update(() => _settings.readerFontSize = 15 + v * 13);
                        setState(() {});
                      },
                    ),
                    SwitchListTile(
                      value: _settings.readerDark,
                      onChanged: (v) async {
                        await _settings.update(() => _settings.readerDark = v);
                        setState(() {});
                      },
                      secondary: const Icon(Icons.dark_mode_outlined),
                      title: const Text('夜间深色阅读'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _settings.readerBackup,
                      onChanged: (v) async {
                        await _settings.update(() => _settings.readerBackup = v);
                        if (v) {
                          showToast(context, '已开启进度备份，之后的阅读进度会自动保存');
                        }
                        setState(() {});
                      },
                      secondary: const Icon(Icons.backup_outlined),
                      title: const Text('阅读进度备份'),
                      subtitle: Text(
                        _settings.readerBackup ? '关闭后不再写入新进度' : '当前不会保存新的阅读进度',
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                    OcListTile(
                      icon: Icons.ios_share_rounded,
                      title: '导出阅读备份',
                      subtitle: '书签与进度导出为 JSON，可换机迁移',
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () => _exportReadingBackup(context),
                    ),
                  ],
                ),
              ),
              const SectionHeader(title: '支持与诊断', caption: '出问题时先看这里'),
              OcCard(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    OcListTile(
                      icon: Icons.groups_rounded,
                      title: '官方 QQ 群',
                      subtitle: '859142738 · 点击复制群号',
                      trailing: const Icon(Icons.copy_rounded, size: 16),
                      onTap: () async {
                        await Clipboard.setData(const ClipboardData(text: '859142738'));
                        if (context.mounted) {
                          showToast(context, '群号 859142738 已复制，去 QQ 粘贴搜索吧');
                        }
                      },
                    ),
                    Divider(color: context.oc.hairline, indent: 16, endIndent: 16),
                    OcListTile(
                      icon: Icons.bug_report_outlined,
                      title: '崩溃日志',
                      subtitle: '本地保存，可一键导出',
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () => _showCrashLog(context),
                    ),
                    Divider(color: context.oc.hairline, indent: 16, endIndent: 16),
                    OcListTile(
                      icon: Icons.new_releases_outlined,
                      title: '更新说明',
                      subtitle: '应用版本与资源包变更记录',
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const UpdateNotesPage()),
                      ),
                    ),
                  ],
                ),
              ),
              const SectionHeader(title: '关于'),
              OcCard(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('OC屋', style: context.texts.titleMedium),
                        const SizedBox(width: 8),
                        const Pill(text: 'v1.0.0', dense: true),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '应用本体只是壳：角色部件、骨骼、关卡、剧情、日记与音频全部托管在云端资源包，'
                      '通过 manifest.json 动态更新。',
                      style: context.texts.bodySmall?.copyWith(
                        color: context.scheme.onSurfaceVariant,
                        height: 1.7,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        const Pill(text: 'GPL-3.0', icon: Icons.code_rounded, dense: true),
                        const Pill(text: 'Flutter · Material 3', icon: Icons.flutter_dash_rounded, dense: true),
                        Pill(
                          text: 'Android ${NativeBridge.instance.sdkInt}+',
                          icon: Icons.android_rounded,
                          dense: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '数据全部保存在应用永久目录，不写入临时缓存。卸载应用会一并删除这些数据。',
                      style: context.texts.labelSmall?.copyWith(
                        color: context.scheme.onSurfaceVariant.withOpacity(0.8),
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sliderRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required double value,
    required bool enabled,
    required ValueChanged<double> onChanged,
    String? labelValue,
  }) {
    final scheme = context.scheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(icon, size: 20, color: enabled ? scheme.onSurfaceVariant : scheme.onSurfaceVariant.withOpacity(0.4)),
          const SizedBox(width: 14),
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: context.texts.bodyMedium?.copyWith(
                color: enabled ? null : scheme.onSurfaceVariant.withOpacity(0.5),
              ),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(0.0, 1.0),
              onChanged: enabled ? onChanged : null,
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              labelValue ?? '${(value * 100).round()}',
              textAlign: TextAlign.right,
              style: context.texts.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editServer(BuildContext context) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _ServerDialog(initial: _settings.serverUrl),
    );
    if (result == null) return;
    await _settings.update(() => _settings.serverUrl = result);
    if (!mounted) return;
    setState(() {});
    showToast(context, '资源服务器地址已更新');
  }

  Future<void> _verify(BuildContext context) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: OcLoading(label: '正在逐个校验文件')),
    );
    final report = await ResourceRepository.instance.verifyAll();
    if (!mounted) return;
    Navigator.of(context).pop();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          report.ok ? Icons.verified_rounded : Icons.report_gmailerrorred_rounded,
          color: report.ok ? Colors.green.shade500 : Colors.orange.shade700,
          size: 36,
        ),
        title: Text(report.ok ? '资源完整' : '发现异常'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(report.summary),
            if (report.problems.isNotEmpty) ...[
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: report.problems
                        .take(12)
                        .map((p) => Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text('· $p', style: const TextStyle(fontSize: 12)),
                            ))
                        .toList(),
                  ),
                ),
              ),
              if (report.problems.length > 12)
                Text('… 还有 ${report.problems.length - 12} 项', style: const TextStyle(fontSize: 12)),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('关闭')),
          if (!report.ok)
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ResourceManagePage()),
                );
              },
              child: const Text('去修复'),
            ),
        ],
      ),
    );
  }

  Future<void> _exportDownloadLog(BuildContext context) async {
    final path = await DownloadLog.export();
    if (!mounted) return;
    if (path == null) {
      showToast(context, '导出失败，请稍后重试', error: true);
      return;
    }
    final shared = await NativeBridge.instance.shareFile(
      path,
      mime: 'text/plain',
      title: '下载失败日志',
    );
    if (!mounted) return;
    showToast(context, shared ? '日志已导出，选择应用即可发送' : '日志已保存：$path');
  }

  Future<void> _exportReadingBackup(BuildContext context) async {
    final path = await ReaderStore.instance.exportBackup();
    if (!mounted) return;
    if (path == null) {
      showToast(context, '导出失败', error: true);
      return;
    }
    final shared = await NativeBridge.instance.shareFile(
      path,
      mime: 'application/json',
      title: '阅读备份',
    );
    if (!mounted) return;
    showToast(context, shared ? '阅读备份已导出' : '备份已保存：$path');
  }

  Future<void> _showCrashLog(BuildContext context) async {
    final text = await CrashReporter.read();
    if (!mounted) return;
    showOcSheet<void>(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text('崩溃日志', style: context.texts.titleLarge),
                const Spacer(),
                TextButton.icon(
                  onPressed: () async {
                    final path = await CrashReporter.export();
                    if (path == null) return;
                    if (!context.mounted) return;
                    await NativeBridge.instance.shareFile(
                      path,
                      mime: 'text/plain',
                      title: 'OC屋 崩溃日志',
                    );
                  },
                  icon: const Icon(Icons.ios_share_rounded, size: 16),
                  label: const Text('导出'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 380),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  text,
                  style: const TextStyle(fontSize: 11, height: 1.6, fontFamily: 'monospace'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OcSecondaryButton(
                    label: '清空日志',
                    icon: Icons.delete_outline_rounded,
                    onPressed: () async {
                      await CrashReporter.clear();
                      if (context.mounted) {
                        Navigator.of(context).pop();
                        showToast(context, '崩溃日志已清空');
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.initial});

  final String initial;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);
  String? _testResult;
  bool _testing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final url = _controller.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      setState(() => _testResult = '地址必须以 http:// 或 https:// 开头');
      return;
    }
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final normalised = url.endsWith('.json')
        ? url
        : (url.endsWith('/') ? '${url}manifest.json' : '$url/manifest.json');
    final result = await UpdateServiceProxy.check(normalised);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('自定义资源服务器'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(
              hintText: 'https://example.com/manifest.json',
              labelText: 'manifest 地址',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '支持任意静态托管的 manifest.json。留空将使用官方线路。',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          if (_testResult != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _testResult!.startsWith('连接成功')
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  size: 15,
                  color: _testResult!.startsWith('连接成功') ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(_testResult!, style: const TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _testing ? null : _test,
          child: _testing
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('测试连接'),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 只做一次探测的轻量代理，避免对话框直接依赖更新服务细节。
class UpdateServiceProxy {
  static Future<String> check(String url) async {
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close().timeout(const Duration(seconds: 12));
      final body = await utf8.decodeStream(response);
      client.close(force: true);
      if (response.statusCode != 200) {
        return '连接失败：HTTP ${response.statusCode}';
      }
      if (!body.contains('packVersion')) {
        return '连接成功，但返回内容不像是 manifest.json';
      }
      return '连接成功，清单可正常读取';
    } catch (e) {
      return '连接失败：$e';
    }
  }
}
