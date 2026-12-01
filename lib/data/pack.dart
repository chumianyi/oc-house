import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'models.dart';

/// 一个已解包、已校验的云端资源包在本地内存中的投影。
///
/// 所有资源以「相对路径 + 绝对路径」双份保存，避免 UI 层反复拼字符串。
class ResourcePack {
  ResourcePack({
    required this.dir,
    required this.packVersion,
    required this.formatVersion,
    required this.name,
    required this.createdAt,
    required this.parts,
    required this.skeleton,
    required this.chapters,
    required this.diary,
    required this.levels,
    required this.bgm,
    required this.sfx,
    required this.rawFiles,
  });

  final String dir;
  final String packVersion;
  final int formatVersion;
  final String name;
  final String createdAt;

  final List<OcPart> parts;
  final SkeletonDef skeleton;
  final List<Chapter> chapters;
  final List<DiaryEntry> diary;
  final List<LevelDef> levels;

  /// 逻辑名 → 绝对路径
  final Map<String, String> bgm;
  final Map<String, String> sfx;

  /// 相对路径 → size/sha（用于差分与校验）
  final Map<String, PackFile> rawFiles;

  final Map<PartCategory, List<OcPart>> _byCategory = {};

  Map<PartCategory, List<OcPart>> get byCategory {
    if (_byCategory.isEmpty) {
      for (final c in PartCategory.values) {
        _byCategory[c] = parts.where((p) => p.category == c).toList(growable: false);
      }
    }
    return _byCategory;
  }

  List<OcPart> of(PartCategory c) => byCategory[c] ?? const [];

  OcPart? part(PartCategory c, String? id) {
    if (id == null) return null;
    for (final p in byCategory[c] ?? const <OcPart>[]) {
      if (p.id == id) return p;
    }
    return null;
  }

