import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class HashUtils {
  HashUtils._();

  static String ofBytes(List<int> bytes) => sha256.convert(bytes).toString();

  static String ofString(String value) => sha256.convert(utf8.encode(value)).toString();

  static Future<String> ofFile(String path) async {
    final file = File(path);
    if (!await file.exists()) return '';
    try {
      final sink = _DigestSink();
      final digestSink = sha256.startChunkedConversion(sink);
      await for (final chunk in file.openRead()) {
        digestSink.add(chunk);
      }
      digestSink.close();
      return sink.value.toString();
    } catch (_) {
      return '';
    }
  }

  static String sizeText(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? _value;
  Digest get value => _value ?? sha256.convert(const []);

  @override
  void add(Digest data) => _value = data;

  @override
  void close() {}
}
