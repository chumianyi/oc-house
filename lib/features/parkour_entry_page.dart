import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/pack.dart';
import '../data/parkour_store.dart';
import '../data/repository.dart';
import '../data/skins_store.dart';
import '../render/oc_look.dart';
import '../render/oc_thumb.dart';
import 'parkour_game_page.dart';
import 'update_gate.dart';

/// 跑酷入口：关卡选择、通关记录、皮肤选择、本地排行榜。
class ParkourEntryPage extends StatefulWidget {
  const ParkourEntryPage({super.key});

  @override
  State<ParkourEntryPage> createState() => _ParkourEntryPageState();
}

class _ParkourEntryPageState extends State<ParkourEntryPage> {
  String? _skinId;
  bool _checking = false;

  ResourcePack get _pack => ResourceRepository.instance.pack!;

  SkinSpec? get _skin {
    final store = SkinsStore.instance;
    return store.byId(_skinId) ?? store.defaultSkin;
  }

  Future<void> _start(LevelDef level) async {
    if (_checking) return;
    setState(() => _checking = true);
    final ok = await UpdateGate.check(context, feature: '跑酷关卡');
    if (!mounted) return;
    setState(() => _checking = false);
    if (!ok) return;
    final skin = _skin;
    final look = OcLook.fromSelection(
      SkinsStore.instance.sanitize(
        skin?.selection ?? SkinsStore.buildDefaultSelection(_pack),
        _pack,
      ),
      _pack,
    );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ParkourGamePage(
          level: level,
          look: look,
          skinName: skin?.name ?? '默认造型',
          totalLevels: _pack.levels.length,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _openLevel(LevelDef level) {
    final store = ParkourStore.instance;
    if (!store.isUnlocked(level.index)) {
      showToast(
        context,
        '先通过第 ${level.index - 1} 关，才能打开这扇门',
        icon: Icons.lock_outline_rounded,
      );
      return;
    }
    showOcSheet<void>(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  Expanded(child: Text(level.name, style: context.texts.titleLarge)),
                  _difficultyDots(context, level.difficulty),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: '最佳成绩',
                      value: store.bestTime(level.id) == null
                          ? '未通关'
                          : _timeText(store.bestTime(level.id)!),
                      icon: Icons.timer_outlined,
                    ),
                  ),
                  Expanded(
                    child: StatTile(
                      label: '尝试次数',
                      value: '${store.board(level.id).length}',
                      icon: Icons.replay_rounded,
                    ),
                  ),
                  Expanded(
                    child: StatTile(
                      label: '赛道长度',
                      value: '${(level.length / 100).round()} m',
                      icon: Icons.straighten_rounded,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const SectionHeader(title: '选择出场造型', padding: EdgeInsets.fromLTRB(16, 6, 16, 8)),
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: SkinsStore.instance.skins.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final skin = SkinsStore.instance.skins[i];
                  final selected = (_skinId ?? _skin?.id) == skin.id;
                  return GestureDetector(
                    onTap: () => setState(() => _skinId = skin.id),
                    child: Container(
                      width: 78,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: selected
                            ? context.scheme.primaryContainer
                            : context.scheme.surfaceContainerHigh.withOpacity(0.5),
                        border: Border.all(
                          color: selected ? context.scheme.primary : context.oc.hairline,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: OcPartThumb(
                              look: OcLook.fromSelection(
                                SkinsStore.instance.sanitize(skin.selection, _pack),
                                _pack,
                              ),
                              category: PartCategory.body,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                            child: Text(
                              skin.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.labelSmall?.copyWith(fontSize: 9),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SectionHeader(title: '本关排行榜', caption: '仅保存在本机'),
            if (store.board(level.id).isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  '还没有人跑过这条路。你会是第一个。',
                  style: context.texts.bodySmall?.copyWith(color: context.scheme.onSurfaceVariant),
                ),
              )
            else
              ...store.board(level.id).take(5).toList().asMap().entries.map((entry) {
                final i = entry.key;
                final r = entry.value;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '${i + 1}',
                          style: context.texts.labelMedium?.copyWith(
                            color: i == 0 ? context.scheme.primary : context.scheme.onSurfaceVariant,
                            fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(r.skinName, style: context.texts.bodySmall),
                      ),
                      Text(
                        r.timeText,
                        style: context.texts.labelMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OcPrimaryButton(
                label: '进入关卡',
                icon: Icons.play_arrow_rounded,
                onPressed: () {
                  Navigator.of(context).pop();
                  _start(level);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _timeText(int ms) {
    final m = ms ~/ 60000;
    final s = (ms ~/ 1000) % 60;
    final cs = (ms % 1000) ~/ 10;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final levels = _pack.levels;
    final store = ParkourStore.instance;
    final cleared = store.cleared.length;

    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              OcAppBar(
                title: '跑酷',
                subtitle: '${levels.length} 个关卡 · 已通关 $cleared',
                actions: [
                  IconButton(
                    onPressed: () => _openBoard(context),
                    icon: const Icon(Icons.leaderboard_rounded),
                    tooltip: '排行榜',
                  ),
                ],
              ),
              if (_checking)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              Expanded(
                child: ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                  itemCount: levels.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) return _summary(context, levels, cleared);
                    final level = levels[index - 1];
                    return _levelCard(context, level);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, List<LevelDef> levels, int cleared) {
    final total = levels.length;
    final ratio = total == 0 ? 0.0 : cleared / total;
    final bests = ParkourStore.instance.bestTimes.values.toList()..sort();
    final best = bests.isEmpty ? null : bests.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: OcCard(
        padding: const EdgeInsets.all(18),
        glow: true,
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: ratio,
                      strokeWidth: 7,
                      strokeCap: StrokeCap.round,
                      backgroundColor: context.scheme.surfaceContainerHighest,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$cleared',
                        style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '/ $total',
                        style: context.texts.labelSmall?.copyWith(
                          color: context.scheme.onSurfaceVariant,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('抵达那扇门', style: context.texts.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '摇杆左右移动，跳跃键起跳。掉下去或者碰到尖刺就要重来。',
                    style: context.texts.bodySmall?.copyWith(
                      color: context.scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Pill(
                        text: best == null ? '暂无成绩' : '最快 ${_timeText(best)}',
                        icon: Icons.emoji_events_outlined,
                        dense: true,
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

  Widget _levelCard(BuildContext context, LevelDef level) {
    final store = ParkourStore.instance;
    final unlocked = store.isUnlocked(level.index);
    final best = store.bestTime(level.id);
    final scheme = context.scheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressableScale(
        onTap: () => _openLevel(level),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow.withOpacity(context.isDark ? 0.66 : 0.9),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: context.oc.hairline),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: unlocked
                        ? [scheme.primary.withOpacity(0.18), scheme.primary.withOpacity(0.04)]
                        : [scheme.surfaceContainerHighest, scheme.surfaceContainerHigh],
                  ),
                ),
                child: unlocked
                    ? Text(
                        '${level.index}'.padLeft(2, '0'),
                        style: context.texts.titleMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : Icon(Icons.lock_outline_rounded, size: 19, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      level.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: unlocked ? null : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        _difficultyDots(context, level.difficulty),
                        const SizedBox(width: 10),
                        Text(
                          best == null ? '未通关' : '最佳 ${_timeText(best)}',
                          style: context.texts.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!unlocked)
                Pill(text: '未解锁', dense: true)
              else if (best != null)
                Icon(Icons.check_circle_rounded, size: 18, color: scheme.primary)
              else
                Icon(Icons.chevron_right_rounded, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _difficultyDots(BuildContext context, int difficulty) {
    return Row(
      children: List.generate(10, (i) {
        final active = i < difficulty;
        return Container(
          width: 4,
          height: 4 + (i * 0.9),
          margin: const EdgeInsets.only(right: 2.5),
          decoration: BoxDecoration(
            color: active
                ? Color.lerp(const Color(0xFF6BA368), const Color(0xFFC9563F), difficulty / 10)!
                : context.scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }

  void _openBoard(BuildContext context) {
    final levels = _pack.levels;
    showOcSheet<void>(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionHeader(title: '本地排行榜', caption: '每关保留最快 20 次'),
            ...levels.map((level) {
              final board = ParkourStore.instance.board(level.id);
              if (board.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                    child: Text(level.name, style: context.texts.titleSmall),
                  ),
                  ...board.take(3).toList().asMap().entries.map((e) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              child: Text(
                                '${e.key + 1}',
                                style: context.texts.labelSmall?.copyWith(
                                  color: context.scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Expanded(child: Text(e.value.skinName, style: context.texts.bodySmall)),
                            Text(e.value.timeText, style: context.texts.labelSmall),
                          ],
                        ),
                      )),
                ],
              );
            }),
            if (ParkourStore.instance.bestTimes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 26),
                child: Text(
                  '还没有任何记录。去跑一次吧。',
                  style: context.texts.bodySmall?.copyWith(color: context.scheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
