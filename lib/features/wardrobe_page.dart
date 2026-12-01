import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_paths.dart';
import '../core/app_theme.dart';
import '../core/native_bridge.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/pack.dart';
import '../data/repository.dart';
import '../data/skins_store.dart';
import '../render/oc_avatar.dart';
import '../render/oc_look.dart';
import '../render/oc_thumb.dart';
import 'customize_page.dart';

/// 皮肤柜：所有保存过的 OC 造型。
class WardrobePage extends StatefulWidget {
  const WardrobePage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<WardrobePage> createState() => _WardrobePageState();
}

class _WardrobePageState extends State<WardrobePage> {
  ResourcePack? get _pack => ResourceRepository.instance.pack;

  @override
  Widget build(BuildContext context) {
    final skins = SkinsStore.instance.sorted;
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              OcAppBar(
                title: '皮肤柜',
                subtitle: '${skins.length} 套造型 · 长按可设为默认',
                showBack: !widget.embedded,
                actions: [
                  IconButton(
                    onPressed: _pack == null
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const CustomizePage()),
                            ).then((_) => setState(() {})),
                    icon: const Icon(Icons.add_rounded),
                    tooltip: '新建造型',
                  ),
                ],
              ),
              Expanded(
                child: skins.isEmpty
                    ? OcEmpty(
                        icon: Icons.checkroom_rounded,
                        title: '皮肤柜还是空的',
                        message: '去定制一只属于你的 OC 吧。\n挑好眼睛、头发和衣服，保存后会出现在这里。',
                        action: SizedBox(
                          width: 220,
                          child: OcPrimaryButton(
                            label: '开始定制',
                            icon: Icons.auto_awesome_rounded,
                            onPressed: _pack == null
                                ? null
                                : () => Navigator.of(context).push(
                                      MaterialPageRoute(builder: (_) => const CustomizePage()),
                                    ),
                          ),
                        ),
                      )
                    : GridView.builder(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, widget.embedded ? 90 : 24),
                        physics: const BouncingScrollPhysics(),
                        itemCount: skins.length,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.62,
                        ),
                        itemBuilder: (context, index) {
                          final skin = skins[index];
                          return _SkinCard(
                            skin: skin,
                            look: _lookOf(skin),
                            onTap: () => _openPreview(skin),
                            onLongPress: () => _setDefault(skin),
                            onMenu: () => _showActions(skin),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  OcLook _lookOf(SkinSpec skin) {
    final pack = _pack;
    if (pack == null) return OcLook(const {});
    return OcLook.fromSelection(
      SkinsStore.instance.sanitize(skin.selection, pack),
      pack,
    );
  }

  Future<void> _setDefault(SkinSpec skin) async {
    await SkinsStore.instance.setDefault(skin);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    showToast(context, '「${skin.name}」已设为默认皮肤', icon: Icons.check_circle_rounded);
    setState(() {});
  }

  void _openPreview(SkinSpec skin) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _SkinPreviewPage(skin: skin, look: _lookOf(skin)),
    )).then((_) => setState(() {}));
  }

  void _showActions(SkinSpec skin) {
    showOcSheet<void>(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(skin.name, style: context.texts.titleLarge),
                  ),
                  if (skin.isDefault)
                    const Pill(text: '默认', icon: Icons.push_pin_rounded, dense: true),
                ],
              ),
            ),
            OcListTile(
              icon: Icons.push_pin_rounded,
              title: '设为默认皮肤',
              subtitle: '主界面展示与跑酷角色都会使用它',
              onTap: () async {
                Navigator.of(context).pop();
                await _setDefault(skin);
              },
            ),
            OcListTile(
              icon: Icons.drive_file_rename_outline_rounded,
              title: '重命名',
              onTap: () async {
                Navigator.of(context).pop();
                final name = await showOcInput(context, title: '重命名造型', initial: skin.name);
                if (name == null || name.isEmpty) return;
                await SkinsStore.instance.rename(skin, name);
                if (mounted) setState(() {});
              },
            ),
            OcListTile(
              icon: Icons.copy_rounded,
              title: '复制一套',
              subtitle: '在原造型基础上继续改',
              onTap: () async {
                Navigator.of(context).pop();
                await SkinsStore.instance.duplicate(skin);
                if (mounted) {
                  setState(() {});
                  showToast(context, '已复制一套造型');
                }
              },
            ),
            OcListTile(
              icon: Icons.ios_share_rounded,
              title: '导出立绘',
              subtitle: '透明背景 PNG，可直接分享',
              onTap: () async {
                Navigator.of(context).pop();
                await _exportImage(skin);
              },
            ),
            OcListTile(
              icon: Icons.delete_outline_rounded,
              title: '删除',
              tone: context.scheme.error,
              onTap: () async {
                Navigator.of(context).pop();
                final ok = await showOcConfirm(
                  context,
                  title: '删除「${skin.name}」？',
                  message: '删除后无法恢复，但已经导出的图片和模型文件不受影响。',
                  confirmText: '删除',
                  danger: true,
                  icon: Icons.delete_outline_rounded,
                );
                if (!ok) return;
                await SkinsStore.instance.remove(skin);
                if (mounted) setState(() {});
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportImage(SkinSpec skin) async {
    final bytes = await OcExporter.renderPng(_lookOf(skin), width: 1000, height: 1666);
    if (bytes == null) {
      if (mounted) showToast(context, '导出失败：渲染出错', error: true);
      return;
    }
    try {
      final dir = Directory(AppPaths.instance.exports);
      await dir.create(recursive: true);
      final file = File('${dir.path}/skin_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes, flush: true);
      final shared = await NativeBridge.instance.shareFile(
        file.path,
        mime: 'image/png',
        title: '分享 ${skin.name}',
        text: '来自 OC屋 的 OC 立绘',
      );
      if (mounted) {
        showToast(context, shared ? '已生成图片，选择应用即可分享' : '图片已保存：${file.path}');
      }
    } catch (e) {
      if (mounted) showToast(context, '导出失败：$e', error: true);
    }
  }
}

class _SkinCard extends StatelessWidget {
  const _SkinCard({
    required this.skin,
    required this.look,
    required this.onTap,
    required this.onLongPress,
    required this.onMenu,
  });

  final SkinSpec skin;
  final OcLook look;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final oc = context.oc;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.surfaceContainerLow,
              Color.lerp(scheme.surfaceContainerLow, oc.heroAccent, 0.18)!,
            ],
          ),
          border: Border.all(
            color: skin.isDefault ? scheme.primary.withOpacity(0.55) : oc.hairline,
            width: skin.isDefault ? 1.8 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: OcPainterProxy(look: look),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: skin.isDefault
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '默认',
                              style: context.texts.labelSmall?.copyWith(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: IconButton(
                      onPressed: onMenu,
                      icon: const Icon(Icons.more_vert_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 11),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest.withOpacity(0.6),
                border: Border(top: BorderSide(color: oc.hairline)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    skin.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_dateText(skin.createdAt)} · ${skin.partCount} 部件',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dateText(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }
}

/// 静态缩略图（不跑动画，列表滚动更省电）。
class OcPainterProxy extends StatelessWidget {
  const OcPainterProxy({super.key, required this.look});

  final OcLook look;

  @override
  Widget build(BuildContext context) {
    return OcAvatar(look: look, animate: false, preview: true, showShadow: false);
  }
}

class _SkinPreviewPage extends StatelessWidget {
  const _SkinPreviewPage({required this.skin, required this.look});

  final SkinSpec skin;
  final OcLook look;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final pack = ResourceRepository.instance.pack;
    final entries = look.parts.entries.toList();
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          child: Column(
            children: [
              OcAppBar(
                title: skin.name,
                subtitle: skin.isDefault ? '默认造型' : '已保存的造型',
                actions: [
                  IconButton(
                    onPressed: () async {
                      final name = await showOcInput(context, title: '重命名造型', initial: skin.name);
                      if (name == null || name.isEmpty) return;
                      await SkinsStore.instance.rename(skin, name);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
              Expanded(flex: 5, child: OcStage(look: look)),
              Expanded(
                flex: 4,
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: context.oc.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('当前部件', style: context.texts.titleSmall),
                          const Spacer(),
                          Pill(text: '${entries.length} 件', dense: true),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.separated(
                          itemCount: entries.length,
                          separatorBuilder: (_, __) => Divider(color: context.oc.hairline, height: 14),
                          itemBuilder: (context, i) {
                            final e = entries[i];
                            return Row(
                              children: [
                                SizedBox(
                                  width: 52,
                                  child: Text(
                                    e.key.label,
                                    style: context.texts.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    e.value.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.texts.bodySmall,
                                  ),
                                ),
                                if (pack != null && e.key == PartCategory.outfit)
                                  const Pill(text: '覆盖上下装', dense: true),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: OcSecondaryButton(
                        label: '调整',
                        icon: Icons.tune_rounded,
                        onPressed: pack == null
                            ? null
                            : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => CustomizePage(initialSelection: skin.selection),
                                  ),
                                ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OcPrimaryButton(
                        label: skin.isDefault ? '默认造型' : '设为默认',
                        icon: Icons.push_pin_rounded,
                        onPressed: skin.isDefault
                            ? null
                            : () async {
                                await SkinsStore.instance.setDefault(skin);
                                if (context.mounted) {
                                  showToast(context, '已设为默认皮肤');
                                  Navigator.of(context).pop();
                                }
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
}
