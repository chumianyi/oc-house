import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import '../core/app_paths.dart';
import '../core/crash_reporter.dart';
import '../core/hash_utils.dart';
import 'models.dart';
import 'pack.dart';

enum RepoStatus { booting, ready, missing, error }

class InstallRecord {
  InstallRecord({
    required this.packVersion,
    required this.formatVersion,
    required this.dir,
    required this.installedAt,
    required this.files,
    required this.totalBytes,
    required this.origin,
  });

  final String packVersion;
  final int formatVersion;
  final String dir;
  final String installedAt;
  final Map<String, PackFile> files;
  final int totalBytes;
  final String origin;

  Map<String, dynamic> toJson() => {
        'packVersion': packVersion,
        'formatVersion': formatVersion,
        'dir': dir,
        'installedAt': installedAt,
        'totalBytes': totalBytes,
        'origin': origin,
        'files': files.values
            .map((f) => {'path': f.path, 'size': f.size, 'sha256': f.sha256})
            .toList(),
      };

  static InstallRecord? fromJson(Map<String, dynamic> json) {
    final j = J(json);
    if (j.str('packVersion').isEmpty || j.str('dir').isEmpty) return null;
    final files = <String, PackFile>{};
    for (final item in J.asList(json['files'])) {
      final f = PackFile.fromJson(J.asMap(item));
      if (f.path.isNotEmpty) files[f.path] = f;
    }
    return InstallRecord(
      packVersion: j.str('packVersion'),
      formatVersion: j.int2('formatVersion', 1),
      dir: j.str('dir'),
      installedAt: j.str('installedAt'),
      files: files,
      totalBytes: j.int2('totalBytes'),
      origin: j.str('origin', 'unknown'),
    );
  }
}

class InstallResult {
  InstallResult({
    required this.ok,
    required this.message,
    this.version,
    this.warnings = const [],
  });

  final bool ok;
  final String message;
  final String? version;
  final List<String> warnings;
}

class VerifyReport {
  VerifyReport({
    required this.ok,
    required this.checked,
    required this.problems,
    required this.bytes,
  });

  final bool ok;
  final int checked;
  final List<String> problems;
  final int bytes;

  String get summary {
    if (ok) return '校验通过 · $checked 个文件 · ${HashUtils.sizeText(bytes)}';
    return '发现 ${problems.length} 处异常';
  }
}

/// 资源仓库：安装、切换、回滚、校验、加载。
class ResourceRepository extends ChangeNotifier {
  ResourceRepository._();

  static final ResourceRepository instance = ResourceRepository._();

  /// 当前 App 能读取的最高资源格式版本。
  static const int appFormatCeiling = 2;
  static const String appVersion = '1.0.0';

  RepoStatus status = RepoStatus.booting;
  ResourcePack? pack;
  InstallRecord? current;
  InstallRecord? previous;
  String? lastError;
  bool busy = false;

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Future<void> boot() async {
    status = RepoStatus.booting;
    notifyListeners();
    try {
      await AppPaths.instance.ensure();
      await _loadState();
      if (current == null) {
        status = RepoStatus.missing;
        notifyListeners();
        return;
      }
      final dir = _absolute(current!.dir);
      final loaded = await _tryLoad(dir, current!.packVersion);
      if (loaded != null) {
        pack = loaded;
        status = RepoStatus.ready;
        lastError = null;
        notifyListeners();
        revision.value++;
        return;
      }
      // 当前版本损坏：尝试回退到上一个可用版本。
      if (previous != null) {
        final prevDir = _absolute(previous!.dir);
        final prevPack = await _tryLoad(prevDir, previous!.packVersion);
        if (prevPack != null) {
          final broken = current;
          current = previous;
          previous = broken;
          pack = prevPack;
          status = RepoStatus.ready;
          lastError = '检测到资源包损坏，已自动切换到上一可用版本';
          await _saveState();
          notifyListeners();
          revision.value++;
          return;
        }
      }
      status = RepoStatus.error;
      lastError = '本地资源包无法读取，请重新下载或导入资源包';
      notifyListeners();
    } catch (e, s) {
      CrashReporter.record('Repository.boot', e, s);
      status = RepoStatus.error;
      lastError = '资源初始化失败：$e';
      notifyListeners();
    }
  }

  Future<ResourcePack?> _tryLoad(String dir, String version) async {
    try {
      if (!await Directory(dir).exists()) return null;
      final loaded = await ResourcePack.load(dir, fallbackVersion: version);
      if (loaded.parts.isEmpty && loaded.chapters.isEmpty && loaded.levels.isEmpty) {
        return null;
      }
      return loaded;
    } catch (e, s) {
      CrashReporter.record('Repository.load', e, s);
      return null;
    }
  }

