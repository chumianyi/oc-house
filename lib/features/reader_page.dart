import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/app_theme.dart';
import '../core/ui.dart';
import '../data/models.dart';
import '../data/pack.dart';
import '../data/reader_store.dart';

/// 供阅读器使用的文档：章节 / 日记都归一成“块”序列。
class ReaderDoc {
  ReaderDoc({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.meta,
    required this.bgPath,
    required this.blocks,
    required this.finished,
    this.epigraph = '',
  });

  final String id;
  final String title;
  final String subtitle;
  final String meta;
  final String? bgPath;
  final List<ReaderBlock> blocks;
  final bool finished;

  /// 卷首题记，排在第一页标题下方。
  final String epigraph;

  int get charCount => blocks.fold(0, (a, b) => a + b.text.length);

  static ReaderDoc fromChapter(Chapter ch, ResourcePack pack) {
    final blocks = <ReaderBlock>[
      ReaderBlock(ch.title, ReaderBlockKind.title),
      if (ch.subtitle.isNotEmpty) ReaderBlock(ch.subtitle, ReaderBlockKind.subtitle),
      ReaderBlock('${ch.charCount} 字', ReaderBlockKind.meta),
      if (ch.epigraph.trim().isNotEmpty)
        ReaderBlock('「${ch.epigraph.trim()}」', ReaderBlockKind.epigraph),
    ];
    for (final section in ch.sections) {
      if (section.title.isNotEmpty) {
        blocks.add(ReaderBlock(section.title, ReaderBlockKind.heading));
      }
      for (final p in section.paragraphs) {
        if (p.trim().isEmpty) continue;
        blocks.add(ReaderBlock(p, ReaderBlockKind.body));
      }
    }
    return ReaderDoc(
      id: ch.id,
      title: ch.title,
      subtitle: ch.subtitle,
      meta: '${ch.charCount} 字',
      bgPath: pack.asset(ch.background),
      blocks: blocks,
      finished: ch.finished,
      epigraph: ch.epigraph,
    );
  }

  static ReaderDoc fromDiary(DiaryEntry e, ResourcePack pack) {
    final blocks = <ReaderBlock>[
      ReaderBlock(e.title, ReaderBlockKind.title),
      ReaderBlock('${e.date}  ·  ${e.mood}', ReaderBlockKind.subtitle),
    ];
    for (final p in e.paragraphs) {
      if (p.trim().isEmpty) continue;
      blocks.add(ReaderBlock(p, ReaderBlockKind.body));
    }
    return ReaderDoc(
      id: e.id,
      title: e.title,
      subtitle: e.date,
      meta: '${e.charCount} 字',
      bgPath: pack.asset(e.background),
      blocks: blocks,
      finished: false,
    );
  }
}

enum ReaderBlockKind { title, subtitle, meta, epigraph, heading, body }

class ReaderBlock {
  const ReaderBlock(this.text, this.kind);
  final String text;
  final ReaderBlockKind kind;
}

class _Page {
  _Page(this.pieces);
  final List<_Piece> pieces;
}

class _Piece {
  _Piece(this.text, this.kind, this.height);
  final String text;
  final ReaderBlockKind kind;
  final double height;
}

/// 电子书阅读器。
class BookReaderPage extends StatefulWidget {
  const BookReaderPage({
    super.key,
    required this.docs,
    required this.initialIndex,
    required this.kind,
  });

  final List<ReaderDoc> docs;
  final int initialIndex;

  /// 'story' 或 'diary'
  final String kind;

  @override
  State<BookReaderPage> createState() => _BookReaderPageState();
}

class _BookReaderPageState extends State<BookReaderPage> {
  late int _index = widget.initialIndex;
  PageController? _pageController;
  int _page = 0;
  int _pageCount = 1;
  Size? _layoutSize;
  List<_Page> _pages = const [];

  bool get _isDark => AppSettings.instance.readerDark;

  ReaderDoc get _doc => widget.docs[_index];
  String get _key => '${widget.kind}:${_doc.id}';

