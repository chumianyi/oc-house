import 'dart:ui';

/// 宽松的 JSON 读取工具：任何字段缺失都给出安全默认值，
/// 避免一个坏字段让整包资源不可用。
class J {
  const J(this.raw);

  final Map<String, dynamic> raw;

  static Map<String, dynamic> asMap(dynamic value) {
    if (value is Map) return value.map((k, v) => MapEntry('$k', v));
    return const {};
  }

  static List<dynamic> asList(dynamic value) =>
      value is List ? value : const [];

  String str(String key, [String fallback = '']) {
    final v = raw[key];
    if (v == null) return fallback;
    return '$v';
  }

  double num2(String key, [double fallback = 0]) {
    final v = raw[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  int int2(String key, [int fallback = 0]) {
    final v = raw[key];
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  bool bool2(String key, [bool fallback = false]) {
    final v = raw[key];
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.toLowerCase();
      return s == 'true' || s == '1' || s == 'yes';
    }
    return fallback;
  }

  List<String> strings(String key) =>
      asList(raw[key]).map((e) => '$e').toList(growable: false);

  Color color(String key, Color fallback) {
    final v = raw[key];
    if (v is! String || v.isEmpty) return fallback;
    final parsed = parseColor(v);
    return parsed ?? fallback;
  }

  static Color? parseColor(String hex) {
    var h = hex.trim().replaceFirst('#', '');
    if (h.length == 3) {
      h = h.split('').map((c) => '$c$c').join();
    }
    if (h.length == 6) h = 'FF$h';
    final value = int.tryParse(h, radix: 16);
    if (value == null) return null;
    return Color(value);
  }
}

/// 换装部件分类（顺序即 UI 顺序）。
enum PartCategory {
  outfit('套装', '整套造型'),
  top('上衣', '上装与外套'),
  bottom('裤子', '下装与裙摆'),
  shoes('鞋子', '足下细节'),
  hair('头发', '发型与发色'),
  eyes('眼睛', '瞳色与眼型'),
  mouth('嘴巴', '表情'),
  ears('耳朵', '耳形'),
  face('脸型', '轮廓'),
  body('体型', '身高与肩宽');

  const PartCategory(this.label, this.hint);

  final String label;
  final String hint;

  bool get isHead => this == eyes || this == mouth || this == ears || this == face;
  bool get isTorso =>
      this == outfit || this == top || this == bottom || this == body;
  bool get isFoot => this == shoes;

  static PartCategory? parse(String raw) {
    for (final c in PartCategory.values) {
      if (c.name == raw) return c;
    }
    return null;
  }
}

/// 一个可换装部件。所有几何由 `style` 决定，材质由 `palette` 决定，
/// 细节由 `params` 微调 —— 这让 400 个部件共享同一套 2D 骨骼渲染管线，
/// 却不会出现“复读机”式的雷同。
class OcPart {
  const OcPart({
    required this.id,
    required this.category,
    required this.name,
    required this.style,
    required this.palette,
    required this.tags,
    required this.params,
    this.rarity = 2,
  });

  final String id;
  final PartCategory category;
  final String name;
  final String style;
  final List<Color> palette;
  final List<String> tags;
  final Map<String, dynamic> params;
  final int rarity;

  Color get base => palette.isNotEmpty ? palette[0] : const Color(0xFF8A8A8A);
  Color get light => palette.length > 1 ? palette[1] : base;
  Color get shade => palette.length > 2 ? palette[2] : base;

  double p(String key, [double fallback = 0]) {
    final v = params[key];
    if (v is num) return v.toDouble();
    return fallback;
  }

  bool flag(String key, [bool fallback = false]) {
    final v = params[key];
    if (v is bool) return v;
    if (v is num) return v != 0;
    return fallback;
  }

  static OcPart? fromJson(Map<String, dynamic> json) {
    final j = J(json);
    final id = j.str('id');
    final cat = PartCategory.parse(j.str('cat'));
    if (id.isEmpty || cat == null) return null;
    final palette = J.asList(json['palette'])
        .map((e) => J.parseColor('$e') ?? const Color(0xFF9E9E9E))
        .toList();
    return OcPart(
      id: id,
      category: cat,
      name: j.str('name', id),
      style: j.str('style', 'default'),
      palette: palette.isEmpty ? const [Color(0xFF9E9E9E)] : palette,
      tags: j.strings('tags'),
      params: J.asMap(json['params']),
      rarity: j.int2('rarity', 2),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'cat': category.name,
        'name': name,
        'style': style,
        'palette': palette
            .map((c) => '#${(c.value & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}')
            .toList(),
        'tags': tags,
        'params': params,
        'rarity': rarity,
      };
}

/// 骨骼：一个带父级的两段式变换节点。
class BoneDef {
  const BoneDef({
    required this.name,
    required this.parent,
    required this.x,
    required this.y,
    this.length = 0,
    this.angle = 0,
    this.restAngle = 0,
  });

  final String name;
  final String? parent;
  final double x;
  final double y;
  final double length;
  final double angle;

  /// 静止姿态角度（动画在此基础上叠加）。
  final double restAngle;

  static BoneDef fromJson(Map<String, dynamic> json) {
    final j = J(json);
    return BoneDef(
      name: j.str('name'),
      parent: j.str('parent').isEmpty ? null : j.str('parent'),
      x: j.num2('x'),
      y: j.num2('y'),
      length: j.num2('length'),
      angle: j.num2('rad', j.num2('angle')),
      restAngle: j.num2('rest', j.num2('rad')),
    );
  }
}

class SkeletonDef {
  const SkeletonDef({
    required this.version,
    required this.bones,
    required this.bindings,
    required this.canvasWidth,
    required this.canvasHeight,
  });

  final String version;
  final List<BoneDef> bones;

  /// 部件 id 前缀 / 分类 → 骨骼名。
  final Map<String, String> bindings;
  final double canvasWidth;
  final double canvasHeight;

  BoneDef? bone(String name) {
    for (final b in bones) {
      if (b.name == name) return b;
    }
    return null;
  }

  static SkeletonDef empty() => const SkeletonDef(
        version: '0',
        bones: <BoneDef>[],
        bindings: <String, String>{},
        canvasWidth: 300,
        canvasHeight: 420,
      );
}

class StorySection {
  const StorySection({required this.title, required this.paragraphs});

  final String title;
  final List<String> paragraphs;
}

class Chapter {
  const Chapter({
    required this.id,
    required this.index,
    required this.title,
    required this.subtitle,
    required this.background,
    required this.sections,
    required this.finished,
    required this.epigraph,
  });

  final String id;
  final int index;
  final String title;
  final String subtitle;
  final String background;
  final List<StorySection> sections;
  final bool finished;

  /// 卷首题记，电子书式排版里单独占一页。
  final String epigraph;

  int get charCount => sections.fold<int>(
      0,
      (sum, s) =>
          sum +
          s.paragraphs.fold<int>(0, (a, p) => a + p.length) +
          s.title.length);

  String get plainText => sections
      .map((s) => '${s.title}\n${s.paragraphs.join('\n')}')
      .join('\n\n');

  static Chapter fromJson(Map<String, dynamic> json, int fallbackIndex) {
    final j = J(json);
    return Chapter(
      id: j.str('id', 'ch$fallbackIndex'),
      index: j.int2('index', fallbackIndex),
      title: j.str('title', '未命名章节'),
      subtitle: j.str('subtitle'),
      background: j.str('bg'),
      finished: j.bool2('finished', false),
      epigraph: j.str('epigraph'),
      sections: J.asList(json['sections']).map((e) {
        final sj = J(J.asMap(e));
        return StorySection(
          title: sj.str('title'),
          paragraphs: sj.strings('paras'),
        );
      }).toList(growable: false),
    );
  }
}

class DiaryEntry {
  const DiaryEntry({
    required this.id,
    required this.title,
    required this.date,
    required this.mood,
    required this.background,
    required this.paragraphs,
    required this.author,
  });

  final String id;
  final String title;
  final String date;
  final String mood;
  final String background;
  final List<String> paragraphs;
  final String author;

  int get charCount => paragraphs.fold(0, (a, p) => a + p.length);

  static DiaryEntry fromJson(Map<String, dynamic> json, int fallbackIndex) {
    final j = J(json);
    return DiaryEntry(
      id: j.str('id', 'd$fallbackIndex'),
      title: j.str('title', '无题'),
      date: j.str('date'),
      mood: j.str('mood'),
      background: j.str('bg'),
      author: j.str('author', '我'),
      paragraphs: j.strings('paras'),
    );
  }
}

class RectDef {
  const RectDef(this.x, this.y, this.w, this.h);
  final double x;
  final double y;
  final double w;
  final double h;

  static RectDef fromJson(Map<String, dynamic> json) {
    final j = J(json);
    return RectDef(j.num2('x'), j.num2('y'), j.num2('w'), j.num2('h'));
  }
}

class LevelDef {
  const LevelDef({
    required this.id,
    required this.index,
    required this.name,
    required this.difficulty,
    required this.background,
    required this.length,
    required this.groundY,
    required this.spawnX,
    required this.platforms,
    required this.hazards,
    required this.coins,
    required this.door,
    required this.skyTop,
    required this.skyBottom,
  });

  final String id;
  final int index;
  final String name;
  final int difficulty;
  final String background;
  final double length;
  final double groundY;
  final double spawnX;
  final List<RectDef> platforms;
  final List<RectDef> hazards;
  final List<Offset> coins;
  final RectDef door;
  final Color skyTop;
  final Color skyBottom;

  static LevelDef fromJson(Map<String, dynamic> json, int fallbackIndex) {
    final j = J(json);
    final doorJson = J.asMap(json['door']);
    return LevelDef(
      id: j.str('id', 'lv$fallbackIndex'),
      index: j.int2('index', fallbackIndex),
      name: j.str('name', '第$fallbackIndex关'),
      difficulty: j.int2('difficulty', 1),
      background: j.str('bg'),
      length: j.num2('length', 2600),
      groundY: j.num2('groundY', 420),
      spawnX: j.num2('spawnX', 80),
      platforms: J.asList(json['platforms'])
          .map((e) => RectDef.fromJson(J.asMap(e)))
          .toList(growable: false),
      hazards: J.asList(json['hazards'])
          .map((e) => RectDef.fromJson(J.asMap(e)))
          .toList(growable: false),
      coins: J.asList(json['coins']).map((e) {
        final c = J.asMap(e);
        return Offset(J(c).num2('x'), J(c).num2('y'));
      }).toList(growable: false),
      door: RectDef(
        J(doorJson).num2('x', j.num2('length', 2600) - 120),
        J(doorJson).num2('y', j.num2('groundY', 420) - 150),
        J(doorJson).num2('w', 86),
        J(doorJson).num2('h', 150),
      ),
      skyTop: j.color('skyTop', const Color(0xFF2B3550)),
      skyBottom: j.color('skyBottom', const Color(0xFFE9B48A)),
    );
  }
}

/// 单文件差分条目。
class PackFile {
  const PackFile({required this.path, required this.size, required this.sha256});

  final String path;
  final int size;
  final String sha256;

  static PackFile fromJson(Map<String, dynamic> json) {
    final j = J(json);
    return PackFile(
      path: j.str('path'),
      size: j.int2('size'),
      sha256: j.str('sha256'),
    );
  }
}

class DownloadChannel {
  const DownloadChannel({
    required this.id,
    required this.name,
    required this.url,
    required this.available,
    this.kind = 'direct',
    this.note = '',
  });

  final String id;
  final String name;
  final String url;
  final bool available;
  final String kind;
  final String note;

  bool get isPan => kind == 'pan';

  static DownloadChannel fromJson(Map<String, dynamic> json, {String kind = 'direct'}) {
    final j = J(json);
    return DownloadChannel(
      id: j.str('id', j.str('name', 'line')),
      name: j.str('name', j.str('id', '下载线路')),
      url: j.str('url'),
      available: j.bool2('available', true) && j.str('url').isNotEmpty,
      kind: j.str('kind', kind),
      note: j.str('note'),
    );
  }
}

class UpdateManifest {
  const UpdateManifest({
    required this.packVersion,
    required this.formatVersion,
    required this.minFormatVersion,
    required this.minAppVersion,
    required this.fileName,
    required this.size,
    required this.sha256,
    required this.notes,
    required this.releaseDate,
    required this.force,
    required this.optional,
    required this.url,
    required this.rawBase,
    required this.files,
    required this.channels,
    required this.mirrors,
  });

  final String packVersion;
  final int formatVersion;
  final int minFormatVersion;
  final String minAppVersion;
  final String fileName;
  final int size;
  final String sha256;
  final String notes;
  final String releaseDate;
  final bool force;
  final bool optional;
  final String url;
  final String rawBase;
  final List<PackFile> files;
  final List<DownloadChannel> channels;
  final List<DownloadChannel> mirrors;

  List<DownloadChannel> get allLines => [...channels, ...mirrors];

  String get sizeText {
    if (size <= 0) return '未知大小';
    final mb = size / 1024 / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }

  static UpdateManifest fromJson(Map<String, dynamic> root) {
    // 兼容 {latest:{...}} 与扁平两种结构。
    final payload = root['latest'] is Map ? J.asMap(root['latest']) : root;
    final j = J(payload);
    final channels = J.asList(payload['channels'])
        .map((e) => DownloadChannel.fromJson(J.asMap(e), kind: 'direct'))
        .where((c) => c.url.isNotEmpty)
        .toList(growable: false);
    final mirrors = J.asList(payload['mirrors'])
        .map((e) => DownloadChannel.fromJson(J.asMap(e), kind: 'pan'))
        .where((c) => c.url.isNotEmpty || c.available)
        .toList(growable: false);
    return UpdateManifest(
      packVersion: j.str('packVersion', '0.0.0'),
      formatVersion: j.int2('formatVersion', 1),
      minFormatVersion: j.int2('minFormatVersion', 1),
      minAppVersion: j.str('minAppVersion', '1.0.0'),
      fileName: j.str('fileName', 'oc_house_pack.zip'),
      size: j.int2('size'),
      sha256: j.str('sha256'),
      notes: j.str('notes'),
      releaseDate: j.str('releaseDate'),
      force: j.bool2('force'),
      optional: j.bool2('optional', true),
      url: j.str('url'),
      rawBase: j.str('rawBase'),
      files: J.asList(payload['files'])
          .map((e) => PackFile.fromJson(J.asMap(e)))
          .where((f) => f.path.isNotEmpty)
          .toList(growable: false),
      channels: channels,
      mirrors: mirrors,
    );
  }
}

/// 版本比较：1.2.10 > 1.2.9。
int compareVersions(String a, String b) {
  final pa = a.split(RegExp(r'[.+-]')).map((e) => int.tryParse(e) ?? 0).toList();
  final pb = b.split(RegExp(r'[.+-]')).map((e) => int.tryParse(e) ?? 0).toList();
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}