  String _absolute(String dir) =>
      dir.startsWith('/') ? dir : '${AppPaths.instance.root}/$dir';

  String _relative(String dir) => dir.startsWith(AppPaths.instance.root)
      ? dir.substring(AppPaths.instance.root.length + 1)
      : dir;

  Future<void> _loadState() async {
    current = null;
    previous = null;
    final file = File(AppPaths.instance.installStateFile);
    if (!await file.exists()) return;
    try {
      final raw = J.asMap(jsonDecode(await file.readAsString()));
      final c = J.asMap(raw['current']);
      final p = J.asMap(raw['previous']);
      if (c.isNotEmpty) current = InstallRecord.fromJson(c);
      if (p.isNotEmpty) previous = InstallRecord.fromJson(p);
    } catch (e) {
      CrashReporter.record('Repository.loadState', e);
    }
  }

  Future<void> _saveState() async {
    try {
      final file = File(AppPaths.instance.installStateFile);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'current': current?.toJson(),
        'previous': previous?.toJson(),
        'savedAt': DateTime.now().toIso8601String(),
      }), flush: true);
    } catch (e) {
      CrashReporter.record('Repository.saveState', e);
    }
  }

  /// 从 ZIP 安装。origin 仅用于记录来源（update / import）。
  Future<InstallResult> installZip(File zip, {String origin = 'import'}) async {
    if (busy) return InstallResult(ok: false, message: '已有安装任务正在进行');
    busy = true;
    notifyListeners();
    final warnings = <String>[];
    Directory? temp;
    try {
      if (!await zip.exists()) {
        return InstallResult(ok: false, message: '资源包文件已不存在');
      }
      final bytes = await zip.readAsBytes();
      if (bytes.length < 1024) {
        return InstallResult(ok: false, message: '文件体积异常（小于 1KB），不是有效的资源包');
      }
      if (!_looksLikeZip(bytes)) {
        return InstallResult(ok: false, message: '文件格式不正确：不是 ZIP 压缩包');
      }

      final Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes, verify: true);
      } catch (e) {
        return InstallResult(ok: false, message: '资源包解压失败：文件可能已损坏（$e）');
      }

      temp = Directory('${AppPaths.instance.packs}/.tmp_${DateTime.now().millisecondsSinceEpoch}');
      await temp.create(recursive: true);

      final entries = <String, PackFile>{};
      var written = 0;
      for (final entry in archive) {
        if (!entry.isFile) continue;
        final safePath = _sanitize(entry.name);
        if (safePath == null) {
          warnings.add('已跳过非法路径：${entry.name}');
          continue;
        }
        final target = File('${temp.path}/$safePath');
        await target.parent.create(recursive: true);
        final data = entry.content as List<int>;
        await target.writeAsBytes(data, flush: false);
        entries[safePath] = PackFile(
          path: safePath,
          size: data.length,
          sha256: HashUtils.ofBytes(data),
        );
        written += data.length;
      }

      if (entries.isEmpty) {
        await _cleanup(temp);
        return InstallResult(ok: false, message: '资源包是空的，没有任何文件');
      }

      final packJsonFile = File('${temp.path}/pack.json');
      if (!await packJsonFile.exists()) {
        await _cleanup(temp);
        return InstallResult(ok: false, message: '缺少必要文件 pack.json，不是 OC屋 资源包');
      }

      Map<String, dynamic> packJson;
      try {
        packJson = J.asMap(jsonDecode(await packJsonFile.readAsString()));
      } catch (e) {
        await _cleanup(temp);
        return InstallResult(ok: false, message: 'pack.json 解析失败，资源包已损坏');
      }
      final pj = J(packJson);
      final version = pj.str('packVersion');
      final format = pj.int2('formatVersion', 0);
      if (version.isEmpty) {
        await _cleanup(temp);
        return InstallResult(ok: false, message: 'pack.json 缺少 packVersion 版本号');
      }
      if (format <= 0 || format > appFormatCeiling) {
        await _cleanup(temp);
        return InstallResult(
          ok: false,
          message: '资源格式版本不兼容：资源包为 v$format，本应用支持 1 ~ $appFormatCeiling',
        );
      }

      // 必要目录完整性
      final required = [
        'index/parts.json',
        'index/skeleton.json',
        'index/story.json',
        'index/levels.json',
        'index/audio.json',
        'index/diary.json',
      ];
      final missing = required.where((p) => !entries.containsKey(p)).toList();
      if (missing.isNotEmpty) {
        await _cleanup(temp);
        return InstallResult(
          ok: false,
          message: '资源包缺少必要的索引文件：${missing.join('、')}',
        );
      }

      // 载荷摘要（SHA-256 全量指纹）
      final declaredDigest = J.asMap(packJson['payload']).isEmpty
          ? ''
          : J(J.asMap(packJson['payload'])).str('digest');
      final actualDigest = computeDigest(entries);
      if (declaredDigest.isNotEmpty && declaredDigest != actualDigest) {
        await _cleanup(temp);
        return InstallResult(
          ok: false,
          message: 'SHA-256 校验不通过：资源包内容与清单不一致，可能被篡改或传输损坏',
        );
      }
      if (declaredDigest.isEmpty) {
        warnings.add('资源包未内置内容摘要，已记录本次计算结果');
      }

      final targetDir = AppPaths.instance.packDir(version);
      final target = Directory(targetDir);
      if (await target.exists()) {
        await target.delete(recursive: true);
      }
      await temp.rename(targetDir);
      temp = null;

      final record = InstallRecord(
        packVersion: version,
        formatVersion: format,
        dir: _relative(targetDir),
        installedAt: DateTime.now().toIso8601String(),
        files: entries,
        totalBytes: written,
        origin: origin,
      );

      final old = current;
      if (old != null && old.packVersion != version) {
        previous = old;
        await _pruneOldVersions(keep: {version, old.packVersion});
      } else if (old != null) {
        previous = previous ?? old;
      }
      current = record;
      await _saveState();

      final loaded = await _tryLoad(targetDir, version);
      if (loaded == null) {
        return InstallResult(ok: false, message: '资源包已解压但无法读取，请重试或换一条下载线路');
      }
      pack = loaded;
      status = RepoStatus.ready;
      lastError = null;
      revision.value++;
      return InstallResult(
        ok: true,
        message: '资源包 v$version 安装完成',
        version: version,
        warnings: warnings,
      );
    } catch (e, s) {
      CrashReporter.record('Repository.installZip', e, s);
      return InstallResult(ok: false, message: '安装失败：$e');
    } finally {
      if (temp != null) await _cleanup(temp);
      busy = false;
      notifyListeners();
    }
  }

  /// 采纳一个已经解包好的目录（差分更新产物）。
  Future<InstallResult> adoptDirectory(String dirPath, {String origin = 'delta'}) async {
    if (busy) return InstallResult(ok: false, message: '正在处理其他任务');
    busy = true;
    notifyListeners();
    try {
      final dir = Directory(dirPath);
      if (!await dir.exists()) {
        return InstallResult(ok: false, message: '差分目录不存在');
      }
      final packJsonFile = File('$dirPath/pack.json');
      if (!await packJsonFile.exists()) {
        return InstallResult(ok: false, message: '差分目录缺少 pack.json');
      }
      final packJson = J.asMap(jsonDecode(await packJsonFile.readAsString()));
      final pj = J(packJson);
      final version = pj.str('packVersion');
      final format = pj.int2('formatVersion', 0);
      if (version.isEmpty || format <= 0) {
        return InstallResult(ok: false, message: '差分目录的版本信息不完整');
      }
      final entries = <String, PackFile>{};
      var bytes = 0;
      await for (final entity in dir.list(recursive: true)) {
        if (entity is! File) continue;
        final rel = entity.path.substring(dir.path.length + 1);
        final size = await entity.length();
        entries[rel] = PackFile(
          path: rel,
          size: size,
          sha256: await HashUtils.ofFile(entity.path),
        );
        bytes += size;
      }
      final required = [
        'index/parts.json',
        'index/skeleton.json',
        'index/story.json',
        'index/levels.json',
        'index/audio.json',
        'index/diary.json',
      ];
      final missing = required.where((p) => !entries.containsKey(p)).toList();
      if (missing.isNotEmpty) {
        return InstallResult(ok: false, message: '差分结果缺少索引文件：${missing.join('、')}');
      }
      final declared = J.asMap(packJson['payload']).isEmpty
          ? ''
          : J(J.asMap(packJson['payload'])).str('digest');
      if (declared.isNotEmpty && declared != computeDigest(entries)) {
        return InstallResult(ok: false, message: '差分结果 SHA-256 校验不通过');
      }

      final targetDir = AppPaths.instance.packDir(version);
      if (dir.path != targetDir) {
        final target = Directory(targetDir);
        if (await target.exists()) await target.delete(recursive: true);
        await dir.rename(targetDir);
      }
      final record = InstallRecord(
        packVersion: version,
        formatVersion: format,
        dir: _relative(targetDir),
        installedAt: DateTime.now().toIso8601String(),
        files: entries,
        totalBytes: bytes,
        origin: origin,
      );
      final old = current;
      if (old != null && old.packVersion != version) {
        previous = old;
        await _pruneOldVersions(keep: {version, old.packVersion});
      }
      current = record;
      await _saveState();
      final loaded = await _tryLoad(targetDir, version);
      if (loaded == null) {
        return InstallResult(ok: false, message: '差分资源无法读取');
      }
      pack = loaded;
      status = RepoStatus.ready;
      revision.value++;
      return InstallResult(ok: true, message: '已切换到 v$version', version: version);
    } catch (e, s) {
      CrashReporter.record('Repository.adoptDirectory', e, s);
      return InstallResult(ok: false, message: '差分安装失败：$e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  bool _looksLikeZip(List<int> bytes) =>
      bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;

  String? _sanitize(String name) {
    var path = name.replaceAll('\\', '/');
    while (path.startsWith('/')) {
      path = path.substring(1);
    }
    if (path.isEmpty) return null;
    if (path.contains('..')) return null;
    if (path.endsWith('/')) return null;
    return path;
  }

  Future<void> _cleanup(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  Future<void> _pruneOldVersions({required Set<String> keep}) async {
    try {
      final dir = Directory(AppPaths.instance.packs);
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        final name = entity.path.split('/').last;
        if (name.startsWith('.tmp')) {
          await entity.delete(recursive: true);
          continue;
        }
        if (!keep.contains(name)) {
          await entity.delete(recursive: true);
        }
      }
    } catch (e) {
      CrashReporter.record('Repository.prune', e);
    }
  }

  static String computeDigest(Map<String, PackFile> files) {
    // pack.json 是清单自身，不参与自己的指纹（否则自指，永远对不上）。
    final paths = files.keys.where((k) => k != 'pack.json').toList()..sort();
    final buffer = StringBuffer();
    for (final p in paths) {
      final f = files[p]!;
      buffer.writeln('${f.path}\u0000${f.size}\u0000${f.sha256}');
    }
    return HashUtils.ofString(buffer.toString());
  }

  /// 全量完整性校验：逐文件比对大小与 SHA-256。
  Future<VerifyReport> verifyAll() async {
    final record = current;
    if (record == null) {
      return VerifyReport(ok: false, checked: 0, problems: const ['本地没有已安装的资源包'], bytes: 0);
    }
    if (record.files.isEmpty) {
      // 老版本未记录文件表：按目录扫描给出基础结论。
      final dir = Directory(_absolute(record.dir));
      if (!await dir.exists()) {
        return VerifyReport(ok: false, checked: 0, problems: const ['资源目录不存在'], bytes: 0);
      }
      return VerifyReport(ok: true, checked: 0, problems: const [], bytes: 0);
    }
    final problems = <String>[];
    var checked = 0;
    var bytes = 0;
    for (final entry in record.files.entries) {
      final file = File('${_absolute(record.dir)}/${entry.key}');
      if (!await file.exists()) {
        problems.add('缺失：${entry.key}');
        continue;
      }
      final size = await file.length();
      if (size != entry.value.size) {
        problems.add('大小不符：${entry.key}');
        continue;
      }
      final hash = await HashUtils.ofFile(file.path);
      if (hash != entry.value.sha256) {
        problems.add('内容被修改：${entry.key}');
        continue;
      }
      checked++;
      bytes += size;
    }
    return VerifyReport(ok: problems.isEmpty, checked: checked, problems: problems, bytes: bytes);
  }

  /// 一键回滚到上一可用版本。
  Future<InstallResult> rollback() async {
    if (busy) return InstallResult(ok: false, message: '正在处理其他任务');
    final prev = previous;
    if (prev == null) {
      return InstallResult(ok: false, message: '没有可回滚的历史版本');
    }
    busy = true;
    notifyListeners();
    try {
      final dir = _absolute(prev.dir);
      final loaded = await _tryLoad(dir, prev.packVersion);
      if (loaded == null) {
        return InstallResult(ok: false, message: '上一版本文件已损坏，无法回滚');
      }
      final old = current;
      current = prev;
      previous = old;
      pack = loaded;
      status = RepoStatus.ready;
      await _saveState();
      revision.value++;
      return InstallResult(
        ok: true,
        message: '已回滚到 v${prev.packVersion}',
        version: prev.packVersion,
      );
    } catch (e, s) {
      CrashReporter.record('Repository.rollback', e, s);
      return InstallResult(ok: false, message: '回滚失败：$e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// 供破包修复：删除当前安装记录，让应用回到缺失引导。
  Future<void> resetToMissing() async {
    current = null;
    pack = null;
    status = RepoStatus.missing;
    await _saveState();
    notifyListeners();
  }
}
