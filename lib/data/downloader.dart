import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_paths.dart';
import '../core/audio_controller.dart';
import '../core/hash_utils.dart';
import 'models.dart';

enum DownloadPhase {
  idle,
  connecting,
  downloading,
  verifying,
  done,
  failed,
  canceled,
}

class DownloadStatus {
  const DownloadStatus({
    this.phase = DownloadPhase.idle,
    this.received = 0,
    this.total = 0,
    this.speed = 0,
    this.lineName = '',
    this.lineId = '',
    this.lineIndex = 0,
    this.lineCount = 0,
    this.attempt = 0,
    this.error,
    this.message = '',
    this.verified = false,
  });

  final DownloadPhase phase;
  final int received;
  final int total;
  final double speed;
  final String lineName;
  final String lineId;
  final int lineIndex;
  final int lineCount;
  final int attempt;
  final String? error;
  final String message;
  final bool verified;

  double get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;

  String get speedText {
    if (speed <= 0) return '—';
    final kb = speed / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB/s';
    return '${(kb / 1024).toStringAsFixed(2)} MB/s';
  }

  String get receivedText => HashUtils.sizeText(received);
  String get totalText => total > 0 ? HashUtils.sizeText(total) : '未知';

  DownloadStatus copyWith({
    DownloadPhase? phase,
    int? received,
    int? total,
    double? speed,
    String? lineName,
    String? lineId,
    int? lineIndex,
    int? lineCount,
    int? attempt,
    String? error,
    String? message,
    bool? verified,
  }) {
    return DownloadStatus(
      phase: phase ?? this.phase,
      received: received ?? this.received,
      total: total ?? this.total,
      speed: speed ?? this.speed,
      lineName: lineName ?? this.lineName,
      lineId: lineId ?? this.lineId,
      lineIndex: lineIndex ?? this.lineIndex,
      lineCount: lineCount ?? this.lineCount,
      attempt: attempt ?? this.attempt,
      error: error,
      message: message ?? this.message,
      verified: verified ?? this.verified,
    );
  }
}

class DownloadException implements Exception {
  DownloadException(this.message, {this.kind = DownloadErrorKind.network});

  final String message;
  final DownloadErrorKind kind;

  @override
  String toString() => message;
}

enum DownloadErrorKind { network, hashMismatch, disk, canceled, server }

/// 一次资源包下载会话。
///
/// - 多线路队列：主线路失败自动切换备用线路（可跨线路续传，因为按字节区间请求）
/// - 断点续传：`.part` 文件跨进程保留
/// - 取消：即时中断 socket 与写盘
/// - 完成后强制 SHA-256 校验，不通过直接删除
class DownloadSession {
  DownloadSession({
    required this.manifest,
    this.onLineMessage,
  });

  final UpdateManifest manifest;
  final void Function(String message)? onLineMessage;

  final ValueNotifier<DownloadStatus> status =
      ValueNotifier<DownloadStatus>(const DownloadStatus());

  HttpClient? _client;
  bool _canceled = false;
  RandomAccessFile? _raf;

  String get _destPath =>
      '${AppPaths.instance.downloads}/${manifest.fileName}.part';

  void cancel() {
    _canceled = true;
    try {
      _client?.close(force: true);
    } catch (_) {}
    try {
      _raf?.closeSync();
    } catch (_) {}
    status.value = status.value.copyWith(
      phase: DownloadPhase.canceled,
      message: '已取消下载，已下载的部分会保留，下次可继续',
      speed: 0,
    );
  }

  List<DownloadChannel> _lineQueue() {
    final direct = manifest.channels.where((c) => c.available && c.url.isNotEmpty).toList();
    if (direct.isEmpty && manifest.url.isNotEmpty) {
      return [
        DownloadChannel(id: 'manifest', name: '主线路', url: manifest.url, available: true),
      ];
    }
    return direct;
  }

  Future<File> start() async {
    final lines = _lineQueue();
    if (lines.isEmpty) {
      throw DownloadException('清单里没有可用的直连下载线路', kind: DownloadErrorKind.server);
    }
    var lastError = '未知错误';
    for (var i = 0; i < lines.length; i++) {
      if (_canceled) throw DownloadException('已取消', kind: DownloadErrorKind.canceled);
      final line = lines[i];
      status.value = status.value.copyWith(
        phase: DownloadPhase.connecting,
        lineName: line.name,
        lineId: line.id,
        lineIndex: i + 1,
        lineCount: lines.length,
        attempt: i + 1,
        message: '正在连接 ${line.name}',
        speed: 0,
      );
      try {
        final file = await _downloadFrom(line, i + 1, lines.length);
        return file;
      } on DownloadException catch (e) {
        if (e.kind == DownloadErrorKind.canceled) rethrow;
        lastError = e.message;
        await DownloadLog.write(line.url, e.message, extra: {
          'line': line.name,
          'pack': manifest.packVersion,
        });
        onLineMessage?.call('${line.name} 下载失败：${e.message}');
        if (i == lines.length - 1) break;
        await Future<void>.delayed(const Duration(milliseconds: 400));
      } catch (e) {
        lastError = '$e';
        await DownloadLog.write(line.url, e, extra: {'line': line.name});
        onLineMessage?.call('${line.name} 下载失败');
      }
    }
    status.value = status.value.copyWith(
      phase: DownloadPhase.failed,
      error: lastError,
      message: '所有线路都失败了',
      speed: 0,
    );
    throw DownloadException('所有下载线路均失败：$lastError');
  }

