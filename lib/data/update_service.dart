import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_paths.dart';
import '../core/app_settings.dart';
import '../core/audio_controller.dart';
import '../core/crash_reporter.dart';
import '../core/hash_utils.dart';
import 'models.dart';
import 'repository.dart';

enum CheckOutcome { available, upToDate, networkError, parseError, serverError }

class CheckResult {
  const CheckResult(this.outcome, {this.manifest, this.message});

  final CheckOutcome outcome;
  final UpdateManifest? manifest;
  final String? message;

  bool get hasUpdate => outcome == CheckOutcome.available;
}

class UpdateService {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  CheckResult? lastResult;

  Future<CheckResult> check({String? urlOverride, bool force = false}) async {
    final urls = <String>[urlOverride ?? AppSettings.instance.manifestUrl];
    if (urlOverride == null) {
      for (final mirror in AppSettings.mirrorServers) {
        if (!urls.contains(mirror)) urls.add(mirror);
      }
    }

    CheckResult? lastError;
    for (var i = 0; i < urls.length; i++) {
      final url = urls[i];
      try {
        final manifest = await _fetch(url);
        final local = ResourceRepository.instance.current;
        final CheckResult result;
        if (local == null) {
          result = CheckResult(CheckOutcome.available, manifest: manifest);
        } else if (compareVersions(manifest.packVersion, local.packVersion) > 0) {
          result = CheckResult(CheckOutcome.available, manifest: manifest);
        } else {
          result = CheckResult(CheckOutcome.upToDate, manifest: manifest);
        }
        lastResult = result;
        return result;
      } on _ManifestNetworkError catch (e) {
        lastError = CheckResult(CheckOutcome.networkError, message: e.message);
      } on _ManifestParseError catch (e) {
        lastError = CheckResult(CheckOutcome.parseError, message: e.message);
      } catch (e) {
        lastError = CheckResult(CheckOutcome.serverError, message: '$e');
      }
      if (i + 1 < urls.length) {
        // 主地址不通就换镜像，别让用户卡在启动页。
        debugPrint('清单获取失败，切换镜像：$url');
      }
    }

    lastResult = lastError ??
        const CheckResult(CheckOutcome.serverError, message: '所有线路都没有返回清单');
    return lastResult!;
  }

  Future<bool> hasNetwork() async {
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final request = await client.headUrl(Uri.parse(AppSettings.instance.manifestUrl));
      final res = await request.close().timeout(const Duration(seconds: 8));
      await res.drain<void>();
      client.close(force: true);
      return res.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  Future<UpdateManifest> _fetch(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = 'OCHouse/1.0';
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw _ManifestNetworkError('服务器返回 HTTP ${response.statusCode}');
      }
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw _ManifestParseError('清单格式错误：根节点不是对象');
      }
      final manifest = UpdateManifest.fromJson(decoded.cast<String, dynamic>());
      if (manifest.packVersion.isEmpty || manifest.packVersion == '0.0.0') {
        throw _ManifestParseError('清单缺少 packVersion 字段');
      }
      return manifest;
    } on SocketException catch (e) {
      throw _ManifestNetworkError('无法连接到资源服务器：${e.message}');
    } on HandshakeException catch (e) {
      throw _ManifestNetworkError('TLS 握手失败：${e.message}');
    } on TimeoutException {
      throw _ManifestNetworkError('请求超时，请检查网络或稍后重试');
    } on FormatException catch (e) {
      throw _ManifestParseError('清单 JSON 解析失败：${e.message}');
    } finally {
      client.close(force: true);
    }
  }
}

class _ManifestNetworkError implements Exception {
  _ManifestNetworkError(this.message);
  final String message;
}

class _ManifestParseError implements Exception {
  _ManifestParseError(this.message);
  final String message;
}

/// 差分更新：只下载与本地版本不同的文件，落到新版本目录，失败整体回退。
class DeltaUpdater {
  DeltaUpdater({required this.manifest});

  final UpdateManifest manifest;
  final ValueNotifier<DeltaStatus> status = ValueNotifier<DeltaStatus>(const DeltaStatus());

  bool _canceled = false;

  void cancel() {
    _canceled = true;
  }

