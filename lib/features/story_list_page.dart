import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/pack.dart';
import '../data/reader_store.dart';
import '../data/repository.dart';
import '../features/update_gate.dart';
import 'reader_page.dart';

/// 主线剧情列表。
class StoryListPage extends StatefulWidget {
  const StoryListPage({super.key});

  @override
  State<StoryListPage> createState() => _StoryListPageState();
}

class _StoryListPageState extends State<StoryListPage> {
  bool _checking = false;

  ResourcePack get _pack => ResourceRepository.instance.pack!;

  Future<void> _open(int index) async {
    if (_checking) return;
    setState(() => _checking = true);
    final ok = await UpdateGate.check(context, feature: '主线剧情');
    if (!mounted) return;
    setState(() => _checking = false);
    if (!ok) return;
    final docs = _pack.chapters
        .map((c) => ReaderDoc.fromChapter(c, _pack))
        .toList(growable: false);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BookReaderPage(docs: docs, initialIndex: index, kind: 'story'),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final chapters = _pack.chapters;
    final total = chapters.fold<int>(0, (a, c) => a + c.charCount);
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              OcAppBar(
                title: '主线剧情',
                subtitle: '${chapters.length} 章 · $total 字 · 未完结',
                actions: [
                  IconButton(
                    onPressed: () => _open(0),
                    icon: const Icon(Icons.play_arrow_rounded, size: 24),
                    tooltip: '从第一章开始',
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
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  itemCount: chapters.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) return _cover(context, chapters);
                    final i = index - 1;
                    return _chapterTile(context, chapters[i], i);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cover(BuildContext context, List<Chapter> chapters) {
    if (chapters.isEmpty) return const SizedBox.shrink();
    final first = chapters.first;
    final cover = _pack.asset(first.background);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: GestureDetector(
        onTap: () => _open(0),
        child: Container(
          height: 208,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: context.oc.hairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cover != null)
                Image.file(
                  File(cover),
                  fit: BoxFit.cover,
                  cacheWidth: 900,
                  errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF3A2620)),
                )
              else
                const ColoredBox(color: Color(0xFF3A2620)),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Colors.black.withOpacity(0.1),
                      Colors.black.withOpacity(0.72),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Pill(
                      text: '正文 ${chapters.fold<int>(0, (a, c) => a + c.charCount)} 字',
                      color: Colors.white,
                      dense: true,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      first.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '从第一章开始读 →',
                      style: context.texts.labelSmall?.copyWith(
                        color: Colors.white.withOpacity(0.75),
                        letterSpacing: 0.6,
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

  Widget _chapterTile(BuildContext context, chapter, int index) {
    final key = 'story:${chapter.id}';
    final progress = ReaderStore.instance.progressOf(key);
    final finished = ReaderStore.instance.isFinished(key);
    final bookmarked = ReaderStore.instance.isBookmarked(key);
    final scheme = context.scheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressableScale(
        onTap: () => _open(index),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow.withOpacity(context.isDark ? 0.66 : 0.9),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: context.oc.hairline),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.primary.withOpacity(0.16),
                      scheme.primary.withOpacity(0.05),
                    ],
                  ),
                  border: Border.all(color: scheme.primary.withOpacity(0.15)),
                ),
                child: Text(
                  '${index + 1}'.padLeft(2, '0'),
                  style: context.texts.titleMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            chapter.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (bookmarked)
                          Icon(Icons.bookmark_rounded, size: 13, color: scheme.primary),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${chapter.subtitle} · ${chapter.charCount} 字',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: finished ? 1 : progress,
                              minHeight: 3,
                              backgroundColor: scheme.surfaceContainerHighest,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          finished ? '已读完' : (progress <= 0.001 ? '未开始' : '${(progress * 100).round()}%'),
                          style: context.texts.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: 9.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// 首页「继续阅读」跳转用的轻量入口。
class StoryReaderPage extends StatelessWidget {
  const StoryReaderPage({super.key, required this.chapterId});

  final String chapterId;

  @override
  Widget build(BuildContext context) {
    final pack = ResourceRepository.instance.pack;
    if (pack == null) {
      return const Scaffold(body: Center(child: Text('资源包不可用')));
    }
    final docs = pack.chapters.map((c) => ReaderDoc.fromChapter(c, pack)).toList(growable: false);
    var index = docs.indexWhere((d) => d.id == chapterId);
    if (index < 0) index = 0;
    return BookReaderPage(docs: docs, initialIndex: index, kind: 'story');
  }
}
