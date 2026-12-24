import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';

/// Minimalist ChatGPT / Claude style AppBar with a soft-pill back button,
/// crisp typography, and a subtle hairline bottom border.
class PlugAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PlugAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.showBackButton = true,
    this.showDivider = true,
    this.centerTitle = true,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final bool showBackButton;
  final bool showDivider;
  final bool centerTitle;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final canPop = Navigator.of(context).canPop();

    return Container(
      decoration: BoxDecoration(
        color: c.canvas,
        border: showDivider
            ? Border(bottom: BorderSide(color: c.borderSubtle, width: 1))
            : null,
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: NavigationToolbar(
              centerMiddle: centerTitle,
              middleSpacing: 12,
              leading: leading ??
                  (showBackButton && canPop
                      ? PlugCircleIconButton(
                          icon: Icons.arrow_back_ios_new_rounded,
                          iconSize: 16,
                          tooltip: 'Back',
                          onTap: () => Navigator.of(context).maybePop(),
                        )
                      : null),
              middle: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: centerTitle
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.25,
                        ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
              trailing: actions.isEmpty
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < actions.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          actions[i],
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft circular icon button used in AppBars and sheet headers.
class PlugCircleIconButton extends StatelessWidget {
  const PlugCircleIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.iconSize = 19,
    this.size = 38,
    this.color,
    this.backgroundColor,
    this.isLoading = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double iconSize;
  final double size;
  final Color? color;
  final Color? backgroundColor;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final button = Material(
      color: backgroundColor ?? c.surface,
      shape: CircleBorder(
        side: BorderSide(color: c.borderSubtle, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: color ?? c.textPrimary,
                    ),
                  )
                : Icon(
                    icon,
                    size: iconSize,
                    color: onTap == null
                        ? c.textTertiary
                        : (color ?? c.textPrimary),
                  ),
          ),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