  OcPart? findById(String id) {
    for (final p in parts) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// 资源包内相对路径 → 存在则返回绝对路径。
  String? asset(String? relative) {
    if (relative == null || relative.isEmpty) return null;
    final path = relative.startsWith('/') ? relative : '$dir/$relative';
    return File(path).existsSync() ? path : null;
  }

  String? bgmPath(String key) => _existing(bgm[key]);
  String? sfxPath(String key) => _existing(sfx[key]);

  String? _existing(String? value) {
    if (value == null || value.isEmpty) return null;
    final path = value.startsWith('/') ? value : '$dir/$value';
    return File(path).existsSync() ? path : null;
  }

  int get totalParts => parts.length;

  static Future<ResourcePack> load(String dir, {String? fallbackVersion}) async {
    final packJsonFile = File('$dir/pack.json');
    Map<String, dynamic> packJson = const {};
    if (await packJsonFile.exists()) {
      try {
        packJson = J.asMap(jsonDecode(await packJsonFile.readAsString()));
      } catch (e) {
        debugPrint('pack.json 解析失败: $e');
      }
    }
    final pj = J(packJson);

    final partList = <OcPart>[];
    final partsIndex = File('$dir/index/parts.json');
    if (await partsIndex.exists()) {
      final decoded = jsonDecode(await partsIndex.readAsString());
      final list = decoded is Map ? J.asList(decoded['parts']) : J.asList(decoded);
      for (final item in list) {
        final part = OcPart.fromJson(J.asMap(item));
        if (part != null) partList.add(part);
      }
    }

    SkeletonDef skeleton = SkeletonDef.empty();
    final skelFile = File('$dir/index/skeleton.json');
    if (await skelFile.exists()) {
      final decoded = J.asMap(jsonDecode(await skelFile.readAsString()));
      final bones = J.asList(decoded['bones'])
          .map((e) => BoneDef.fromJson(J.asMap(e)))
          .where((b) => b.name.isNotEmpty)
          .toList(growable: false);
      final bindings = <String, String>{};
      J.asMap(decoded['bindings']).forEach((k, v) => bindings['$k'] = '$v');
      skeleton = SkeletonDef(
        version: J(decoded).str('version', '1'),
        bones: bones,
        bindings: bindings,
        canvasWidth: J(decoded).num2('width', 300),
        canvasHeight: J(decoded).num2('height', 420),
      );
    }

    final chapters = <Chapter>[];
    final storyIndex = File('$dir/index/story.json');
    if (await storyIndex.exists()) {
      final decoded = jsonDecode(await storyIndex.readAsString());
      final list = decoded is Map ? J.asList(decoded['chapters']) : J.asList(decoded);
      var i = 0;
      for (final item in list) {
        Map<String, dynamic> map;
        if (item is String) {
          map = J.asMap(jsonDecode(await File('$dir/$item').readAsString()));
        } else {
          map = J.asMap(item);
          // 索引项可能只是 `{id,file}` 指针，正文按 file 再取一次。
          final ref = J(map).str('file');
          if (ref.isNotEmpty && !map.containsKey('sections')) {
            final target = File(ref.startsWith('/') ? ref : '$dir/$ref');
            if (await target.exists()) {
              try {
                map = J.asMap(jsonDecode(await target.readAsString()));
              } catch (e) {
                debugPrint('章节 $ref 解析失败: $e');
                continue;
              }
            }
          }
        }
        if (J.asList(map['sections']).isEmpty) continue;
        chapters.add(Chapter.fromJson(map, i));
        i++;
      }
    }
    if (chapters.isEmpty) {
      final storyDir = Directory('$dir/story');
      if (await storyDir.exists()) {
        final files = storyDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
        var i = 0;
        for (final f in files) {
          try {
            chapters.add(Chapter.fromJson(J.asMap(jsonDecode(await f.readAsString())), i));
            i++;
          } catch (_) {}
        }
      }
    }

    final diary = <DiaryEntry>[];
    final diaryDir = Directory('$dir/diary');
    if (await diaryDir.exists()) {
      final files = diaryDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => b.path.compareTo(a.path));
      var i = 0;
      for (final f in files) {
        try {
          diary.add(DiaryEntry.fromJson(J.asMap(jsonDecode(await f.readAsString())), i));
          i++;
        } catch (_) {}
      }
    }

    final levels = <LevelDef>[];
    final levelDir = Directory('$dir/levels');
    if (await levelDir.exists()) {
      final files = levelDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      var i = 0;
      for (final f in files) {
        try {
          levels.add(LevelDef.fromJson(J.asMap(jsonDecode(await f.readAsString())), i + 1));
          i++;
        } catch (_) {}
      }
    }

    final bgm = <String, String>{};
    final sfx = <String, String>{};
    final audioFile = File('$dir/index/audio.json');
    if (await audioFile.exists()) {
      final decoded = J.asMap(jsonDecode(await audioFile.readAsString()));
      for (final item in J.asList(decoded['bgm'])) {
        final m = J.asMap(item);
        bgm[J(m).str('id')] = J(m).str('file');
      }
      J.asMap(decoded['sfx']).forEach((k, v) => sfx['$k'] = '$v');
    }

    final rawFiles = <String, PackFile>{};
    for (final item in J.asList(packJson['files'])) {
      final f = PackFile.fromJson(J.asMap(item));
      if (f.path.isNotEmpty) rawFiles[f.path] = f;
    }

    return ResourcePack(
      dir: dir,
      packVersion: pj.str('packVersion', fallbackVersion ?? '0.0.0'),
      formatVersion: pj.int2('formatVersion', 1),
      name: pj.str('name', 'OC屋 资源包'),
      createdAt: pj.str('createdAt'),
      parts: partList,
      skeleton: skeleton,
      chapters: chapters,
      diary: diary,
      levels: levels,
      bgm: bgm,
      sfx: sfx,
      rawFiles: rawFiles,
    );
  }
}
