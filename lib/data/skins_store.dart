import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_paths.dart';
import '../core/crash_reporter.dart';
import 'models.dart';
import 'pack.dart';

/// 一套已保存的 OC 造型（皮肤）。
class SkinSpec {
  SkinSpec({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.selection,
    this.isDefault = false,
  });

  final String id;
  String name;
  final DateTime createdAt;
  final Map<PartCategory, String> selection;
  bool isDefault;

  int get partCount => selection.length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'isDefault': isDefault,
        'selection': selection.map((k, v) => MapEntry(k.name, v)),
      };

  static SkinSpec? fromJson(Map<String, dynamic> json) {
    final j = J(json);
    final id = j.str('id');
    if (id.isEmpty) return null;
    final sel = <PartCategory, String>{};
    J.asMap(json['selection']).forEach((k, v) {
      final cat = PartCategory.parse('$k');
      if (cat != null) sel[cat] = '$v';
    });
    return SkinSpec(
      id: id,
      name: j.str('name', '未命名造型'),
      createdAt: DateTime.tryParse(j.str('createdAt')) ?? DateTime.now(),
      selection: sel,
      isDefault: j.bool2('isDefault'),
    );
  }
}

class SkinsStore extends ChangeNotifier {
  SkinsStore._();

  static final SkinsStore instance = SkinsStore._();

  final List<SkinSpec> skins = [];
  final Set<String> favorites = {};

  bool loaded = false;

  Future<void> load() async {
    try {
      final file = File(AppPaths.instance.skinsFile);
      if (await file.exists()) {
        final raw = J.asMap(jsonDecode(await file.readAsString()));
        for (final item in J.asList(raw['skins'])) {
          final skin = SkinSpec.fromJson(J.asMap(item));
          if (skin != null) skins.add(skin);
        }
      }
      final favFile = File(AppPaths.instance.favoritesFile);
      if (await favFile.exists()) {
        final raw = J.asMap(jsonDecode(await favFile.readAsString()));
        for (final id in J.asList(raw['ids'])) {
          favorites.add('$id');
        }
      }
    } catch (e) {
      CrashReporter.record('SkinsStore.load', e);
    }
    _ensureDefault();
    loaded = true;
    notifyListeners();
  }

  void _ensureDefault() {
    if (skins.isEmpty) return;
    if (skins.where((s) => s.isDefault).isEmpty) {
      skins.first.isDefault = true;
    }
  }

  Future<void> _save() async {
    try {
      final file = File(AppPaths.instance.skinsFile);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'skins': skins.map((s) => s.toJson()).toList(),
        'updatedAt': DateTime.now().toIso8601String(),
      }), flush: true);
      final favFile = File(AppPaths.instance.favoritesFile);
      await favFile.writeAsString(jsonEncode({'ids': favorites.toList()}), flush: true);
    } catch (e) {
      CrashReporter.record('SkinsStore.save', e);
    }
  }

  SkinSpec? get defaultSkin {
    for (final s in skins) {
      if (s.isDefault) return s;
    }
    return skins.isEmpty ? null : skins.first;
  }

  List<SkinSpec> get sorted {
    final list = [...skins];
    list.sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  SkinSpec? byId(String? id) {
    if (id == null) return null;
    for (final s in skins) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// 依据资源包补全/清洗选择：新版本删除的部件会被安全忽略。
  Map<PartCategory, String> sanitize(Map<PartCategory, String> selection, ResourcePack pack) {
    final result = <PartCategory, String>{};
    for (final cat in PartCategory.values) {
      final id = selection[cat];
      if (id != null && pack.part(cat, id) != null) {
        result[cat] = id;
      }
    }
    if (result.isEmpty) {
      return buildDefaultSelection(pack);
    }
    return result;
  }

  static Map<PartCategory, String> buildDefaultSelection(ResourcePack pack) {
    final result = <PartCategory, String>{};
    for (final cat in PartCategory.values) {
      final list = pack.of(cat);
      if (list.isNotEmpty) {
        result[cat] = list.first.id;
      }
    }
    return result;
  }

  Future<SkinSpec> saveSkin({
    required String name,
    required Map<PartCategory, String> selection,
    bool makeDefault = false,
  }) async {
    final skin = SkinSpec(
      id: 'skin_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      createdAt: DateTime.now(),
      selection: Map<PartCategory, String>.from(selection),
      isDefault: makeDefault || skins.isEmpty,
    );
    if (skin.isDefault) {
      for (final s in skins) {
        s.isDefault = false;
      }
    }
    skins.add(skin);
    await _save();
    notifyListeners();
    return skin;
  }

  Future<void> updateSkin(SkinSpec skin, {String? name, Map<PartCategory, String>? selection}) async {
    if (name != null) skin.name = name;
    if (selection != null) {
      skin.selection
        ..clear()
        ..addAll(selection);
    }
    await _save();
    notifyListeners();
  }

  Future<void> rename(SkinSpec skin, String name) async {
    skin.name = name;
    await _save();
    notifyListeners();
  }

  Future<void> remove(SkinSpec skin) async {
    skins.removeWhere((s) => s.id == skin.id);
    if (skin.isDefault && skins.isNotEmpty) {
      skins.first.isDefault = true;
    }
    await _save();
    notifyListeners();
  }

  Future<SkinSpec> duplicate(SkinSpec skin) async {
    final copy = SkinSpec(
      id: 'skin_${DateTime.now().millisecondsSinceEpoch}',
      name: '${skin.name} 副本',
      createdAt: DateTime.now(),
      selection: Map<PartCategory, String>.from(skin.selection),
    );
    skins.add(copy);
    await _save();
    notifyListeners();
    return copy;
  }

  Future<void> setDefault(SkinSpec skin) async {
    for (final s in skins) {
      s.isDefault = s.id == skin.id;
    }
    await _save();
    notifyListeners();
  }

  bool isFavorite(String partId) => favorites.contains(partId);

  Future<void> toggleFavorite(String partId) async {
    if (!favorites.remove(partId)) {
      favorites.add(partId);
    }
    await _save();
    notifyListeners();
  }
}
