import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_paths.dart';
import 'crash_reporter.dart';

/// 全局设置：音量、音效、服务器地址、阅读偏好。
///
/// 全部持久化到 `files/state/settings.json`（永久目录）。
class AppSettings extends ChangeNotifier {
  static const String defaultServer =
      'https://chumianyi.github.io/oc-house-res/manifest.json';

  /// 默认服务器在部分地区解析不稳，主地址不通时依次退到这些镜像。
  /// 只在用户没有自定义服务器时启用。
  static const List<String> mirrorServers = <String>[
    'https://afb104c58108781fe.app.workbuddy.host/manifest.json?sharecode=2KCPW2INWB',
  ];

  bool masterSound = true;
  bool sfxEnabled = true;
  double bgmVolume = 0.55;
  double sfxVolume = 0.8;

  String serverUrl = defaultServer;

  double readerFontSize = 19;
  bool readerDark = false;
  bool readerBackup = true;

  bool finishedOnboarding = false;

  AppSettings._();

  static final AppSettings instance = AppSettings._();

  Future<void> load() async {
    try {
      final file = File(AppPaths.instance.settingsFile);
      if (!await file.exists()) return;
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return;
      final map = raw.cast<String, dynamic>();
      masterSound = map['masterSound'] as bool? ?? masterSound;
      sfxEnabled = map['sfxEnabled'] as bool? ?? sfxEnabled;
      bgmVolume = (map['bgmVolume'] as num?)?.toDouble() ?? bgmVolume;
      sfxVolume = (map['sfxVolume'] as num?)?.toDouble() ?? sfxVolume;
      serverUrl = map['serverUrl'] as String? ?? serverUrl;
      readerFontSize = (map['readerFontSize'] as num?)?.toDouble() ?? readerFontSize;
      readerDark = map['readerDark'] as bool? ?? readerDark;
      readerBackup = map['readerBackup'] as bool? ?? readerBackup;
      finishedOnboarding = map['finishedOnboarding'] as bool? ?? finishedOnboarding;
    } catch (e) {
      CrashReporter.record('Settings.load', e);
    }
    notifyListeners();
  }

  Future<void> save() async {
    try {
      final file = File(AppPaths.instance.settingsFile);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'masterSound': masterSound,
        'sfxEnabled': sfxEnabled,
        'bgmVolume': bgmVolume,
        'sfxVolume': sfxVolume,
        'serverUrl': serverUrl,
        'readerFontSize': readerFontSize,
        'readerDark': readerDark,
        'readerBackup': readerBackup,
        'finishedOnboarding': finishedOnboarding,
      }), flush: true);
    } catch (e) {
      CrashReporter.record('Settings.save', e);
    }
  }

  Future<void> update(void Function() mutate) async {
    mutate();
    notifyListeners();
    await save();
  }

  /// 总音量开关关闭时，BGM 与音效都静音。
  double get effectiveBgm => masterSound ? bgmVolume : 0;
  double get effectiveSfx => (masterSound && sfxEnabled) ? sfxVolume : 0;

  String get manifestUrl {
    final trimmed = serverUrl.trim();
    if (trimmed.isEmpty) return defaultServer;
    // 带 query 的地址（镜像带 sharecode）要先按 path 判断，不能直接 endsWith。
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && parsed.path.endsWith('.json')) return trimmed;
    if (trimmed.endsWith('/')) return '${trimmed}manifest.json';
    return '$trimmed/manifest.json';
  }
}
