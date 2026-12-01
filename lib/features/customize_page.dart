import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_paths.dart';
import '../core/app_theme.dart';
import '../core/crash_reporter.dart';
import '../core/native_bridge.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/oc_model.dart';
import '../data/pack.dart';
import '../data/repository.dart';
import '../data/skins_store.dart';
import '../render/oc_avatar.dart';
import '../render/oc_look.dart';
import '../render/oc_thumb.dart';
import 'skeleton_preview_page.dart';

/// OC 定制：400 个云端部件的实时换装工作台。
class CustomizePage extends StatefulWidget {
  const CustomizePage({super.key, this.initialSelection});

  final Map<PartCategory, String>? initialSelection;

  @override
  State<CustomizePage> createState() => _CustomizePageState();
}

class _CustomizePageState extends State<CustomizePage> {
  late Map<PartCategory, String> _selection;
  PartCategory _category = PartCategory.hair;
  String _query = '';
  bool _favOnly = false;

  final List<Map<PartCategory, String>> _undo = [];
  final List<Map<PartCategory, String>> _redo = [];

  ResourcePack get _pack => ResourceRepository.instance.pack!;

  @override
  void initState() {
    super.initState();
    final skin = SkinsStore.instance.defaultSkin;
    final base = widget.initialSelection ??
        (skin == null ? SkinsStore.buildDefaultSelection(_pack) : skin.selection);
    _selection = SkinsStore.instance.sanitize(base, _pack);
  }

  OcLook get _look => OcLook.fromSelection(_selection, _pack);

  void _apply(PartCategory cat, String id) {
    if (_selection[cat] == id) return;
    _undo.add(Map<PartCategory, String>.from(_selection));
    if (_undo.length > 40) _undo.removeAt(0);
    _redo.clear();
    setState(() => _selection[cat] = id);
    HapticFeedback.lightImpact();
  }

  void _undoStep() {
    if (_undo.isEmpty) return;
    _redo.add(Map<PartCategory, String>.from(_selection));
    setState(() => _selection = _undo.removeLast());
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    _undo.add(Map<PartCategory, String>.from(_selection));
    setState(() => _selection = _redo.removeLast());
  }

  void _randomize() {
    final rnd = DateTime.now().microsecondsSinceEpoch;
    _undo.add(Map<PartCategory, String>.from(_selection));
    if (_undo.length > 40) _undo.removeAt(0);
    _redo.clear();
    final next = Map<PartCategory, String>.from(_selection);
    var seed = rnd;
    int nextInt(int max) {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      return seed % (max <= 0 ? 1 : max);
    }

    for (final cat in PartCategory.values) {
      final list = _pack.of(cat);
      if (list.isEmpty) continue;
      next[cat] = list[nextInt(list.length)].id;
    }
    setState(() => _selection = next);
    HapticFeedback.mediumImpact();
    showToast(context, '随机搭配完成，可以用撤销回到上一步', icon: Icons.casino_rounded);
  }

  Future<void> _save() async {
    final result = await showDialog<_SaveResult>(
      context: context,
      builder: (_) => const _SaveSkinDialog(),
    );
    if (result == null) return;
    await SkinsStore.instance.saveSkin(
      name: result.name,
      selection: _selection,
      makeDefault: result.makeDefault,
    );
    if (!mounted) return;
    showToast(context, '已存入皮肤柜：${result.name}');
  }

