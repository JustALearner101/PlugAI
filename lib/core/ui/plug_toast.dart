import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';

enum PlugToastTone { neutral, success, warning, danger }

/// Top floating pill toast positioned below the AppBar so it never collides
/// with the ChatComposer or soft keyboard. Replaces stock SnackBar.
class PlugToast {
  PlugToast._();

  static OverlayEntry? _activeEntry;
  static Timer? _dismissTimer;

  static void show(
    BuildContext context,
    String message, {
    PlugToastTone tone = PlugToastTone.neutral,
    Duration duration = const Duration(seconds: 2),
  }) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    _dismissTimer?.cancel();
    _activeEntry?.remove();
    _activeEntry = null;

    final entry = OverlayEntry(
      builder: (ctx) => _FloatingPillToast(
        message: message,
        tone: tone,
        onDismiss: () {
          _dismissTimer?.cancel();
          _activeEntry?.remove();
          _activeEntry = null;
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);

    _dismissTimer = Timer(duration, () {
      entry.remove();
      if (_activeEntry == entry) {
        _activeEntry = null;
      }
    });
  }
}

class _FloatingPillToast extends StatefulWidget {
  const _FloatingPillToast({
    required this.message,
    required this.tone,
    required this.onDismiss,
  });

  final String message;
  final PlugToastTone tone;
  final VoidCallback onDismiss;

  @override
  State<_FloatingPillToast> createState() => _FloatingPillToastState();
}

class _FloatingPillToastState extends State<_FloatingPillToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..forward();
    _opacity = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final topInset = MediaQuery.paddingOf(context).top;

    final (icon, iconColor) = switch (widget.tone) {
      PlugToastTone.success => (Icons.check_circle_rounded, c.success),
      PlugToastTone.warning => (Icons.warning_amber_rounded, c.warning),
      PlugToastTone.danger => (Icons.error_outline_rounded, c.danger),
      PlugToastTone.neutral => (Icons.info_outline_rounded, c.textSecondary),
    };

    return Positioned(
      top: topInset + 62,
      left: 20,
      right: 20,
      child: IgnorePointer(
        ignoring: false,
        child: Center(
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _opacity,
              child: GestureDetector(
                onTap: widget.onDismiss,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceElevated,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.border, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 16, color: iconColor),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            widget.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
