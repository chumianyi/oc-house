import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_paths.dart';
import '../core/app_settings.dart';
import '../core/crash_reporter.dart';
import 'models.dart';

/// 阅读进度与书签。
///
/// 进度备份开关关闭时，不再写入新的进度（已有进度保留但不再更新），
/// 这是「阅读进度备份开关」的真实含义。
class ReaderStore extends ChangeNotifier {
  ReaderStore._();

  static final ReaderStore instance = ReaderStore._();

  /// key: `story:<chapterId>` / `diary:<entryId>` → 0.0~1.0
  final Map<String, double> progress = {};

  /// key 同上 → 页索引
  final Map<String, int> pages = {};

  /// key 同上 → 是否已读完成
  final Map<String, bool> finished = {};

  final Set<String> bookmarks = {};

  bool loaded = false;

  String staticKey(String kind, String id) => '$kind:$id';

  Future<void> load() async {
    try {
      final file = File(AppPaths.instance.readerFile);
      if (await file.exists()) {
        final raw = J.asMap(jsonDecode(await file.readAsString()));
        J.asMap(raw['progress']).forEach((k, v) {
          if (v is num) progress['$k'] = v.toDouble();
        });
        J.asMap(raw['pages']).forEach((k, v) {
          if (v is num) pages['$k'] = v.toInt();
        });
        J.asMap(raw['finished']).forEach((k, v) {
          finished['$k'] = '${v}' == 'true' || v == 1;
        });
        for (final b in J.asList(raw['bookmarks'])) {
          bookmarks.add('$b');
        }
      }
    } catch (e) {
      CrashReporter.record('ReaderStore.load', e);
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    if (!AppSettings.instance.readerBackup) return;
    try {
      final file = File(AppPaths.instance.readerFile);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'progress': progress,
        'pages': pages,
        'finished': finished,
        'bookmarks': bookmarks.toList(),
        'savedAt': DateTime.now().toIso8601String(),
      }), flush: true);
    } catch (e) {
      CrashReporter.record('ReaderStore.save', e);
    }
  }

  double progressOf(String key) => progress[key] ?? 0;
  int pageOf(String key) => pages[key] ?? 0;
  bool isFinished(String key) => finished[key] ?? false;
  bool isBookmarked(String key) => bookmarks.contains(key);

  Future<void> updateProgress(String key, {required double ratio, required int page}) async {
    if (!AppSettings.instance.readerBackup) return;
    progress[key] = ratio.clamp(0, 1);
    pages[key] = page;
    notifyListeners();
    await _save();
  }

  Future<void> markFinished(String key) async {
    finished[key] = true;
    progress[key] = 1;
    notifyListeners();
    await _save();
  }

  Future<void> toggleBookmark(String key) async {
    if (!bookmarks.remove(key)) {
      bookmarks.add(key);
    }
    notifyListeners();
    await _save();
  }

  int get bookmarkCount => bookmarks.length;

  /// 导出阅读进度备份文件（用于跨设备迁移）。
  Future<String?> exportBackup() async {
    try {
      final dir = Directory(AppPaths.instance.exports);
      await dir.create(recursive: true);
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
      final file = File('${dir.path}/oc_house_reading_$stamp.json');
      await file.writeAsString(jsonEncode({
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'progress': progress,
        'pages': pages,
        'finished': finished,
        'bookmarks': bookmarks.toList(),
      }), flush: true);
      return file.path;
    } catch (e) {
      CrashReporter.record('ReaderStore.export', e);
      return null;
    }
  }
}