  Future<void> _exportImage() async {
    final bytes = await OcExporter.renderPng(_look, width: 1000, height: 1666);
    if (bytes == null) {
      if (mounted) showToast(context, '导出失败：渲染出错，请重试', error: true);
      return;
    }
    try {
      final dir = Directory(AppPaths.instance.exports);
      await dir.create(recursive: true);
      final file = File('${dir.path}/oc_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes, flush: true);
      final shared = await NativeBridge.instance.shareFile(
        file.path,
        mime: 'image/png',
        title: '分享我的 OC',
        text: '来自 OC屋 的 OC 立绘',
      );
      if (!mounted) return;
      showToast(
        context,
        shared ? '透明背景 PNG 已生成，选择应用即可分享' : '图片已保存到 ${file.path}',
      );
    } catch (e) {
      if (mounted) showToast(context, '导出失败：$e', error: true);
    }
  }

  Future<void> _exportModel() async {
    try {
      final skin = SkinsStore.instance.defaultSkin;
      final model = OcModel(
        name: skin?.name ?? '我的OC',
        selection: _selection,
        createdAt: DateTime.now().toUtc().toIso8601String(),
        skeletonVersion: _pack.skeleton.version,
      );
      final dir = Directory(AppPaths.instance.exports);
      await dir.create(recursive: true);
      final file = File('${dir.path}/${model.fileName}');
      await file.writeAsString(model.encode(), flush: true);
      final shared = await NativeBridge.instance.shareFile(
        file.path,
        mime: 'application/json',
        title: '导出 OC 模型',
        text: 'OC 模型文件（.ocm）',
      );
      if (!mounted) return;
      showToast(context, shared ? '模型已导出，可在皮肤柜或其它设备导入' : '模型已保存：${file.path}');
    } catch (e) {
      if (mounted) showToast(context, '导出失败：$e', error: true);
    }
  }

  Future<void> _importModel() async {
    final path = await NativeBridge.instance.pickFile();
    if (path == null) return;
    try {
      final raw = await File(path).readAsString();
      final result = OcModelCodec.parse(raw, _pack);
      if (!mounted) return;
      if (!result.ok) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.report_gmailerrorred_rounded, color: Colors.redAccent, size: 34),
            title: const Text('模型校验失败'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('这个文件不能导入，原因如下：'),
                const SizedBox(height: 10),
                ...result.errors.map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('· '),
                          Expanded(child: Text(e)),
                        ],
                      ),
                    )),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('知道了')),
            ],
          ),
        );
        return;
      }
      _undo.add(Map<PartCategory, String>.from(_selection));
      setState(() => _selection = result.selection);
      if (!mounted) return;
      showToast(context, '已导入「${result.name}」，${result.warnings.isEmpty ? '校验全部通过' : result.warnings.first}');
    } catch (e, s) {
      CrashReporter.record('Customize.importModel', e, s);
      if (mounted) showToast(context, '读取文件失败：$e', error: true);
    }
  }

  void _openExportSheet() {
    showOcSheet<void>(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionHeader(title: '导出与导入', caption: 'PNG 透明背景 · .ocm 模型'),
            OcListTile(
              icon: Icons.image_rounded,
              title: '导出 PNG 立绘并分享',
              subtitle: '透明背景，1000 × 1666，可直接发到聊天软件',
              onTap: () {
                Navigator.of(context).pop();
                _exportImage();
              },
            ),
            OcListTile(
              icon: Icons.file_download_outlined,
              title: '导出 OC 模型（.ocm）',
              subtitle: '包含部件引用、颜色参数、骨骼版本与签名',
              onTap: () {
                Navigator.of(context).pop();
                _exportModel();
              },
            ),
            OcListTile(
              icon: Icons.file_upload_outlined,
              title: '导入 OC 模型',
              subtitle: '选择 .ocm 或 .json 文件，自动做完整校验',
              onTap: () {
                Navigator.of(context).pop();
                _importModel();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final parts = _filteredParts();

    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              OcAppBar(
                title: 'OC 定制',
                subtitle: '${_look.parts.length} 个部件 · ${_category.label}',
                actions: [
                  IconButton(
                    onPressed: _undo.isEmpty ? null : _undoStep,
                    icon: const Icon(Icons.undo_rounded),
                    tooltip: '撤销',
                  ),
                  IconButton(
                    onPressed: _redo.isEmpty ? null : _redoStep,
                    icon: const Icon(Icons.redo_rounded),
                    tooltip: '重做',
                  ),
                  IconButton(
                    onPressed: _randomize,
                    icon: const Icon(Icons.casino_rounded),
                    tooltip: '随机搭配',
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (value) {
                      if (value == 'export') _openExportSheet();
                      if (value == 'skeleton') {
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => SkeletonPreviewPage(look: _look),
                        ));
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'export',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.ios_share_rounded),
                          title: Text('导出 / 导入'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'skeleton',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.accessibility_new_rounded),
                          title: Text('骨骼动画预览'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              // 预览区
              Expanded(
                flex: 5,
                child: Stack(
                  children: [
                    Positioned.fill(child: OcStage(look: _look)),
                    Positioned(
                      left: 20,
                      top: 8,
                      child: Pill(
                        text: _category.hint,
                        icon: _categoryIcon(_category),
                        dense: true,
                      ),
                    ),
                    if (_selection[PartCategory.outfit] != null &&
                        _pack.of(PartCategory.outfit).isNotEmpty)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh.withOpacity(0.92),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: context.oc.hairline),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline_rounded, size: 15, color: scheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '已选中套装，上衣与裤子会被整套造型覆盖',
                                  style: context.texts.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  _undo.add(Map<PartCategory, String>.from(_selection));
                                  setState(() => _selection.remove(PartCategory.outfit));
                                },
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  minimumSize: const Size(0, 28),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text('拆开'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // 选择器
              Expanded(
                flex: 6,
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest.withOpacity(context.isDark ? 0.55 : 0.72),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    border: Border(top: BorderSide(color: context.oc.hairline)),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      _categoryStrip(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                        child: Row(
                          children: [
                            Expanded(child: _searchField()),
                            const SizedBox(width: 8),
                            _favToggle(),
                          ],
                        ),
                      ),
                      Expanded(
                        child: parts.isEmpty
                            ? OcEmpty(
                                icon: Icons.search_off_rounded,
                                title: '没有符合条件的部件',
                                message: _favOnly
                                    ? '这个分类下还没有收藏的部件。\n点击部件右上角的小星星即可收藏。'
                                    : '换个关键词试试，或者切换分类看看。',
                                action: TextButton(
                                  onPressed: () => setState(() {
                                    _query = '';
                                    _favOnly = false;
                                  }),
                                  child: const Text('清除筛选'),
                                ),
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                                physics: const BouncingScrollPhysics(),
                                itemCount: parts.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  mainAxisSpacing: 10,
                                  crossAxisSpacing: 10,
                                  childAspectRatio: 0.78,
                                ),
                                itemBuilder: (context, index) {
                                  final part = parts[index];
                                  return _PartCard(
                                    part: part,
                                    selected: _selection[part.category] == part.id,
                                    favorite: SkinsStore.instance.isFavorite(part.id),
                                    look: _withPart(part),
                                    onTap: () => _apply(part.category, part.id),
                                    onFav: () async {
                                      await SkinsStore.instance.toggleFavorite(part.id);
                                      if (mounted) setState(() {});
                                    },
                                  );
                                },
                              ),
                      ),
                      _bottomBar(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  OcLook _withPart(OcPart part) {
    final map = Map<PartCategory, String>.from(_selection);
    map[part.category] = part.id;
    // 缩略图里让“套装”不与上衣冲突
    if (part.category == PartCategory.top) map.remove(PartCategory.outfit);
    if (part.category == PartCategory.bottom) map.remove(PartCategory.outfit);
    return OcLook.fromSelection(map, _pack);
  }

  List<OcPart> _filteredParts() {
    var list = _pack.of(_category);
    if (_favOnly) {
      list = list.where((p) => SkinsStore.instance.isFavorite(p.id)).toList();
    }
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list
          .where((p) =>
              p.name.toLowerCase().contains(q) ||
              p.tags.any((t) => t.toLowerCase().contains(q)) ||
              p.id.toLowerCase().contains(q) ||
              p.style.toLowerCase().contains(q))
          .toList();
    }
    return list;
  }

  Widget _categoryStrip() {
    return SizedBox(
      height: 66,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        scrollDirection: Axis.horizontal,
        itemCount: PartCategory.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = PartCategory.values[index];
          final active = cat == _category;
          final count = _pack.of(cat).length;
          return GestureDetector(
            onTap: () => setState(() => _category = cat),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 64,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: active
                    ? context.scheme.primaryContainer
                    : context.scheme.surfaceContainerHigh.withOpacity(0.5),
                border: Border.all(
                  color: active ? context.scheme.primary.withOpacity(0.4) : context.oc.hairline,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _categoryIcon(cat),
                    size: 19,
                    color: active ? context.scheme.onPrimaryContainer : context.scheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    cat.label,
                    style: context.texts.labelSmall?.copyWith(
                      color: active ? context.scheme.onPrimaryContainer : context.scheme.onSurfaceVariant,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  Text(
                    '$count',
                    style: context.texts.labelSmall?.copyWith(
                      fontSize: 9,
                      color: (active ? context.scheme.onPrimaryContainer : context.scheme.onSurfaceVariant)
                          .withOpacity(0.6),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  IconData _categoryIcon(PartCategory cat) {
    switch (cat) {
      case PartCategory.outfit:
        return Icons.checkroom_rounded;
      case PartCategory.top:
        return Icons.dry_cleaning_rounded;
      case PartCategory.bottom:
        return Icons.style_rounded;
      case PartCategory.shoes:
        return Icons.snowshoeing_rounded;
      case PartCategory.hair:
        return Icons.content_cut_rounded;
      case PartCategory.eyes:
        return Icons.remove_red_eye_rounded;
      case PartCategory.mouth:
        return Icons.sentiment_satisfied_alt_rounded;
      case PartCategory.ears:
        return Icons.hearing_rounded;
      case PartCategory.face:
        return Icons.face_retouching_natural_rounded;
      case PartCategory.body:
        return Icons.accessibility_new_rounded;
    }
  }

  Widget _searchField() {
    return SizedBox(
      height: 44,
      child: TextField(
        onChanged: (v) => setState(() => _query = v),
        style: context.texts.bodyMedium,
        decoration: InputDecoration(
          hintText: '搜索部件名 / 关键词，例如「短发」',
          isDense: true,
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: () => setState(() => _query = ''),
                ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
    );
  }

  Widget _favToggle() {
    final active = _favOnly;
    return GestureDetector(
      onTap: () => setState(() => _favOnly = !_favOnly),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 44,
        width: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: active
              ? const Color(0xFFE0A100).withOpacity(0.18)
              : context.scheme.surfaceContainerHigh.withOpacity(0.6),
          border: Border.all(
            color: active ? const Color(0xFFE0A100).withOpacity(0.5) : context.oc.hairline,
          ),
        ),
        child: Icon(
          active ? Icons.star_rounded : Icons.star_border_rounded,
          size: 21,
          color: active ? const Color(0xFFE0A100) : context.scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.oc.hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: OcPrimaryButton(
              label: '保存造型',
              icon: Icons.bookmark_add_rounded,
              onPressed: _save,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: OcSecondaryButton(
              label: '导出',
              icon: Icons.ios_share_rounded,
              onPressed: _openExportSheet,
            ),
          ),
        ],
      ),
    );
  }
}

class _PartCard extends StatelessWidget {
  const _PartCard({
    required this.part,
    required this.selected,
    required this.favorite,
    required this.look,
    required this.onTap,
    required this.onFav,
  });

  final OcPart part;
  final bool selected;
  final bool favorite;
  final OcLook look;
  final VoidCallback onTap;
  final VoidCallback onFav;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: selected
              ? scheme.primaryContainer.withOpacity(0.7)
              : scheme.surfaceContainerLow.withOpacity(context.isDark ? 0.6 : 0.85),
          border: Border.all(
            color: selected ? scheme.primary : context.oc.hairline,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                      child: OcPartThumb(look: look, category: part.category),
                    ),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: GestureDetector(
                      onTap: onFav,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          favorite ? Icons.star_rounded : Icons.star_border_rounded,
                          size: 16,
                          color: favorite
                              ? const Color(0xFFE0A100)
                              : scheme.onSurfaceVariant.withOpacity(0.35),
                        ),
                      ),
                    ),
                  ),
                  if (selected)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_rounded, size: 12, color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(7, 5, 7, 7),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: context.oc.hairline.withOpacity(0.6))),
              ),
              child: Text(
                part.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: context.texts.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveResult {
  const _SaveResult(this.name, this.makeDefault);
  final String name;
  final bool makeDefault;
}

class _SaveSkinDialog extends StatefulWidget {
  const _SaveSkinDialog();

  @override
  State<_SaveSkinDialog> createState() => _SaveSkinDialogState();
}

class _SaveSkinDialogState extends State<_SaveSkinDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: '造型 ${SkinsStore.instance.skins.length + 1}',
  );
  bool _makeDefault = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('保存到皮肤柜'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 24,
            decoration: const InputDecoration(
              labelText: '造型名称',
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _makeDefault,
            onChanged: (v) => setState(() => _makeDefault = v),
            title: const Text('设为默认皮肤'),
            subtitle: const Text('主界面与跑酷将使用这个造型'),
            contentPadding: EdgeInsets.zero,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(
          onPressed: () {
            final name = _controller.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop(_SaveResult(name, _makeDefault));
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
