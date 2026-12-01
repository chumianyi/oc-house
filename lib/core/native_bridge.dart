import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// 原生桥接：应用永久目录 / 音频 / 系统分享 / 文件选择 / 浏览器。
///
/// 全应用唯一涉及平台通道的地方，所有调用都做异常包裹，
/// 保证任何原生失败都不会把 Flutter 层炸掉。
class NativeBridge {
  NativeBridge._();

  static final NativeBridge instance = NativeBridge._();

  static const MethodChannel _ch = MethodChannel('ocm/native');

  String filesDir = '';
  String cacheDir = '';
  String externalDir = '';
  int sdkInt = 21;

  bool _initialized = false;
  bool get initialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;
    try {
      final Map<dynamic, dynamic>? res =
          await _ch.invokeMethod<Map<dynamic, dynamic>>('dirs');
      if (res != null) {
        filesDir = (res['files'] as String?) ?? '';
        cacheDir = (res['cache'] as String?) ?? '';
        externalDir = (res['external'] as String?) ?? filesDir;
        sdkInt = int.tryParse('${res['sdk'] ?? 21}') ?? 21;
      }
    } catch (_) {
      // 极端情况下原生不可用：退化为空目录，由上层展示引导页。
    }
    _initialized = filesDir.isNotEmpty;
  }

  Future<bool> _safeBool(String method, [Map<String, dynamic>? args]) async {
    try {
      final res = await _ch.invokeMethod<bool>(method, args);
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> playBgm(String path, {double volume = 0.55, bool loop = true}) =>
      _safeBool('playBgm', {'path': path, 'volume': volume, 'loop': loop});

  Future<void> stopBgm() => _safeBool('stopBgm');

  Future<void> pauseBgm() => _safeBool('pauseBgm');

  Future<void> resumeBgm() => _safeBool('resumeBgm');

  Future<void> setBgmVolume(double volume) =>
      _safeBool('setBgmVolume', {'volume': volume});

  Future<void> setSfxVolume(double volume) =>
      _safeBool('setSfxVolume', {'volume': volume});

  Future<bool> playSfx(String path) => _safeBool('playSfx', {'path': path});

  Future<bool> shareFile(String path,
          {String mime = 'application/octet-stream',
          String title = '分享',
          String? text}) =>
      _safeBool('shareFile',
          {'path': path, 'mime': mime, 'title': title, 'text': text});

  Future<bool> shareBytes(Uint8List bytes,
          {String name = 'oc.png',
          String mime = 'image/png',
          String? text}) =>
      _safeBool('shareBytes',
          {'bytes': bytes, 'name': name, 'mime': mime, 'text': text});

  /// 返回用户选中并已复制到缓存目录的文件路径，取消返回 null。
  Future<String?> pickFile() async {
    try {
      return await _ch.invokeMethod<String>('pickFile');
    } catch (_) {
      return null;
    }
  }

  Future<bool> openUrl(String url) => _safeBool('openUrl', {'url': url});

  Future<void> toast(String text) => _safeBool('toast', {'text': text});

  Future<void> exitApp() => _safeBool('exitApp');
}
