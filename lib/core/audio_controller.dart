import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_paths.dart';
import 'app_settings.dart';
import 'crash_reporter.dart';
import 'native_bridge.dart';

/// 全局音频：BGM 单轨循环 + 音效池。
/// 资源包内的音频文件缺失时静默降级，不影响任何页面。
class AudioController {
  AudioController._();

  static final AudioController instance = AudioController._();

  String? _currentBgm;
  bool _missingWarned = false;

  Future<void> playBgm(String? path, {bool restart = false}) async {
    if (path == null) return;
    if (!restart && _currentBgm == path) return;
    _currentBgm = path;
    final vol = AppSettings.instance.effectiveBgm;
    if (vol <= 0.001) {
      await NativeBridge.instance.stopBgm();
      return;
    }
    if (!File(path).existsSync()) {
      if (!_missingWarned) {
        _missingWarned = true;
        debugPrint('BGM 缺失：$path');
      }
      return;
    }
    await NativeBridge.instance.playBgm(path, volume: vol);
  }

  Future<void> sfx(String? path) async {
    if (path == null) return;
    final vol = AppSettings.instance.effectiveSfx;
    if (vol <= 0.001) return;
    if (!File(path).existsSync()) return;
    await NativeBridge.instance.setSfxVolume(vol);
    await NativeBridge.instance.playSfx(path);
  }

  Future<void> applyVolumes() async {
    await NativeBridge.instance.setBgmVolume(AppSettings.instance.effectiveBgm);
    await NativeBridge.instance.setSfxVolume(AppSettings.instance.effectiveSfx);
    if (AppSettings.instance.effectiveBgm <= 0.001) {
      await NativeBridge.instance.pauseBgm();
    } else if (_currentBgm != null) {
      await NativeBridge.instance.resumeBgm();
    }
  }

  Future<void> resume() async {
    if (_currentBgm == null) return;
    if (AppSettings.instance.effectiveBgm <= 0.001) return;
    await NativeBridge.instance.resumeBgm();
  }

  Future<void> pause() => NativeBridge.instance.pauseBgm();

  Future<void> stop() async {
    _currentBgm = null;
    await NativeBridge.instance.stopBgm();
  }

  Future<void> shutdown() async {
    await NativeBridge.instance.stopBgm();
  }
}

/// 下载失败日志：追加写入 files/logs/download.log，设置页可导出。
class DownloadLog {
  DownloadLog._();

  static Future<void> write(String url, Object? error, {Map<String, String>? extra}) async {
    try {
      await Directory(AppPaths.instance.logs).create(recursive: true);
      final file = File(AppPaths.instance.downloadLogFile);
      final buffer = StringBuffer()
        ..writeln('──── ${DateTime.now().toIso8601String()} ────')
        ..writeln('URL: $url')
        ..writeln('ERROR: ${error ?? 'unknown'}');
      if (extra != null) {
        extra.forEach((k, v) => buffer.writeln('$k: $v'));
      }
      await file.writeAsString(buffer.toString(), mode: FileMode.append, flush: true);
      final len = await file.length();
      if (len > 512 * 1024) {
        final content = await file.readAsString();
        await file.writeAsString(content.substring(content.length - 256 * 1024));
      }
    } catch (e) {
      CrashReporter.record('DownloadLog', e);
    }
  }

  static Future<String> read() async {
    try {
      final file = File(AppPaths.instance.downloadLogFile);
      if (!await file.exists()) return '暂无下载失败日志。';
      final text = await file.readAsString();
      return text.trim().isEmpty ? '暂无下载失败日志。' : text;
    } catch (e) {
      return '读取失败：$e';
    }
  }

  static Future<String?> export() async {
    try {
      final content = await read();
      final dir = Directory(AppPaths.instance.exports);
      await dir.create(recursive: true);
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
      final file = File('${dir.path}/oc_house_download_$stamp.txt');
      await file.writeAsString('OC屋 资源下载日志\n导出时间：${DateTime.now()}\n\n$content', flush: true);
      return file.path;
    } catch (e) {
      CrashReporter.record('DownloadLog.export', e);
      return null;
    }
  }
}
