import 'dart:io';

import 'package:flutter/material.dart';

import '../core/native_bridge.dart';
import '../core/ui.dart';
import '../data/repository.dart';

/// 选择 ZIP 并导入，返回是否成功（含全部提示弹窗）。
Future<bool> importPackWithUi(BuildContext context) async {
  final path = await NativeBridge.instance.pickFile();
  if (path == null) return false;
  if (!context.mounted) return false;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: OcLoading(label: '正在校验资源包')),
  );
  final result = await ResourceRepository.instance.installZip(File(path), origin: 'import');
  if (!context.mounted) return result.ok;
  Navigator.of(context).pop();

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        result.ok ? Icons.check_circle_rounded : Icons.report_gmailerrorred_rounded,
        color: result.ok ? Colors.green.shade500 : Colors.orange.shade700,
        size: 36,
      ),
      title: Text(result.ok ? '导入成功' : '导入失败'),
      content: Text(
        result.ok
            ? '资源包版本 v${result.version}\n\n全应用的部件、剧情、日记与关卡已刷新。'
            : result.message,
        textAlign: TextAlign.center,
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('好'),
        ),
      ],
    ),
  );
  return result.ok;
}
