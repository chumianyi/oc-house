import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/update_service.dart';

/// 应用内更新说明页面。
class UpdateNotesPage extends StatefulWidget {
  const UpdateNotesPage({super.key});

  @override
  State<UpdateNotesPage> createState() => _UpdateNotesPageState();
}

class _UpdateNotesPageState extends State<UpdateNotesPage> {
  UpdateManifest? _manifest;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await UpdateService.instance.check();
    if (!mounted) return;
    setState(() {
      _manifest = result.manifest;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ResourceRepository.instance;
    final current = repo.current;
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 28),
            children: [
              const OcAppBar(title: '更新说明', subtitle: '应用版本与资源包变更'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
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
                          Text(
                            'OC屋 v1.0.0',
                            style: context.texts.headlineSmall?.copyWith(color: Colors.white),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '首个正式版',
                              style: context.texts.labelSmall?.copyWith(
                                color: Colors.white.withOpacity(0.85),
                                fontSize: 9.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '这个版本把整个屋子搭好了：400 件云端部件、2D 骨骼待机动画、10 个跑酷关卡、'
                        '6 章主线剧情与可随资源更新的 OC 日记。',
                        style: context.texts.bodySmall?.copyWith(
                          color: Colors.white.withOpacity(0.72),
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SectionHeader(title: '本版内容', caption: 'v1.0.0'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OcCard(
                  child: Column(
                    children: const [
                      _NoteRow('换装系统', '10 个维度、400 件部件、实时预览、随机搭配、收藏、撤销重做'),
                      _NoteRow('骨骼动画', '待机呼吸、重心摆动、头发相位滞后，骨骼可独立预览'),
                      _NoteRow('跑酷', '10 关梯度难度，摇杆 + 跳跃，计时与本地排行榜'),
                      _NoteRow('阅读器', '电子书分页、章节背景、字号、夜间、书签、进度备份'),
                      _NoteRow('资源系统', '差分更新、断点续传、多线路切换、SHA-256 校验、一键回滚'),
                      _NoteRow('兜底', '断网、下载失败、资源损坏均有明确提示与恢复入口'),
                    ],
                  ),
                ),
              ),
              if (!_loading && _manifest != null) ...[
                SectionHeader(
                  title: '资源包 v${_manifest!.packVersion}',
                  caption: _manifest!.releaseDate,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: OcCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Pill(text: _manifest!.sizeText, icon: Icons.data_usage_rounded, dense: true),
                            const SizedBox(width: 8),
                            if (_manifest!.force)
                              const Pill(text: '强制更新', color: Color(0xFFC9563F), dense: true),
                            const Spacer(),
                            Text(
                              '${_manifest!.files.length} 个文件',
                              style: context.texts.labelSmall?.copyWith(
                                color: context.scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _manifest!.notes.isEmpty ? '本次更新没有附加说明。' : _manifest!.notes,
                          style: context.texts.bodySmall?.copyWith(height: 1.75),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'SHA-256 ${_manifest!.sha256}',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontFamily: 'monospace',
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SectionHeader(title: '当前本地版本', caption: '已安装'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OcCard(
                  child: current == null
                      ? Text(
                          '还没有安装资源包。',
                          style: context.texts.bodySmall?.copyWith(
                            color: context.scheme.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'v${current.packVersion}',
                                  style: context.texts.titleMedium,
                                ),
                                const SizedBox(width: 8),
                                Pill(text: '格式 v${current.formatVersion}', dense: true),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '安装于 ${current.installedAt.replaceFirst('T', ' ').split('.').first} · '
                              '${current.files.length} 个文件',
                              style: context.texts.labelSmall?.copyWith(
                                color: context.scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.code_rounded, size: 14, color: context.scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'OC屋 以 GPL-3.0 协议开源。应用本体不内置任何美术与剧情资源，'
                        '所有内容均由云端资源包提供并可在不更新 APK 的情况下替换。',
                        style: context.texts.labelSmall?.copyWith(
                          color: context.scheme.onSurfaceVariant,
                          height: 1.65,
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

class _NoteRow extends StatelessWidget {
  const _NoteRow(this.title, this.body);

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 6, right: 10),
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: context.scheme.primary,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(
            width: 62,
            child: Text(
              title,
              style: context.texts.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Text(
              body,
              style: context.texts.bodySmall?.copyWith(
                color: context.scheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