  Future<bool> run() async {
    final local = ResourceRepository.instance.current;
    if (local == null || manifest.files.isEmpty || manifest.rawBase.isEmpty) {
      return false;
    }
    final currentDir = Directory('${AppPaths.instance.root}/${local.dir}');
    if (!await currentDir.exists()) return false;

    final changed = <PackFile>[];
    var totalBytes = 0;
    for (final file in manifest.files) {
      final localFile = local.files[file.path];
      if (localFile == null || localFile.sha256 != file.sha256 || localFile.size != file.size) {
        changed.add(file);
        totalBytes += file.size;
      }
    }
    if (changed.isEmpty) {
      status.value = const DeltaStatus(phase: 'done', message: '没有需要更新的文件');
      return true;
    }

    status.value = DeltaStatus(
      phase: 'copying',
      totalFiles: changed.length,
      totalBytes: totalBytes,
      message: '正在准备差分目录',
    );

    final tempDir = Directory('${AppPaths.instance.packs}/.delta_${DateTime.now().millisecondsSinceEpoch}');
    try {
      await tempDir.create(recursive: true);
      await _copyDirectory(currentDir, tempDir);
      if (_canceled) return false;

      var doneBytes = 0;
      var doneFiles = 0;
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15)
        ..userAgent = 'OCHouse/1.0';

      for (final file in changed) {
        if (_canceled) return false;
        final url = _join(manifest.rawBase, file.path);
        final target = File('${tempDir.path}/${file.path}');
        await target.parent.create(recursive: true);
        status.value = status.value.copyWith(
          phase: 'downloading',
          message: '正在更新 ${file.path}',
          doneFiles: doneFiles,
          doneBytes: doneBytes,
          currentFile: file.path,
        );
        try {
          final request = await client.getUrl(Uri.parse(url));
          final response = await request.close().timeout(const Duration(seconds: 30));
          if (response.statusCode != 200) {
            throw 'HTTP ${response.statusCode}';
          }
          final sink = target.openWrite();
          var received = 0;
          await for (final chunk in response) {
            if (_canceled) {
              await sink.close();
              return false;
            }
            sink.add(chunk);
            received += chunk.length;
            doneBytes += chunk.length;
            status.value = status.value.copyWith(
              doneBytes: doneBytes,
              doneFiles: doneFiles,
            );
          }
          await sink.flush();
          await sink.close();
          final hash = await HashUtils.ofFile(target.path);
          if (hash != file.sha256) {
            throw 'SHA-256 不匹配';
          }
          doneFiles++;
        } catch (e) {
          await DownloadLog.write(url, e, extra: {'mode': 'delta', 'file': file.path});
          throw DeltaException('差分文件 ${file.path} 更新失败：$e');
        }
      }
      client.close(force: true);

      // 差分目录里还留着上一版的 pack.json，必须换成与 manifest 一致的新清单：
      // 否则装完版本号会退回上一版，完整性校验也会报「pack.json 被修改」。
      final newPack = <String, dynamic>{
        'name': 'OC屋 资源包',
        'packVersion': manifest.packVersion,
        'formatVersion': manifest.formatVersion,
        'createdAt': DateTime.now().toIso8601String(),
        'payload': {
          'digest': _expectedDigest(manifest),
          'fileCount': manifest.files.length,
          'bytes': manifest.files.fold<int>(0, (a, f) => a + f.size),
        },
        'files': [
          for (final f in manifest.files)
            {'path': f.path, 'size': f.size, 'sha256': f.sha256},
        ],
      };
      await File('${tempDir.path}/pack.json')
          .writeAsString(const JsonEncoder.withIndent(' ').convert(newPack), flush: true);

      // 差分后整体指纹校验
      final rebuilt = <String, PackFile>{};
      await for (final entity in tempDir.list(recursive: true)) {
        if (entity is! File) continue;
        final rel = entity.path.substring(tempDir.path.length + 1);
        final size = await entity.length();
        rebuilt[rel] = PackFile(path: rel, size: size, sha256: await HashUtils.ofFile(entity.path));
      }
      status.value = status.value.copyWith(phase: 'verifying', message: '正在校验差分结果');
      final digest = ResourceRepository.computeDigest(rebuilt);
      final expectedDigest = manifest.files.isEmpty ? '' : _expectedDigest(manifest);
      if (expectedDigest.isNotEmpty && digest != expectedDigest) {
        throw DeltaException('差分结果校验失败');
      }

      final targetDir = AppPaths.instance.packDir(manifest.packVersion);
      final existing = Directory(targetDir);
      if (await existing.exists()) await existing.delete(recursive: true);
      await tempDir.rename(targetDir);
      status.value = status.value.copyWith(phase: 'done', message: '差分更新完成');
      return true;
    } catch (e, s) {
      CrashReporter.record('DeltaUpdater', e, s);
      status.value = status.value.copyWith(phase: 'failed', message: '$e');
      try {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      } catch (_) {}
      return false;
    }
  }

  String _expectedDigest(UpdateManifest m) {
    // 远端 files 列表的全量摘要，用于校验差分后的目录。
    final map = <String, PackFile>{};
    for (final f in m.files) {
      map[f.path] = f;
    }
    return ResourceRepository.computeDigest(map);
  }

  Future<void> _copyDirectory(Directory from, Directory to) async {
    await for (final entity in from.list(recursive: true)) {
      if (entity is! File) continue;
      final rel = entity.path.substring(from.path.length + 1);
      final target = File('${to.path}/$rel');
      await target.parent.create(recursive: true);
      await entity.copy(target.path);
    }
  }

  String _join(String base, String path) =>
      base.endsWith('/') ? '$base$path' : '$base/$path';
}

class DeltaStatus {
  const DeltaStatus({
    this.phase = 'idle',
    this.totalFiles = 0,
    this.doneFiles = 0,
    this.totalBytes = 0,
    this.doneBytes = 0,
    this.currentFile = '',
    this.message = '',
  });

  final String phase;
  final int totalFiles;
  final int doneFiles;
  final int totalBytes;
  final int doneBytes;
  final String currentFile;
  final String message;

  double get byteProgress => totalBytes > 0 ? (doneBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
  double get countProgress => totalFiles > 0 ? (doneFiles / totalFiles).clamp(0.0, 1.0) : 0.0;

  DeltaStatus copyWith({
    String? phase,
    int? totalFiles,
    int? doneFiles,
    int? totalBytes,
    int? doneBytes,
    String? currentFile,
    String? message,
  }) {
    return DeltaStatus(
      phase: phase ?? this.phase,
      totalFiles: totalFiles ?? this.totalFiles,
      doneFiles: doneFiles ?? this.doneFiles,
      totalBytes: totalBytes ?? this.totalBytes,
      doneBytes: doneBytes ?? this.doneBytes,
      currentFile: currentFile ?? this.currentFile,
      message: message ?? this.message,
    );
  }
}

class DeltaException implements Exception {
  DeltaException(this.message);
  final String message;
  @override
  String toString() => message;
}
