import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';

/// Claude / o-series inspired minimal collapsible Reasoning / Thinking block.
class ReasoningBlock extends StatefulWidget {
  const ReasoningBlock({
    super.key,
    required this.reasoning,
    required this.isThinking,
    this.durationMs,
    this.initiallyExpanded = false,
  });

  final String reasoning;
  final bool isThinking;
  final int? durationMs;
  final bool initiallyExpanded;

  @override
  State<ReasoningBlock> createState() => _ReasoningBlockState();
}

class _ReasoningBlockState extends State<ReasoningBlock> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  void didUpdateWidget(covariant ReasoningBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Auto-collapse once thinking finishes if user didn't want it kept open
    if (oldWidget.isThinking && !widget.isThinking && !widget.initiallyExpanded) {
      _expanded = false;
    }
  }

  String _formatDuration(int? ms) {
    if (ms == null || ms <= 0) return 'Thought process';
    final seconds = ms / 1000.0;
    if (seconds < 1.0) return 'Thought for <1s';
    return 'Thought for ${seconds.toStringAsFixed(1)}s';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.isThinking)
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: c.accentWarm,
                      ),
                    )
                  else
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 14,
                      color: c.textSecondary,
                    ),
                  const SizedBox(width: 7),
                  Text(
                    widget.isThinking
                        ? 'Thinking…'
                        : _formatDuration(widget.durationMs),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: widget.isThinking ? c.textPrimary : c.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: c.textTertiary,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Container(
              margin: const EdgeInsets.only(top: 6, left: 4),
              padding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: widget.isThinking ? c.accentWarm : c.reasoningRail,
                    width: 2,
                  ),
                ),
              ),
              child: SelectableText(
                widget.reasoning.trim(),
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: c.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
