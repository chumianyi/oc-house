import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

/// 页面背景：奶油底 + 两团柔光，营造“房间里的灯”。
class OcBackground extends StatelessWidget {
  const OcBackground({super.key, required this.child, this.accent});

  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final oc = context.oc;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: context.isDark
                    ? [oc.paper, const Color(0xFF1B1310), const Color(0xFF120D0B)]
                    : [oc.paper, const Color(0xFFFFFCF7), const Color(0xFFF7EEE4)],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _GlowPainter(
                colorA: (accent ?? context.scheme.primary).withOpacity(context.isDark ? 0.16 : 0.13),
                colorB: (accent ?? oc.heroAccent).withOpacity(context.isDark ? 0.10 : 0.16),
              ),
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.colorA, required this.colorB});

  final Color colorA;
  final Color colorB;

  @override
  void paint(Canvas canvas, Size size) {
    final rectA = Rect.fromCircle(
      center: Offset(size.width * 0.12, size.height * 0.06),
      radius: size.width * 0.72,
    );
    canvas.drawCircle(
      rectA.center,
      rectA.width / 2,
      Paint()
        ..shader = RadialGradient(colors: [colorA, colorA.withOpacity(0)])
            .createShader(rectA),
    );
    final rectB = Rect.fromCircle(
      center: Offset(size.width * 0.95, size.height * 0.86),
      radius: size.width * 0.66,
    );
    canvas.drawCircle(
      rectB.center,
      rectB.width / 2,
      Paint()
        ..shader = RadialGradient(colors: [colorB, colorB.withOpacity(0)])
            .createShader(rectB),
    );
  }

  @override
  bool shouldRepaint(covariant _GlowPainter old) =>
      old.colorA != colorA || old.colorB != colorB;
}

/// 带毛玻璃质感的卡片（用叠加代替 BackdropFilter，兼容老设备）。
class OcCard extends StatelessWidget {
  const OcCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.radius = 26,
    this.color,
    this.border = true,
    this.glow = false,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final bool border;
  final bool glow;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final oc = context.oc;
    final content = Container(
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainerLow.withOpacity(context.isDark ? 0.72 : 0.88),
        borderRadius: BorderRadius.circular(radius),
        border: border ? Border.all(color: oc.hairline, width: 1) : null,
        boxShadow: glow
            ? [
                BoxShadow(
                  color: scheme.primary.withOpacity(context.isDark ? 0.22 : 0.10),
                  blurRadius: 30,
                  offset: const Offset(0, 14),
                ),
              ]
            : null,
      ),
      padding: padding,
      child: child,
    );
    final wrapped = margin == null ? content : Padding(padding: margin!, child: content);
    if (onTap == null) return wrapped;
    return PressableScale(onTap: onTap, child: wrapped);
  }
}

/// 按下轻微回弹的点击容器。
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.975,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!.call();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// 顶部标题栏（透明，返回按钮带底色）。
class OcAppBar extends StatelessWidget implements PreferredSizeWidget {
  const OcAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.showBack = true,
    this.onBack,
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool showBack;
  final VoidCallback? onBack;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(58 + (subtitle != null ? 18 : 0) + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (showBack)
                IconButton(
                  onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh.withOpacity(0.7),
                  ),
                )
              else
                const SizedBox(width: 8),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleLarge,
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          letterSpacing: 0.2,
                        ),
                      ),
                  ],
                ),
              ),
              ...actions,
              const SizedBox(width: 6),
            ],
          ),
          if (bottom != null) bottom!,
        ],
      ),
    );
  }
}

