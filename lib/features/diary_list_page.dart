import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/ui.dart';
import '../data/pack.dart';
import '../data/reader_store.dart';
import '../data/repository.dart';
import 'reader_page.dart';
import 'update_gate.dart';

/// OC 日记列表（内容随资源包更新）。
class DiaryListPage extends StatefulWidget {
  const DiaryListPage({super.key});

  @override
  State<DiaryListPage> createState() => _DiaryListPageState();
}

class _DiaryListPageState extends State<DiaryListPage> {
  bool _checking = false;

  ResourcePack get _pack => ResourceRepository.instance.pack!;

  Future<void> _open(int index) async {
    if (_checking) return;
    setState(() => _checking = true);
    final ok = await UpdateGate.check(context, feature: 'OC 日记');
    if (!mounted) return;
    setState(() => _checking = false);
    if (!ok) return;
    final docs = _pack.diary.map((e) => ReaderDoc.fromDiary(e, _pack)).toList(growable: false);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BookReaderPage(docs: docs, initialIndex: index, kind: 'diary'),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final entries = _pack.diary;
    return Scaffold(
      body: OcBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              OcAppBar(
                title: 'OC 日记',
                subtitle: '${entries.length} 篇 · 跟随资源包更新',
              ),
              if (_checking)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              Expanded(
                child: entries.isEmpty
                    ? const OcEmpty(
                        icon: Icons.menu_book_rounded,
                        title: '日记本还是空的',
                        message: '这次资源包里没有日记。\n等下一次更新，或者在资源管理里换一个版本看看。',
                      )
                    : ListView.separated(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final e = entries[index];
                          final key = 'diary:${e.id}';
                          final progress = ReaderStore.instance.progressOf(key);
                          final cover = _pack.asset(e.background);
                          return PressableScale(
                            onTap: () => _open(index),
                            child: Container(
                              decoration: BoxDecoration(
                                color: context.scheme.surfaceContainerLow
                                    .withOpacity(context.isDark ? 0.66 : 0.9),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: context.oc.hairline),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 92,
                                    height: 104,
                                    child: cover != null
                                        ? Image.file(
                                            File(cover),
                                            fit: BoxFit.cover,
                                            cacheWidth: 300,
                                            errorBuilder: (_, __, ___) => _coverFallback(context, index),
                                          )
                                        : _coverFallback(context, index),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  e.title,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: context.texts.titleSmall
                                                      ?.copyWith(fontWeight: FontWeight.w600),
                                                ),
                                              ),
                                              if (ReaderStore.instance.isBookmarked(key))
                                                Icon(Icons.bookmark_rounded,
                                                    size: 13, color: context.scheme.primary),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            e.date,
                                            style: context.texts.labelSmall?.copyWith(
                                              color: context.scheme.onSurfaceVariant,
                                              fontSize: 10.5,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              Pill(text: e.mood, dense: true),
                                              const SizedBox(width: 6),
                                              Text(
                                                '${e.charCount} 字',
                                                style: context.texts.labelSmall?.copyWith(
                                                  color: context.scheme.onSurfaceVariant,
                                                  fontSize: 10,
                                                ),
                                              ),
                                              const Spacer(),
                                              if (progress > 0.001)
                                                Text(
                                                  '${(progress * 100).round()}%',
                                                  style: context.texts.labelSmall?.copyWith(
                                                    color: context.scheme.primary,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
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

  Widget _coverFallback(BuildContext context, int index) {
    final colors = [
      const [Color(0xFF7B5A4A), Color(0xFFC08A6A)],
      const [Color(0xFF4A5B6B), Color(0xFF8FA8B8)],
      const [Color(0xFF5C6B4A), Color(0xFF9DB08A)],
      const [Color(0xFF6B4A5C), Color(0xFFB08A9D)],
    ];
    final pair = colors[index % colors.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pair,
        ),
      ),
      child: Icon(
        Icons.auto_stories_rounded,
        color: Colors.white.withOpacity(0.35),
        size: 26,
      ),
    );
  }
}
