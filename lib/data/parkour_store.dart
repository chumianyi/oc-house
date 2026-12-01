import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_paths.dart';
import '../core/crash_reporter.dart';
import 'models.dart';

class RunRecord {
  RunRecord({
    required this.levelId,
    required this.timeMs,
    required this.skinName,
    required this.at,
  });

  final String levelId;
  final int timeMs;
  final String skinName;
  final DateTime at;

  String get timeText {
    final ms = timeMs % 1000;
    final s = (timeMs ~/ 1000) % 60;
    final m = timeMs ~/ 60000;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${(ms ~/ 10).toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => {
        'levelId': levelId,
        'timeMs': timeMs,
        'skinName': skinName,
        'at': at.toIso8601String(),
      };

  static RunRecord? fromJson(Map<String, dynamic> json) {
    final j = J(json);
    final id = j.str('levelId');
    if (id.isEmpty) return null;
    return RunRecord(
      levelId: id,
      timeMs: j.int2('timeMs'),
      skinName: j.str('skinName', '默认造型'),
      at: DateTime.tryParse(j.str('at')) ?? DateTime.now(),
    );
  }
}

/// 跑酷存档：通关记录、最佳时长、解锁状态、本地排行榜。
class ParkourStore extends ChangeNotifier {
  ParkourStore._();

  static final ParkourStore instance = ParkourStore._();

  final Map<String, int> bestTimes = {};
  final Set<String> cleared = {};
  final Map<String, List<RunRecord>> boards = {};
  int highestUnlocked = 1;
  bool loaded = false;

  Future<void> load() async {
    try {
      final file = File(AppPaths.instance.parkourFile);
      if (await file.exists()) {
        final raw = J.asMap(jsonDecode(await file.readAsString()));
        J.asMap(raw['bestTimes']).forEach((k, v) {
          final ms = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
          if (ms > 0) bestTimes[k] = ms;
        });
        for (final id in J.asList(raw['cleared'])) {
          cleared.add('$id');
        }
        highestUnlocked = J(raw).int2('highestUnlocked', 1);
        for (final item in J.asList(raw['boards'])) {
          final rec = RunRecord.fromJson(J.asMap(item));
          if (rec != null) {
            boards.putIfAbsent(rec.levelId, () => []).add(rec);
          }
        }
        for (final list in boards.values) {
          list.sort((a, b) => a.timeMs.compareTo(b.timeMs));
        }
      }
    } catch (e) {
      CrashReporter.record('ParkourStore.load', e);
    }
    if (highestUnlocked < 1) highestUnlocked = 1;
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final file = File(AppPaths.instance.parkourFile);
      await file.parent.create(recursive: true);
      final all = boards.values.expand((e) => e).toList()
        ..sort((a, b) => b.at.compareTo(a.at));
      final trimmed = all.take(120).toList();
      await file.writeAsString(jsonEncode({
        'bestTimes': bestTimes,
        'cleared': cleared.toList(),
        'highestUnlocked': highestUnlocked,
        'boards': trimmed.map((e) => e.toJson()).toList(),
        'savedAt': DateTime.now().toIso8601String(),
      }), flush: true);
    } catch (e) {
      CrashReporter.record('ParkourStore.save', e);
    }
  }

  bool isUnlocked(int index) => index <= highestUnlocked;

  int? bestTime(String levelId) => bestTimes[levelId];

  List<RunRecord> board(String levelId) => boards[levelId] ?? const [];

  Future<bool> recordRun({
    required String levelId,
    required int levelIndex,
    required int timeMs,
    required String skinName,
    required int totalLevels,
  }) async {
    var isNewBest = false;
    final prev = bestTimes[levelId];
    if (prev == null || timeMs < prev) {
      bestTimes[levelId] = timeMs;
      isNewBest = true;
    }
    cleared.add(levelId);
    if (levelIndex + 1 <= totalLevels && levelIndex + 1 > highestUnlocked) {
      highestUnlocked = levelIndex + 1;
    }
    final list = boards.putIfAbsent(levelId, () => []);
    list.add(RunRecord(
      levelId: levelId,
      timeMs: timeMs,
      skinName: skinName,
      at: DateTime.now(),
    ));
    list.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    if (list.length > 20) list.removeRange(20, list.length);
    await _save();
    notifyListeners();
    return isNewBest;
  }

  Future<void> clearAll() async {
    bestTimes.clear();
    cleared.clear();
    boards.clear();
    highestUnlocked = 1;
    await _save();
    notifyListeners();
  }
}
