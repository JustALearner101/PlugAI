import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';

enum PlugButtonVariant { primary, secondary, destructive, ghost }

/// Full-pill button following ChatGPT × Claude monochrome design language.
class PlugButton extends StatelessWidget {
  const PlugButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = PlugButtonVariant.primary,
    this.isLoading = false,
    this.expand = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final PlugButtonVariant variant;
  final bool isLoading;
  final bool expand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final disabled = onPressed == null || isLoading;

    final (bg, fg, borderColor) = switch (variant) {
      PlugButtonVariant.primary => (
          disabled ? c.surfaceElevated : c.accentPrimary,
          disabled ? c.textTertiary : c.accentOnPrimary,
          Colors.transparent,
        ),
      PlugButtonVariant.secondary => (
          c.surfaceElevated,
          disabled ? c.textTertiary : c.textPrimary,
          c.border,
        ),
      PlugButtonVariant.destructive => (
          c.danger.withValues(alpha: 0.14),
          disabled ? c.textTertiary : c.danger,
          c.danger.withValues(alpha: 0.35),
        ),
      PlugButtonVariant.ghost => (
          Colors.transparent,
          disabled ? c.textTertiary : c.textSecondary,
          Colors.transparent,
        ),
    };

    final child = Material(
      color: bg,
      shape: StadiumBorder(
        side: borderColor == Colors.transparent
            ? BorderSide.none
            : BorderSide(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : onPressed,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 20,
            vertical: compact ? 9 : 13,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading) ...[
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 8),
              ] else if (icon != null) ...[
                Icon(icon, size: compact ? 16 : 18, color: fg),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 13 : 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (expand) {
      return SizedBox(width: double.infinity, child: child);
    }
    return child;
  }
}
