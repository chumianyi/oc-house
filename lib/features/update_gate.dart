import 'package:flutter/material.dart';

import '../core/ui.dart';
import '../data/models.dart';
import '../data/update_service.dart';
import 'download_page.dart';
import 'resource_manage_page.dart';

/// 更新检查闸门：启动、跑酷、剧情、日记进入前的统一入口。
class UpdateGate {
  UpdateGate._();

  /// 返回 true 表示可以继续进入功能页。
  static Future<bool> check(
    BuildContext context, {
    required String feature,
    bool allowSkip = true,
  }) async {
    final result = await UpdateService.instance.check();
    if (!context.mounted) return true;

    switch (result.outcome) {
      case CheckOutcome.upToDate:
        return true;
      case CheckOutcome.networkError:
      case CheckOutcome.parseError:
      case CheckOutcome.serverError:
        // 检查失败不阻塞，只轻提示。
        showToast(
          context,
          '更新检查失败，已使用本地资源（${result.message ?? '网络不可用'}）',
          icon: Icons.cloud_off_rounded,
          error: false,
        );
        return true;
      case CheckOutcome.available:
        final manifest = result.manifest!;
        return _promptUpdate(context, manifest, allowSkip: allowSkip);
    }
  }

  static Future<bool> _promptUpdate(
    BuildContext context,
    UpdateManifest manifest, {
    required bool allowSkip,
  }) async {
    final force = manifest.force;
    final scheme = Theme.of(context).colorScheme;
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: !force,
      builder: (ctx) => PopScope(
        canPop: !force,
        child: AlertDialog(
          icon: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.primary.withOpacity(0.12),
            ),
            child: Icon(Icons.system_update_alt_rounded, color: scheme.primary, size: 27),
          ),
          title: Text(force ? '需要更新资源后才能继续' : '发现新的资源版本'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Pill(
                    text: 'v${manifest.packVersion}',
                    icon: Icons.inventory_2_outlined,
                    dense: true,
                  ),
                  const SizedBox(width: 8),
                  Pill(
                    text: manifest.sizeText,
                    icon: Icons.data_usage_rounded,
                    color: scheme.tertiary,
                    dense: true,
                  ),
                  if (force) ...[
                    const SizedBox(width: 8),
                    Pill(text: '强制更新', color: scheme.error, dense: true),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '更新说明',
                style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Text(
                    manifest.notes.isEmpty ? '本次更新带来了新的部件与内容。' : manifest.notes,
                    style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(height: 1.7),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.event_rounded, size: 13, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 5),
                  Text(
                    manifest.releaseDate,
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    '${manifest.files.length} 个文件',
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            if (!force && allowSkip)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('later'),
                child: const Text('稍后提醒'),
              ),
            FilledButton.icon(
              onPressed: () => Navigator.of(ctx).pop('now'),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('立即下载'),
            ),
          ],
        ),
      ),
    );

    if (!context.mounted) return false;
    if (action == 'now') {
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => DownloadPage(manifest: manifest)),
      );
      if (!context.mounted) return true;
      if (ok == true) return true;
      // 下载失败时 DownloadPage 已经把用户带到资源管理页。
      return false;
    }
    if (force && !allowSkip) return false;
    return true;
  }

  /// 资源管理页的「检查更新」按钮共用同一个弹窗。
  static Future<void> manualCheck(BuildContext context) async {
    final result = await UpdateService.instance.check();
    if (!context.mounted) return;
    switch (result.outcome) {
      case CheckOutcome.upToDate:
        showToast(context, '已经是最新资源包 v${result.manifest?.packVersion ?? ''}');
        break;
      case CheckOutcome.available:
        await _promptUpdate(context, result.manifest!, allowSkip: true);
        break;
      default:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ResourceManagePage(notice: result.message ?? '检查更新失败'),
          ),
        );
    }
  }
}
