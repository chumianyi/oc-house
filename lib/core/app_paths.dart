import 'dart:io';

import 'native_bridge.dart';

/// 应用目录规范。
///
/// 所有用户数据（皮肤、存档、设置、日志、资源包）都落在 **应用永久目录**
/// （Android `getFilesDir()`，属于内部存储的设备持久区），
/// 不使用 cacheDir —— 缓存目录会被系统在低存储时清空。
class AppPaths {
  AppPaths._();

  static final AppPaths instance = AppPaths._();

  String get root => NativeBridge.instance.filesDir;

  String get packs => _join(root, 'packs');
  String get state => _join(root, 'state');
  String get downloads => _join(root, 'downloads');
  String get logs => _join(root, 'logs');
  String get exports => _join(root, 'exports');
  String get imports => _join(root, 'imports');

  String get settingsFile => _join(state, 'settings.json');
  String get installStateFile => _join(state, 'install_state.json');
  String get skinsFile => _join(state, 'skins.json');
  String get parkourFile => _join(state, 'parkour.json');
  String get readerFile => _join(state, 'reader.json');
  String get favoritesFile => _join(state, 'favorites.json');
  String get downloadLogFile => _join(logs, 'download.log');
  String get crashLogFile => _join(logs, 'crash.log');

  Future<void> ensure() async {
    for (final dir in [packs, state, downloads, logs, exports, imports]) {
      await Directory(dir).create(recursive: true);
    }
  }

  String packDir(String version) => _join(packs, _safe(version));

  String _join(String a, String b) =>
      a.endsWith('/') ? '$a$b' : '$a/$b';

  String _safe(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
}
