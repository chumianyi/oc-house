import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'app_paths.dart';

/// 崩溃与异常日志。
///
/// 捕获 Flutter 框架异常、引擎异步异常以及 Zone 未捕获异常，
/// 落盘到 `files/logs/crash.log`（永久目录，非缓存），
/// 设置页可一键导出为 .txt 交给开发者。
class CrashReporter {
  CrashReporter._();

  static const int _maxBytes = 512 * 1024;
  static bool _installed = false;

  static void install() {
    if (_installed) return;
    _installed = true;

    final previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      record('FlutterError', details.exception, details.stack ?? StackTrace.current);
      previous?.call(details);
    };

    ui.PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      record('Platform', error, stack);
      return true;
    };

    record('Session', '应用启动 · ${DateTime.now().toIso8601String()}', StackTrace.current);
  }

  static void record(String tag, Object error, [StackTrace? stack]) {
    try {
      final dir = Directory(AppPaths.instance.logs);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = File(AppPaths.instance.crashLogFile);
      final buffer = StringBuffer()
        ..writeln('──────── ${DateTime.now().toIso8601String()} · $tag ────────')
        ..writeln(error.toString());
      if (stack != null) {
        buffer.writeln(stack.toString().split('\n').take(24).join('\n'));
      }
      file.writeAsStringSync(buffer.toString(), mode: FileMode.append, flush: true);
      if (file.lengthSync() > _maxBytes) {
        final content = file.readAsStringSync();
        file.writeAsStringSync(content.substring(content.length - _maxBytes ~/ 2));
      }
    } catch (_) {
      // 日志自身绝不允许再次抛错。
    }
  }

  static Future<String> read() async {
    try {
      final file = File(AppPaths.instance.crashLogFile);
      if (!await file.exists()) {
        return '暂无崩溃日志。\n\n当前版本运行正常，未捕获到任何异常。';
      }
      final content = await file.readAsString();
      if (content.trim().isEmpty) {
        return '暂无崩溃日志。\n\n当前版本运行正常，未捕获到任何异常。';
      }
      return content;
    } catch (e) {
      return '读取日志失败：$e';
    }
  }

  /// 导出到 exports/ 目录并返回文件路径，供系统分享。
  static Future<String?> export() async {
    try {
      final content = await read();
      final dir = Directory(AppPaths.instance.exports);
      if (!await dir.exists()) await dir.create(recursive: true);
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final file = File('${dir.path}/oc_house_crash_$stamp.txt');
      await file.writeAsString(
        'OC屋 崩溃日志导出\n生成时间：${DateTime.now()}\n\n$content',
        flush: true,
      );
      return file.path;
    } catch (e) {
      record('Export', e);
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      final file = File(AppPaths.instance.crashLogFile);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

/// 全局未捕获异常重定向（main 中包裹 runApp 使用）。
void runGuarded(void Function() body) {
  runZonedGuarded(
    body,
    (Object error, StackTrace stack) {
      CrashReporter.record('Zone', error, stack);
    },
  );
}