  @override
  void initState() {
    super.initState();
    _page = ReaderStore.instance.pageOf(_key);
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  // ───────── 排版 ─────────

  TextStyle _styleFor(ReaderBlockKind kind, Color ink, Color accent) {
    final base = AppSettings.instance.readerFontSize;
    switch (kind) {
      case ReaderBlockKind.title:
        return TextStyle(
          fontFamily: 'serif',
          fontSize: base + 11,
          height: 1.45,
          fontWeight: FontWeight.w700,
          color: ink,
          letterSpacing: 0.6,
        );
      case ReaderBlockKind.subtitle:
        return TextStyle(
          fontFamily: 'serif',
          fontSize: base - 4,
          height: 1.6,
          color: ink.withOpacity(0.55),
          letterSpacing: 1.2,
        );
      case ReaderBlockKind.meta:
        return TextStyle(
          fontSize: 11,
          color: accent.withOpacity(0.7),
          letterSpacing: 1.4,
          height: 1.4,
        );
      case ReaderBlockKind.epigraph:
        return TextStyle(
          fontFamily: 'serif',
          fontSize: base - 1,
          height: 1.9,
          fontStyle: FontStyle.italic,
          color: ink.withOpacity(0.6),
          letterSpacing: 0.5,
        );
      case ReaderBlockKind.heading:
        return TextStyle(
          fontFamily: 'serif',
          fontSize: base + 1,
          height: 1.7,
          fontWeight: FontWeight.w600,
          color: ink.withOpacity(0.92),
          letterSpacing: 0.4,
        );
      case ReaderBlockKind.body:
        return TextStyle(
          fontFamily: 'serif',
          fontSize: base,
          height: 1.95,
          color: ink.withOpacity(0.9),
          letterSpacing: 0.25,
        );
    }
  }

  double _spaceBefore(ReaderBlockKind kind) {
    switch (kind) {
      case ReaderBlockKind.title:
        return 0;
      case ReaderBlockKind.subtitle:
        return 10;
      case ReaderBlockKind.meta:
        return 14;
      case ReaderBlockKind.epigraph:
        return 22;
      case ReaderBlockKind.heading:
        return 26;
      case ReaderBlockKind.body:
        return 15;
    }
  }

  double _spaceAfter(ReaderBlockKind kind) {
    switch (kind) {
      case ReaderBlockKind.meta:
        return 26;
      case ReaderBlockKind.epigraph:
        return 22;
      case ReaderBlockKind.title:
        return 6;
      default:
        return 0;
    }
  }

  double _measure(String text, TextStyle style, double width) {
    if (text.isEmpty) return 0;
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: null,
    )..layout(maxWidth: width);
    return tp.height;
  }

