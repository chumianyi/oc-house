import 'dart:convert';

import '../core/hash_utils.dart';
import 'models.dart';
import 'pack.dart';

/// OC 模型文件（.ocm）规范实现。
///
/// 结构：
/// ```json
/// {
///   "format": "oc-model",
///   "version": 1,
///   "name": "初生的我",
///   "createdAt": "2026-12-01T00:00:00.000Z",
///   "appVersion": "1.0.0",
///   "skeletonVersion": "1",
///   "parts": { "hair": "hair_0031", "eyes": "eye_0007" },
///   "colors": { "skin": "#F0D3BE", "hair": "#3E2E2A" },
///   "signature": "sha256(规范化载荷)"
/// }
/// ```
class OcModel {
  OcModel({
    required this.name,
    required this.selection,
    required this.createdAt,
    this.skeletonVersion = '1',
    this.appVersion = '1.0.0',
  });

  static const String formatName = 'oc-model';
  static const int formatVersion = 1;

  final String name;
  final Map<PartCategory, String> selection;
  final String createdAt;
  final String skeletonVersion;
  final String appVersion;

  Map<String, dynamic> _payload() {
    final parts = <String, String>{};
    for (final cat in PartCategory.values) {
      final id = selection[cat];
      if (id != null) parts[cat.name] = id;
    }
    return {
      'format': formatName,
      'version': formatVersion,
      'name': name,
      'createdAt': createdAt,
      'appVersion': appVersion,
      'skeletonVersion': skeletonVersion,
      'parts': parts,
    };
  }

  static String signatureOf(Map<String, dynamic> payload) {
    final sorted = _sortedJson(payload);
    return HashUtils.ofString(sorted);
  }

  static String _sortedJson(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((e) => '$e').toList()..sort();
      final buffer = StringBuffer('{');
      for (var i = 0; i < keys.length; i++) {
        if (i > 0) buffer.write(',');
        buffer
          ..write(jsonEncode(keys[i]))
          ..write(':')
          ..write(_sortedJson(value[keys[i]]));
      }
      buffer.write('}');
      return buffer.toString();
    }
    if (value is List) {
      return '[${value.map(_sortedJson).join(',')}]';
    }
    return jsonEncode(value);
  }

  String encode() {
    final payload = _payload();
    final map = <String, dynamic>{...payload, 'signature': signatureOf(payload)};
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  String get fileName {
    final safe = name.replaceAll(RegExp(r'[^\w\u4e00-\u9fa5\-]'), '_');
    return 'oc_${safe}_${DateTime.now().millisecondsSinceEpoch}.ocm';
  }
}

class OcImportResult {
  OcImportResult({
    required this.ok,
    required this.errors,
    this.warnings = const [],
    this.selection = const {},
    this.name = '',
  });

  final bool ok;
  final List<String> errors;
  final List<String> warnings;
  final Map<PartCategory, String> selection;
  final String name;

  String get message => ok ? '模型校验通过' : errors.join('\n');
}

class OcModelCodec {
  OcModelCodec._();

  static OcImportResult parse(String raw, ResourcePack pack) {
    final errors = <String>[];
    final warnings = <String>[];

    if (raw.trim().isEmpty) {
      return OcImportResult(ok: false, errors: ['文件是空的，没有任何内容']);
    }
    if (raw.length > 512 * 1024) {
      return OcImportResult(ok: false, errors: ['模型文件超过 512KB，不是有效的 OC 模型']);
    }

    Map<String, dynamic> root;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return OcImportResult(ok: false, errors: ['根节点不是对象，不是 OC 模型文件']);
      }
      root = decoded.map((k, v) => MapEntry('$k', v));
    } catch (e) {
      return OcImportResult(ok: false, errors: ['JSON 解析失败：文件可能已损坏']);
    }

    if ('${root['format']}' != OcModel.formatName) {
      errors.add('格式标记不正确：期望 "${OcModel.formatName}"，实际 "${root['format']}"');
    }
    final version = root['version'] is num ? (root['version'] as num).toInt() : -1;
    if (version <= 0) {
      errors.add('缺少模型版本号');
    } else if (version > OcModel.formatVersion) {
      errors.add('模型版本 v$version 高于本应用支持的 v${OcModel.formatVersion}');
    }

    final partsRaw = root['parts'];
    if (partsRaw is! Map || partsRaw.isEmpty) {
      errors.add('缺少 parts 部件引用');
    }
    final selection = <PartCategory, String>{};
    final missing = <String>[];
    if (partsRaw is Map) {
      partsRaw.forEach((k, v) {
        final cat = PartCategory.parse('$k');
        if (cat == null) {
          warnings.add('忽略未知分类：$k');
          return;
        }
        final part = pack.part(cat, '$v');
        if (part == null) {
          missing.add('${cat.label}（$v）');
        } else {
          selection[cat] = part.id;
        }
      });
    }
    if (missing.isNotEmpty) {
      warnings.add('当前资源包缺少 ${missing.length} 个部件：${missing.take(4).join('、')}${missing.length > 4 ? ' 等' : ''}');
    }
    if (selection.isEmpty && errors.isEmpty) {
      errors.add('没有任何可用部件：当前资源包与模型不匹配');
    }

    final skeletonVersion = '${root['skeletonVersion'] ?? ''}';
    if (skeletonVersion.isNotEmpty && pack.skeleton.version.isNotEmpty) {
      final a = int.tryParse(skeletonVersion) ?? 0;
      final b = int.tryParse(pack.skeleton.version) ?? 0;
      if (a > b) {
        warnings.add('模型使用的骨骼版本 v$skeletonVersion 高于资源包 v${pack.skeleton.version}，将按当前骨骼绑定');
      }
    }

    final signature = '${root['signature'] ?? ''}';
    if (signature.isEmpty) {
      warnings.add('模型没有签名，已按结构校验通过');
    } else {
      final payload = <String, dynamic>{
        'format': root['format'],
        'version': root['version'],
        'name': root['name'],
        'createdAt': root['createdAt'],
        'appVersion': root['appVersion'],
        'skeletonVersion': root['skeletonVersion'],
        'parts': partsRaw,
      };
      final expected = OcModel.signatureOf(payload);
      if (expected != signature) {
        errors.add('签名校验失败：文件内容被修改过，或不是由 OC屋 导出的模型');
      }
    }

    return OcImportResult(
      ok: errors.isEmpty,
      errors: errors,
      warnings: warnings,
      selection: selection,
      name: '${root['name'] ?? '导入的造型'}',
    );
  }
}
