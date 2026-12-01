import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/brand.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/pack.dart';
import '../data/reader_store.dart';
import '../data/repository.dart';
import '../data/skins_store.dart';
import '../render/oc_avatar.dart';
import '../render/oc_look.dart';
import 'customize_page.dart';
import 'diary_list_page.dart';
import 'parkour_entry_page.dart';
import 'resource_manage_page.dart';
import 'settings_page.dart';
import 'story_list_page.dart';
import 'wardrobe_page.dart';

/// 主界面：默认 OC 展示 + 全功能导航。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          _HomeTab(),
          WardrobePage(embedded: true),
          SettingsPage(embedded: true),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.cottage_outlined),
            selectedIcon: Icon(Icons.cottage_rounded),
            label: '屋子',
          ),
          NavigationDestination(
            icon: Icon(Icons.checkroom_outlined),
            selectedIcon: Icon(Icons.checkroom_rounded),
            label: '皮肤柜',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: '设置',
          ),
        ],
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  ResourcePack? get _pack => ResourceRepository.instance.pack;

  Map<PartCategory, String> _selection() {
    final pack = _pack;
    if (pack == null) return {};
    final skin = SkinsStore.instance.defaultSkin;
    if (skin == null) return SkinsStore.buildDefaultSelection(pack);
    return SkinsStore.instance.sanitize(skin.selection, pack);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ResourceRepository.instance;
    final pack = repo.pack;
    final scheme = context.scheme;

    if (pack == null) {
      return OcBackground(
        child: SafeArea(
          child: OcEmpty(
            icon: Icons.cloud_off_rounded,
            title: '还没有可用的资源包',
            message: repo.lastError ?? '需要先下载或导入资源包，才能进入 OC屋。',
            action: SizedBox(
              width: 220,
              child: OcPrimaryButton(
                label: '前往资源管理',
                icon: Icons.download_rounded,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ResourceManagePage()),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final selection = _selection();
    final look = OcLook.fromSelection(selection, pack);
    final skin = SkinsStore.instance.defaultSkin;

    return OcBackground(
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _header(context)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                child: _hero(context, look, skin?.name ?? '默认造型', pack),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
                child: _quickGrid(context, pack),
              ),
            ),
            SliverToBoxAdapter(child: _continueReading(context, pack)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 8),
                child: _aboutCard(context, pack),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                child: Column(
                  children: [
                    Text(
                      'OC屋 v1.0.0 · GPL-3.0',
                      style: context.texts.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant.withOpacity(0.65),
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '资源包 v${pack.packVersion} · 格式 v${pack.formatVersion}',
                      style: context.texts.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant.withOpacity(0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
      child: Row(
        children: [
          const OcLogo(size: 42),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('OC屋', style: context.texts.titleLarge?.copyWith(letterSpacing: 1)),
              Text(
                '每一笔都可以改，只有骨骼不行',
                style: context.texts.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withOpacity(0.8),
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ResourceManagePage()),
            ),
            icon: const Icon(Icons.cloud_queue_rounded),
            tooltip: '资源管理',
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
            icon: const Icon(Icons.settings_outlined),
            tooltip: '设置',
          ),
        ],
      ),
    );
  }

  Widget _hero(BuildContext context, OcLook look, String skinName, ResourcePack pack) {
    final oc = context.oc;
    return Container(
      height: 396,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [oc.heroStart, oc.heroEnd],
        ),
        boxShadow: [
          BoxShadow(
            color: oc.heroEnd.withOpacity(0.3),
            blurRadius: 34,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          children: [
            // 光晕
            Positioned(
              left: -40,
              top: -60,
              right: -40,
              bottom: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.35),
                    radius: 0.85,
                    colors: [oc.heroAccent.withOpacity(0.32), Colors.transparent],
                  ),
                ),
              ),
            ),
            // 舞台地面
            Positioned(
              left: 24,
              right: 24,
              bottom: 92,
              child: Container(
                height: 1.4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.white.withOpacity(0),
                      Colors.white.withOpacity(0.35),
                      Colors.white.withOpacity(0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              top: 26,
              child: Center(
                child: SizedBox(
                  height: 330,
                  width: 220,
                  child: OcAvatar(look: look),
                ),
              ),
            ),
            // 顶部信息
            Positioned(
              left: 20,
              top: 18,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: Colors.white.withOpacity(0.18)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: const Color(0xFF8FE0A8),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '资源已就绪',
                          style: context.texts.labelSmall?.copyWith(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // 底部信息
            Positioned(
              left: 20,
              right: 20,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              skinName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${look.parts.length} 个部件 · 骨骼待机中',
                              style: context.texts.labelSmall?.copyWith(
                                color: Colors.white.withOpacity(0.65),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Pill(
                        text: 'v${pack.packVersion}',
                        icon: Icons.inventory_2_outlined,
                        color: Colors.white.withOpacity(0.9),
                        dense: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _heroButton(
                          context,
                          label: '换装定制',
                          icon: Icons.auto_awesome_rounded,
                          filled: true,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const CustomizePage()),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _heroButton(
                          context,
                          label: '皮肤柜',
                          icon: Icons.checkroom_rounded,
                          filled: false,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => WardrobePage(embedded: false)),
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
    );
  }

  Widget _heroButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required bool filled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: filled ? Colors.white : Colors.white.withOpacity(0.12),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: filled ? null : Border.all(color: Colors.white.withOpacity(0.22)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: filled ? const Color(0xFF2B1D1A) : Colors.white),
              const SizedBox(width: 7),
              Text(
                label,
                style: context.texts.labelLarge?.copyWith(
                  color: filled ? const Color(0xFF2B1D1A) : Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickGrid(BuildContext context, ResourcePack pack) {
    final entries = <_QuickEntry>[
      _QuickEntry(
        title: '跑酷',
        caption: '${pack.levels.length} 个关卡 · 抵达那扇门',
        icon: Icons.directions_run_rounded,
        tint: const Color(0xFFC77B3E),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ParkourEntryPage()),
        ),
      ),
      _QuickEntry(
        title: '主线剧情',
        caption: '${pack.chapters.length} 章 · ${_chapterWordCount(pack)} 字',
        icon: Icons.auto_stories_rounded,
        tint: const Color(0xFFB4553F),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const StoryListPage()),
        ),
      ),
      _QuickEntry(
        title: 'OC 日记',
        caption: '${pack.diary.length} 篇 · 定期随资源更新',
        icon: Icons.menu_book_rounded,
        tint: const Color(0xFF4F7F72),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const DiaryListPage()),
        ),
      ),
      _QuickEntry(
        title: '资源管理',
        caption: '版本 v${pack.packVersion} · 下载 / 导入 / 回滚',
        icon: Icons.cloud_download_rounded,
        tint: const Color(0xFF5C6690),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ResourceManagePage()),
        ),
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: entries.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.06,
      ),
      itemBuilder: (context, index) {
        final e = entries[index];
        return PressableScale(
          onTap: e.onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.scheme.surfaceContainerLow.withOpacity(context.isDark ? 0.7 : 0.9),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: context.oc.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [e.tint.withOpacity(0.24), e.tint.withOpacity(0.08)],
                    ),
                  ),
                  child: Icon(e.icon, color: e.tint, size: 21),
                ),
                const Spacer(),
                Text(e.title, style: context.texts.titleMedium),
                const SizedBox(height: 4),
                Text(
                  e.caption,
                  maxLines: 2,
                  style: context.texts.bodySmall?.copyWith(
                    color: context.scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _chapterWordCount(ResourcePack pack) {
    final total = pack.chapters.fold<int>(0, (a, c) => a + c.charCount);
    return total > 10000 ? '${(total / 10000).toStringAsFixed(1)} 万' : '$total';
  }

  Widget _continueReading(BuildContext context, ResourcePack pack) {
    final store = ReaderStore.instance;
    String? key;
    var best = 0.0;
    for (final entry in store.progress.entries) {
      if (!entry.key.startsWith('story:')) continue;
      if (entry.value > 0.02 && entry.value < 0.995 && entry.value > best) {
        best = entry.value;
        key = entry.key;
      }
    }
    if (key == null) return const SizedBox.shrink();
    final id = key.split(':').last;
    final chapter = pack.chapters.where((c) => c.id == id).firstOrNull;
    if (chapter == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      child: OcCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StoryReaderPage(chapterId: chapter.id),
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [context.scheme.primary.withOpacity(0.7), context.oc.heroEnd],
                ),
              ),
              child: const Icon(Icons.bookmark_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('继续阅读', style: context.texts.labelSmall?.copyWith(
                    color: context.scheme.onSurfaceVariant,
                    letterSpacing: 0.8,
                  )),
                  const SizedBox(height: 3),
                  Text(chapter.title, style: context.texts.titleSmall),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: best,
                      minHeight: 4,
                      backgroundColor: context.scheme.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${(best * 100).round()}%',
              style: context.texts.labelMedium?.copyWith(color: context.scheme.primary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _aboutCard(BuildContext context, ResourcePack pack) {
    final scheme = context.scheme;
    return OcCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text('关于这间屋子', style: context.texts.titleSmall),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'OC屋 的应用本体只是一个壳：角色部件、骨骼、关卡、剧情、日记、音频都来自云端资源包，'
            '所以屋子里的东西会一直长大。资源包更新后，跑酷关卡、日记、剧情和可换装部件都会同步刷新。',
            style: context.texts.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.75,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _miniStat(context, '${pack.parts.length}', '部件'),
              const SizedBox(width: 18),
              _miniStat(context, '${pack.chapters.length}', '章剧情'),
              const SizedBox(width: 18),
              _miniStat(context, '${pack.levels.length}', '关卡'),
              const SizedBox(width: 18),
              _miniStat(context, '${pack.diary.length}', '篇日记'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(BuildContext context, String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: context.texts.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        Text(
          label,
          style: context.texts.labelSmall?.copyWith(
            color: context.scheme.onSurfaceVariant,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}

class _QuickEntry {
  _QuickEntry({
    required this.title,
    required this.caption,
    required this.icon,
    required this.tint,
    required this.onTap,
  });

  final String title;
  final String caption;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;
}