  void _layout(Size size, bool dark) {
    if (_layoutSize == size && _pages.isNotEmpty) return;
    _layoutSize = size;
    final ink = dark ? const Color(0xFFF1E6DA) : const Color(0xFF2A211D);
    final accent = dark ? const Color(0xFFE0AE8C) : const Color(0xFFB4553F);

    const hPad = 26.0;
    const vPad = 22.0;
    final width = size.width - hPad * 2;
    final height = size.height - vPad * 2;
    if (width <= 40 || height <= 80) {
      _pages = [_Page([_Piece('排版空间不足，请旋转设备或调整字体大小。', ReaderBlockKind.body, 40)])];
      _pageCount = 1;
      return;
    }

    final pages = <_Page>[];
    var current = <_Piece>[];
    var remaining = height;

    void newPage() {
      if (current.isNotEmpty) pages.add(_Page(current));
      current = <_Piece>[];
      remaining = height;
    }

    for (final block in _doc.blocks) {
      final style = _styleFor(block.kind, ink, accent);
      final before = _spaceBefore(block.kind);
      final after = _spaceAfter(block.kind);
      var text = block.text;

      if (block.kind != ReaderBlockKind.body) {
        final h = _measure(text, style, width) + before + after;
        if (h > remaining && current.isNotEmpty) newPage();
        current.add(_Piece(text, block.kind, h));
        remaining -= h;
        continue;
      }

      // 正文：可能跨页
      var firstChunk = true;
      while (text.isNotEmpty) {
        final pad = firstChunk ? before : 0.0;
        final fullH = _measure(text, style, width) + pad;
        if (fullH <= remaining) {
          current.add(_Piece(text, block.kind, fullH));
          remaining -= fullH;
          break;
        }
        // 二分查找能放下的最长前缀
        var lo = 0;
        var hi = text.length;
        while (lo < hi) {
          final mid = (lo + hi + 1) ~/ 2;
          final h = _measure(text.substring(0, mid), style, width) + pad;
          if (h <= remaining) {
            lo = mid;
          } else {
            hi = mid - 1;
          }
        }
        var take = lo;
        if (take <= 0) {
          if (current.isEmpty) {
            // 极端：一页放不下一个字，强制放一个避免死循环
            take = 1;
          } else {
            newPage();
            firstChunk = true;
            continue;
          }
        }
        // 尽量断在标点之后，读起来更自然
        if (take < text.length) {
          final window = text.substring(0, take);
          final breakIdx = _lastSentenceEnd(window);
          if (breakIdx > take * 0.55) take = breakIdx;
        }
        final chunk = text.substring(0, take);
        final h = _measure(chunk, style, width) + pad;
        current.add(_Piece(chunk, block.kind, h));
        remaining -= h;
        text = text.substring(take);
        firstChunk = false;
        if (text.isNotEmpty) newPage();
      }
      remaining -= 0;
    }
    if (current.isNotEmpty) pages.add(_Page(current));
    if (pages.isEmpty) {
      pages.add(_Page([_Piece(_doc.title, ReaderBlockKind.title, 40)]));
    }
    _pages = pages;
    _pageCount = pages.length;
  }

  int _lastSentenceEnd(String text) {
    const marks = ['。', '！', '？', '…', '」', '”', '；'];
    for (var i = text.length - 1; i >= 0; i--) {
      if (marks.contains(text[i])) return i + 1;
    }
    return 0;
  }

  void _onPageChanged(int page) {
    setState(() => _page = page);
    final ratio = _pageCount <= 1 ? 1.0 : page / (_pageCount - 1);
    ReaderStore.instance.updateProgress(_key, ratio: ratio, page: page);
    if (_pageCount > 1 && page == _pageCount - 1 && _doc.finished) {
      ReaderStore.instance.markFinished(_key);
    }
  }