  Future<File> _downloadFrom(DownloadChannel line, int index, int count) async {
    final destFile = File(_destPath);
    await destFile.parent.create(recursive: true);
    var existing = 0;
    if (await destFile.exists()) {
      existing = await destFile.length();
    }
    final expected = manifest.size;
    if (expected > 0 && existing > expected) {
      await destFile.delete();
      existing = 0;
    }
    if (expected > 0 && existing == expected) {
      status.value = status.value.copyWith(
        phase: DownloadPhase.verifying,
        received: existing,
        total: expected,
        message: '发现已下载完整的临时文件，正在校验',
      );
      return _verify(destFile);
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 45)
      ..userAgent = 'OCHouse/1.0 (Android; Dart)';
    _client = client;

    try {
      final request = await client.getUrl(Uri.parse(line.url));
      if (existing > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existing-');
      }
      final response = await request.close();

      if (response.statusCode == 416) {
        // 服务器认为区间越界：删除半包重来。
        await destFile.delete();
        throw DownloadException('断点信息失效，需要重新开始', kind: DownloadErrorKind.network);
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw DownloadException('服务器返回 HTTP ${response.statusCode}',
            kind: DownloadErrorKind.server);
      }

      final isResume = response.statusCode == 206;
      if (!isResume) existing = 0;
      final contentLength = response.contentLength;
      final total = contentLength > 0 ? contentLength + existing : expected;

      status.value = status.value.copyWith(
        phase: DownloadPhase.downloading,
        received: existing,
        total: total,
        lineName: line.name,
        lineIndex: index,
        lineCount: count,
        message: isResume ? '断点续传中' : '下载中',
        speed: 0,
      );

      final raf = await destFile.open(mode: FileMode.append);
      _raf = raf;
      var received = existing;
      var lastTick = DateTime.now();
      var lastBytes = received;
      var idleSince = DateTime.now();

      await for (final chunk in response) {
        if (_canceled) {
          await raf.close();
          _raf = null;
          throw DownloadException('已取消', kind: DownloadErrorKind.canceled);
        }
        await raf.writeFrom(chunk);
        received += chunk.length;
        idleSince = DateTime.now();
        final now = DateTime.now();
        final dt = now.difference(lastTick).inMilliseconds;
        if (dt >= 320) {
          final speed = (received - lastBytes) / (dt / 1000);
          lastTick = now;
          lastBytes = received;
          status.value = status.value.copyWith(
            received: received,
            total: total > 0 ? total : received,
            speed: speed,
          );
        }
        if (DateTime.now().difference(idleSince).inSeconds > 60) {
          break;
        }
      }
      await raf.close();
      _raf = null;

      if (_canceled) {
        throw DownloadException('已取消', kind: DownloadErrorKind.canceled);
      }
      if (total > 0 && received < total) {
        throw DownloadException(
          '下载中断（$received / $total 字节），已保留断点',
          kind: DownloadErrorKind.network,
        );
      }

      status.value = status.value.copyWith(
        phase: DownloadPhase.verifying,
        received: received,
        total: total > 0 ? total : received,
        message: '正在校验 SHA-256',
        speed: 0,
      );
      return await _verify(destFile);
    } on SocketException catch (e) {
      throw DownloadException('网络中断：${e.message}', kind: DownloadErrorKind.network);
    } on HandshakeException catch (e) {
      throw DownloadException('TLS 握手失败：${e.message}', kind: DownloadErrorKind.network);
    } catch (e) {
      if (e is DownloadException) rethrow;
      throw DownloadException('下载异常：$e', kind: DownloadErrorKind.network);
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  Future<File> _verify(File file) async {
    final expected = manifest.sha256.toLowerCase();
    final actual = await HashUtils.ofFile(file.path);
    if (expected.isNotEmpty && actual != expected) {
      try {
        await file.delete();
      } catch (_) {}
      status.value = status.value.copyWith(
        phase: DownloadPhase.failed,
        error: 'hash-mismatch',
        message: '资源包损坏（校验不通过）',
        verified: false,
        speed: 0,
      );
      await DownloadLog.write(manifest.url, 'SHA-256 不匹配', extra: {
        'expected': expected,
        'actual': actual,
        'pack': manifest.packVersion,
      });
      throw DownloadException('资源包损坏：SHA-256 校验不通过', kind: DownloadErrorKind.hashMismatch);
    }
    status.value = status.value.copyWith(
      phase: DownloadPhase.done,
      verified: true,
      message: '校验通过',
      received: await file.length(),
      total: await file.length(),
      speed: 0,
    );
    return file;
  }
}