/// 小节标题：左侧竖线 + 标题 + 右侧动作。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.caption,
    this.action,
    this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 10),
  });

  final String title;
  final String? caption;
  final Widget? action;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 4,
            height: 16,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Text(title, style: context.texts.titleMedium),
          if (caption != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                caption!,
                style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            const Spacer(),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// 小标签。
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.text,
    this.icon,
    this.color,
    this.dense = false,
  });

  final String text;
  final IconData? icon;
  final Color? color;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final c = color ?? scheme.primary;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withOpacity(0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 11 : 13, color: c),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: (dense ? context.texts.labelSmall : context.texts.labelMedium)?.copyWith(
              color: c,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// 空状态 / 错误状态通用版式。
class OcEmpty extends StatelessWidget {
  const OcEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.secondary,
    this.tone,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Widget? secondary;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final c = tone ?? scheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.withOpacity(0.22), c.withOpacity(0.06)],
                ),
                border: Border.all(color: c.withOpacity(0.16)),
              ),
              child: Icon(icon, size: 38, color: c),
            ),
            const SizedBox(height: 22),
            Text(title, style: context.texts.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.texts.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.7,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 26),
              action!,
            ],
            if (secondary != null) ...[
              const SizedBox(height: 10),
              secondary!,
            ],
          ],
        ),
      ),
    );
  }
}

/// 主要行动按钮（渐变填充）。
class OcPrimaryButton extends StatelessWidget {
  const OcPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.tone,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;
  final Color? tone;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final c = tone ?? scheme.primary;
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
          )
        else if (icon != null)
          Icon(icon, size: 19, color: Colors.white),
        if (busy || icon != null) const SizedBox(width: 9),
        Text(
          label,
          style: context.texts.labelLarge?.copyWith(
            color: Colors.white,
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(c, Colors.white, 0.12)!, Color.lerp(c, Colors.black, 0.06)!],
          ),
          boxShadow: [
            BoxShadow(
              color: c.withOpacity(0.28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: busy ? null : onPressed,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: expand ? 22 : 24, vertical: 16),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 次级按钮。
class OcSecondaryButton extends StatelessWidget {
  const OcSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Material(
      color: scheme.surfaceContainerHigh.withOpacity(0.8),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onPressed,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: expand ? 20 : 22, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.oc.hairline),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: context.texts.labelLarge?.copyWith(fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 统计块。
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.tone,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final c = tone ?? scheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: c),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: context.texts.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.texts.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// 统一的提示条。
void showToast(BuildContext context, String message, {IconData? icon, bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              icon ?? (error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded),
              size: 18,
              color: error ? scheme.error : scheme.inversePrimary,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        duration: Duration(milliseconds: error ? 3600 : 2200),
      ),
    );
}

/// 现代风格的确认对话框。
Future<bool> showOcConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = '确定',
  String cancelText = '取消',
  bool danger = false,
  IconData? icon,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: icon == null
          ? null
          : Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (danger ? scheme.error : scheme.primary).withOpacity(0.12),
              ),
              child: Icon(icon, color: danger ? scheme.error : scheme.primary, size: 26),
            ),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(message, textAlign: TextAlign.center),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelText),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: danger
              ? FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError)
              : null,
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 输入对话框。
Future<String?> showOcInput(
  BuildContext context, {
  required String title,
  String? hint,
  String initial = '',
  String confirmText = '保存',
  int maxLength = 40,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: maxLength,
        decoration: InputDecoration(hintText: hint, counterText: ''),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return result;
}

/// 底部弹层容器。
Future<T?> showOcSheet<T>(
  BuildContext context, {
  required Widget child,
  bool scrollable = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.86),
        child: scrollable
            ? SingleChildScrollView(child: child)
            : child,
      ),
    ),
  );
}

/// 加载态（呼吸点）。
class OcLoading extends StatefulWidget {
  const OcLoading({super.key, this.label});

  final String? label;

  @override
  State<OcLoading> createState() => _OcLoadingState();
}

class _OcLoadingState extends State<OcLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (i) {
                final phase = (_c.value + i * 0.18) % 1.0;
                final scale = 0.7 + 0.5 * math.sin(phase * math.pi);
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 9 * scale,
                  height: 9 * scale,
                  decoration: BoxDecoration(
                    color: scheme.primary.withOpacity(0.4 + 0.5 * scale / 1.2),
                    shape: BoxShape.circle,
                  ),
                );
              }),
            ),
          ),
          if (widget.label != null) ...[
            const SizedBox(height: 16),
            Text(
              widget.label!,
              style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

/// 带图标标题的行。
class OcListTile extends StatelessWidget {
  const OcListTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.tone,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final c = tone ?? scheme.primary;
    return PressableScale(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: c.withOpacity(0.10),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, size: 20, color: c),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.texts.titleSmall),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: context.texts.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