  void _goChapter(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= widget.docs.length) {
      showToast(context, delta > 0 ? '已经是最后一章了' : '已经是第一章了');
      return;
    }
    setState(() {
      _index = next;
      _page = ReaderStore.instance.pageOf('${widget.kind}:${widget.docs[next].id}');
      _layoutSize = null;
      _pages = const [];
    });
    _pageController?.dispose();
    _pageController = null;
  }

  // ───────── UI ─────────

  Color get _paper => _isDark ? const Color(0xFF1B1815) : const Color(0xFFFDF8F0);
  Color get _ink => _isDark ? const Color(0xFFF1E6DA) : const Color(0xFF2A211D);
  Color get _accent => _isDark ? const Color(0xFFE0AE8C) : const Color(0xFFB4553F);
  Color get _desk => _isDark ? const Color(0xFF0B0908) : const Color(0xFF241A17);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _desk,
      body: Stack(
        children: [
          _background(),
          SafeArea(
            child: Column(
              children: [
                _topBar(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final pageSize = Size(
                        constraints.maxWidth - 24,
                        constraints.maxHeight - 8,
                      );
                      _layout(pageSize, _isDark);
                      _pageController ??= PageController(
                        initialPage: _page.clamp(0, _pageCount - 1),
                      );
                      return PageView.builder(
                        controller: _pageController,
                        itemCount: _pageCount,
                        onPageChanged: _onPageChanged,
                        physics: const BouncingScrollPhysics(),
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                          child: _pageCard(context, index),
                        ),
                      );
                    },
                  ),
                ),
                _bottomBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _background() {
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: _desk),
          if (_doc.bgPath != null)
            ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
              child: Opacity(
                opacity: _isDark ? 0.34 : 0.5,
                child: Image.file(
                  File(_doc.bgPath!),
                  fit: BoxFit.cover,
                  cacheWidth: 720,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _desk.withOpacity(0.86),
                  _desk.withOpacity(0.62),
                  _desk.withOpacity(0.92),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar() {
    final store = ReaderStore.instance;
    final bookmarked = store.isBookmarked(_key);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
            color: Colors.white.withOpacity(0.9),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _doc.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleSmall?.copyWith(
                    color: Colors.white.withOpacity(0.92),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${_index + 1}/${widget.docs.length} · ${_doc.meta}',
                  style: context.texts.labelSmall?.copyWith(
                    color: Colors.white.withOpacity(0.45),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () async {
              await store.toggleBookmark(_key);
              if (mounted) {
                setState(() {});
                showToast(context, bookmarked ? '已取消书签' : '已加入书签');
              }
            },
            icon: Icon(
              bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              size: 21,
            ),
            color: bookmarked ? _accent : Colors.white.withOpacity(0.8),
          ),
          IconButton(
            onPressed: _openSettings,
            icon: const Icon(Icons.text_fields_rounded, size: 21),
            color: Colors.white.withOpacity(0.8),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    final ratio = _pageCount <= 1 ? 1.0 : _page / (_pageCount - 1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 2,
              backgroundColor: Colors.white.withOpacity(0.12),
              valueColor: AlwaysStoppedAnimation(_accent.withOpacity(0.8)),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _navButton(
                label: '上一章',
                icon: Icons.chevron_left_rounded,
                enabled: _index > 0,
                onTap: () => _goChapter(-1),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    '${_page + 1} / $_pageCount',
                    style: context.texts.labelSmall?.copyWith(
                      color: Colors.white.withOpacity(0.55),
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
              _navButton(
                label: '下一章',
                icon: Icons.chevron_right_rounded,
                enabled: _index < widget.docs.length - 1,
                onTap: () => _goChapter(1),
                trailingIcon: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _navButton({
    required String label,
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
    bool trailingIcon = false,
  }) {
    final color = enabled ? Colors.white.withOpacity(0.75) : Colors.white.withOpacity(0.22);
    return TextButton(
      onPressed: enabled ? onTap : null,
      style: TextButton.styleFrom(foregroundColor: color),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!trailingIcon) Icon(icon, size: 18, color: color),
          Text(label, style: context.texts.labelSmall?.copyWith(color: color)),
          if (trailingIcon) Icon(icon, size: 18, color: color),
        ],
      ),
    );
  }

  Widget _pageCard(BuildContext context, int index) {
    final page = _pages[index];
    final isFirst = index == 0;
    return Container(
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(_isDark ? 0.5 : 0.28),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 纸张纹理
          Positioned.fill(
            child: CustomPaint(
              painter: _PaperPainter(dark: _isDark),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 22, 26, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final piece in page.pieces)
                  Padding(
                    padding: EdgeInsets.only(
                      top: _spaceBefore(piece.kind),
                      bottom: _spaceAfter(piece.kind),
                    ),
                    child: Text(
                      piece.text,
                      style: _styleFor(piece.kind, _ink, _accent),
                      textAlign: piece.kind == ReaderBlockKind.body
                          ? TextAlign.justify
                          : TextAlign.start,
                    ),
                  ),
                const Spacer(),
                Row(
                  children: [
                    if (isFirst)
                      Container(
                        width: 22,
                        height: 2,
                        color: _accent.withOpacity(0.5),
                      ),
                    const Spacer(),
                    Text(
                      '${index + 1}',
                      style: context.texts.labelSmall?.copyWith(
                        color: _ink.withOpacity(0.28),
                        letterSpacing: 1,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openSettings() {
    showOcSheet<void>(
      context,
      child: StatefulBuilder(
        builder: (context, setSheet) {
          final settings = AppSettings.instance;
          final store = ReaderStore.instance;
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SectionHeader(title: '阅读设置', caption: '字体 · 夜间 · 备份'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      Icon(Icons.format_size_rounded, size: 18, color: context.scheme.onSurfaceVariant),
                      const SizedBox(width: 10),
                      Text('字号', style: context.texts.labelMedium),
                      Expanded(
                        child: Slider(
                          value: settings.readerFontSize,
                          min: 15,
                          max: 28,
                          divisions: 13,
                          label: settings.readerFontSize.round().toString(),
                          onChanged: (v) async {
                            settings.readerFontSize = v;
                            settings.save();
                            setSheet(() {});
                            setState(() {
                              _layoutSize = null;
                              _pages = const [];
                              _pageController?.dispose();
                              _pageController = null;
                            });
                          },
                        ),
                      ),
                      SizedBox(
                        width: 28,
                        child: Text(
                          settings.readerFontSize.round().toString(),
                          textAlign: TextAlign.right,
                          style: context.texts.labelMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  value: settings.readerDark,
                  onChanged: (v) async {
                    settings.readerDark = v;
                    await settings.save();
                    setSheet(() {});
                    setState(() {
                      _layoutSize = null;
                      _pages = const [];
                      _pageController?.dispose();
                      _pageController = null;
                    });
                  },
                  secondary: Icon(
                    settings.readerDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  ),
                  title: const Text('夜间深色模式'),
                  subtitle: const Text('纸面变暗，长时间阅读更护眼'),
                ),
                SwitchListTile(
                  value: settings.readerBackup,
                  onChanged: (v) async {
                    settings.readerBackup = v;
                    await settings.save();
                    if (v) {
                      await store.updateProgress(
                        _key,
                        ratio: _pageCount <= 1 ? 1 : _page / (_pageCount - 1),
                        page: _page,
                      );
                    }
                    setSheet(() {});
                  },
                  secondary: const Icon(Icons.backup_rounded),
                  title: const Text('阅读进度备份'),
                  subtitle: const Text('关闭后不再写入进度，但书签仍会保存'),
                ),
                OcListTile(
                  icon: Icons.bookmarks_rounded,
                  title: '书签管理',
                  subtitle: '已收藏 ${store.bookmarkCount} 处书签',
                  onTap: () {
                    Navigator.of(context).pop();
                    _openBookmarks();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openBookmarks() {
    final store = ReaderStore.instance;
    final entries = store.bookmarks.toList();
    showOcSheet<void>(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionHeader(title: '书签', caption: '整本书通用'),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Text('还没有书签。在阅读页点右上角的书签图标即可添加。'),
              )
            else
              ...entries.map((key) {
                final parts = key.split(':');
                final kind = parts.first;
                final id = parts.length > 1 ? parts[1] : '';
                final doc = widget.docs.where((d) => d.id == id).firstOrNull;
                return OcListTile(
                  icon: Icons.bookmark_rounded,
                  title: doc?.title ?? id,
                  subtitle: kind == 'story' ? '主线剧情' : 'OC 日记',
                  onTap: () {
                    Navigator.of(context).pop();
                    final idx = widget.docs.indexWhere((d) => d.id == id);
                    if (idx >= 0) {
                      setState(() {
                        _index = idx;
                        _page = store.pageOf(key);
                        _layoutSize = null;
                        _pages = const [];
                      });
                      _pageController?.dispose();
                      _pageController = null;
                    }
                  },
                );
              }),
          ],
        ),
      ),
    );
  }
}

/// 纸张纹理：极淡的纤维与边缘渐暗。
class _PaperPainter extends CustomPainter {
  _PaperPainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (dark) {
      final g = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0x00000000), const Color(0x33000000)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), g);
      return;
    }
    final edge = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [const Color(0x0A8B6B4A), const Color(0x00000000), const Color(0x0D8B6B4A)],
        stops: const [0, 0.18, 1],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), edge);
  }

  @override
  bool shouldRepaint(covariant _PaperPainter old) => old.dark != dark;
}
