import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:highlight/highlight.dart' show highlight, Node;
import 'package:markdown/markdown.dart' as md;
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/features/artifacts/domain/artifact_detector.dart';
import 'package:plugai/features/chat/domain/streaming_markdown_sanitizer.dart';
import 'package:url_launcher/url_launcher.dart';

/// High-performance Markdown renderer tailored for streaming AI chat:
/// - Full GFM (headings, lists, blockquotes, horizontal rules, horizontally scrollable tables)
/// - Auto-closes incomplete streaming fences/bold/math for zero flicker
/// - Syntax-highlighted code blocks with ChatGPT/Claude header + 1-tap Copy + Preview button
/// - Inline & Display LaTeX math (gracefully falls back while streaming incomplete formulas)
/// - Inline Claude-style Artifact cards for HTML, SVG, and Mermaid
class RichMarkdownView extends StatelessWidget {
  const RichMarkdownView({
    super.key,
    required this.data,
    required this.onOpenArtifact,
    this.isStreaming = false,
  });

  final String data;
  final void Function(DetectedArtifact artifact) onOpenArtifact;
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    if (data.trim().isEmpty) return const SizedBox.shrink();

    final effectiveData =
        isStreaming ? StreamingMarkdownSanitizer.sanitize(data) : data;
    final segments = _splitTopLevelBlocks(effectiveData);
    final children = <Widget>[];

    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (i > 0) children.add(const SizedBox(height: 10));
      children.add(
        switch (seg) {
          _MathBlockSegment(:final latex) => _DisplayMathBlock(latex: latex),
          _MarkdownSegment(:final content) => _MarkdownAstBlock(
              content: content,
              onOpenArtifact: onOpenArtifact,
              isStreaming: isStreaming,
            ),
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  /// Splits display math blocks (`$$...$$` and `\[...\]`) outside fenced code blocks
  /// so Markdown parsing doesn't mangle backslashes or underscores inside LaTeX.
  static List<_TopSegment> _splitTopLevelBlocks(String input) {
    final result = <_TopSegment>[];
    final lines = input.split('\n');
    final mdBuf = StringBuffer();
    var inCodeFence = false;
    var i = 0;

    void flushMd() {
      final text = mdBuf.toString();
      if (text.trim().isNotEmpty) {
        result.add(_MarkdownSegment(text));
      }
      mdBuf.clear();
    }

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.startsWith('```')) {
        inCodeFence = !inCodeFence;
        mdBuf.writeln(line);
        i++;
        continue;
      }

      if (!inCodeFence) {
        // Single-line display math: $$ ... $$ or \[ ... \]
        if (trimmed.startsWith(r'$$') &&
            trimmed.endsWith(r'$$') &&
            trimmed.length > 4) {
          flushMd();
          result.add(
            _MathBlockSegment(trimmed.substring(2, trimmed.length - 2).trim()),
          );
          i++;
          continue;
        }
        if (trimmed.startsWith(r'\[') &&
            trimmed.endsWith(r'\]') &&
            trimmed.length > 4) {
          flushMd();
          result.add(
            _MathBlockSegment(trimmed.substring(2, trimmed.length - 2).trim()),
          );
          i++;
          continue;
        }

        // Multi-line display math: $$ ... $$
        if (trimmed == r'$$' || trimmed == r'\[') {
          final closing = trimmed == r'$$' ? r'$$' : r'\]';
          final mathLines = <String>[];
          var j = i + 1;
          var foundClose = false;
          while (j < lines.length) {
            if (lines[j].trim() == closing) {
              foundClose = true;
              break;
            }
            mathLines.add(lines[j]);
            j++;
          }
          if (foundClose) {
            flushMd();
            result.add(_MathBlockSegment(mathLines.join('\n').trim()));
            i = j + 1;
            continue;
          }
        }
      }

      mdBuf.writeln(line);
      i++;
    }

    flushMd();
    return result;
  }
}

sealed class _TopSegment {
  const _TopSegment();
}

final class _MarkdownSegment extends _TopSegment {
  const _MarkdownSegment(this.content);
  final String content;
}

final class _MathBlockSegment extends _TopSegment {
  const _MathBlockSegment(this.latex);
  final String latex;
}

class _DisplayMathBlock extends StatelessWidget {
  const _DisplayMathBlock({required this.latex});

  final String latex;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Math.tex(
          latex,
          mathStyle: MathStyle.display,
          textStyle: TextStyle(fontSize: 16, color: c.textPrimary),
          onErrorFallback: (_) => Text(
            latex,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13.5,
              color: c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MarkdownAstBlock extends StatelessWidget {
  const _MarkdownAstBlock({
    required this.content,
    required this.onOpenArtifact,
    required this.isStreaming,
  });

  final String content;
  final void Function(DetectedArtifact artifact) onOpenArtifact;
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    final document = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    );
    final nodes = document.parseLines(content.split('\n'));
    final widgets = <Widget>[];

    for (var i = 0; i < nodes.length; i++) {
      final w = _buildBlockNode(context, nodes[i]);
      if (w != null) {
        if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 10));
        widgets.add(w);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );
  }

  Widget? _buildBlockNode(BuildContext context, md.Node node) {
    final c = context.colors;
    final theme = Theme.of(context).textTheme;

    if (node is md.Text) {
      if (node.text.trim().isEmpty) return null;
      return _RichInlineText(
        spans: _buildInlineSpans(context, [node], theme.bodyLarge!),
      );
    }

    if (node is! md.Element) return null;

    switch (node.tag) {
      case 'h1':
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _RichInlineText(
            spans: _buildInlineSpans(
              context,
              node.children ?? const [],
              theme.headlineSmall!,
            ),
          ),
        );
      case 'h2':
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _RichInlineText(
            spans: _buildInlineSpans(
              context,
              node.children ?? const [],
              theme.titleLarge!,
            ),
          ),
        );
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: _RichInlineText(
            spans: _buildInlineSpans(
              context,
              node.children ?? const [],
              theme.titleMedium!,
            ),
          ),
        );
      case 'p':
        return _RichInlineText(
          spans: _buildInlineSpans(
            context,
            node.children ?? const [],
            theme.bodyLarge!,
          ),
        );
      case 'pre':
        final codeElem = node.children?.whereType<md.Element>().firstOrNull;
        final rawCode = codeElem?.textContent ?? node.textContent;
        final classAttr = codeElem?.attributes['class'] ?? '';
        final lang = classAttr.startsWith('language-')
            ? classAttr.substring('language-'.length)
            : '';
        final cleanCode =
            rawCode.endsWith('\n') ? rawCode.substring(0, rawCode.length - 1) : rawCode;
        final artifact =
            isStreaming ? null : ArtifactDetector.detectSingleBlock(lang, cleanCode);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CodeBlockCard(
              language: lang,
              code: cleanCode,
              artifact: artifact,
              onOpenArtifact: onOpenArtifact,
            ),
            if (artifact != null) ...[
              const SizedBox(height: 8),
              _ArtifactCalloutCard(
                artifact: artifact,
                onTap: () => onOpenArtifact(artifact),
              ),
            ],
          ],
        );
      case 'blockquote':
        final inner = <Widget>[];
        for (final child in node.children ?? const <md.Node>[]) {
          final w = _buildBlockNode(context, child);
          if (w != null) {
            if (inner.isNotEmpty) inner.add(const SizedBox(height: 6));
            inner.add(w);
          }
        }
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: c.border, width: 2.5),
            ),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: c.textSecondary),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: inner,
            ),
          ),
        );
      case 'ul':
      case 'ol':
        final ordered = node.tag == 'ol';
        final items =
            (node.children ?? const <md.Node>[]).whereType<md.Element>().toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i < items.length - 1 ? 6 : 0),
                child: _buildListItem(context, items[i], ordered ? '${i + 1}.' : '•'),
              ),
          ],
        );
      case 'hr':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Divider(color: c.borderSubtle, height: 1),
        );
      case 'table':
        return _MarkdownTable(
          tableElement: node,
          buildInlineSpans: (nodes, style) =>
              _buildInlineSpans(context, nodes, style),
        );
      default:
        if (node.children == null || node.children!.isEmpty) {
          if (node.textContent.trim().isEmpty) return null;
          return Text(node.textContent, style: theme.bodyLarge);
        }
        return _RichInlineText(
          spans: _buildInlineSpans(
            context,
            node.children!,
            theme.bodyLarge!,
          ),
        );
    }
  }

  Widget _buildListItem(BuildContext context, md.Element li, String bullet) {
    final c = context.colors;
    final theme = Theme.of(context).textTheme;
    final blockChildren = <Widget>[];
    final inlineBuf = <md.Node>[];

    void flushInline() {
      if (inlineBuf.isEmpty) return;
      blockChildren.add(
        _RichInlineText(
          spans: _buildInlineSpans(context, List.of(inlineBuf), theme.bodyLarge!),
        ),
      );
      inlineBuf.clear();
    }

    for (final child in li.children ?? const <md.Node>[]) {
      if (child is md.Element &&
          const {'p', 'ul', 'ol', 'pre', 'blockquote'}.contains(child.tag)) {
        flushInline();
        final built = _buildBlockNode(context, child);
        if (built != null) {
          if (blockChildren.isNotEmpty) blockChildren.add(const SizedBox(height: 6));
          blockChildren.add(built);
        }
      } else {
        inlineBuf.add(child);
      }
    }
    flushInline();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              bullet,
              style: theme.bodyLarge?.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: blockChildren,
          ),
        ),
      ],
    );
  }

  List<InlineSpan> _buildInlineSpans(
    BuildContext context,
    List<md.Node> nodes,
    TextStyle baseStyle,
  ) {
    final c = context.colors;
    final spans = <InlineSpan>[];

    for (final node in nodes) {
      if (node is md.Text) {
        spans.addAll(_parseInlineMathSpans(context, node.text, baseStyle));
      } else if (node is md.Element) {
        switch (node.tag) {
          case 'strong':
            spans.addAll(
              _buildInlineSpans(
                context,
                node.children ?? const [],
                baseStyle.copyWith(fontWeight: FontWeight.w600),
              ),
            );
          case 'em':
            spans.addAll(
              _buildInlineSpans(
                context,
                node.children ?? const [],
                baseStyle.copyWith(fontStyle: FontStyle.italic),
              ),
            );
          case 'del':
            spans.addAll(
              _buildInlineSpans(
                context,
                node.children ?? const [],
                baseStyle.copyWith(decoration: TextDecoration.lineThrough),
              ),
            );
          case 'code':
            spans.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(
                    color: c.surfaceElevated,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    node.textContent,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: (baseStyle.fontSize ?? 15) - 1.8,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
            );
          case 'a':
            final href = node.attributes['href'];
            final label = node.textContent;
            spans.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: () {
                    if (href == null) return;
                    final uri = Uri.tryParse(href);
                    if (uri != null &&
                        (uri.scheme == 'https' || uri.scheme == 'http')) {
                      launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                  child: Text(
                    label,
                    style: baseStyle.copyWith(
                      color: c.accentWarm,
                      decoration: TextDecoration.underline,
                      decorationColor: c.accentWarm.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
            );
          case 'br':
            spans.add(const TextSpan(text: '\n'));
          default:
            spans.addAll(
              _buildInlineSpans(
                context,
                node.children ?? const [],
                baseStyle,
              ),
            );
        }
      }
    }

    return spans;
  }

  static final _inlineMathRegex =
      RegExp(r'(\\\((.+?)\\\)|(?<!\$)\$(?!\$)([^$\n]+?)(?<!\$)\$(?!\$))');

  List<InlineSpan> _parseInlineMathSpans(
    BuildContext context,
    String text,
    TextStyle baseStyle,
  ) {
    if (!text.contains(r'$') && !text.contains(r'\(')) {
      return [TextSpan(text: text, style: baseStyle)];
    }

    final c = context.colors;
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in _inlineMathRegex.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }

      final expr = (match.group(2) ?? match.group(3) ?? '').trim();
      if (expr.isNotEmpty) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Math.tex(
              expr,
              mathStyle: MathStyle.text,
              textStyle: TextStyle(
                fontSize: (baseStyle.fontSize ?? 15.5) - 0.5,
                color: c.textPrimary,
              ),
              onErrorFallback: (_) => Text(
                match.group(0) ?? expr,
                style: baseStyle,
              ),
            ),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }

    return spans;
  }
}

class _RichInlineText extends StatelessWidget {
  const _RichInlineText({required this.spans});
  final List<InlineSpan> spans;

  @override
  Widget build(BuildContext context) {
    return Text.rich(TextSpan(children: spans));
  }
}

class _MarkdownTable extends StatelessWidget {
  const _MarkdownTable({
    required this.tableElement,
    required this.buildInlineSpans,
  });

  final md.Element tableElement;
  final List<InlineSpan> Function(List<md.Node>, TextStyle) buildInlineSpans;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final headerStyle = Theme.of(context).textTheme.bodySmall!.copyWith(
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
        );
    final cellStyle = Theme.of(context).textTheme.bodySmall!.copyWith(
          color: c.textPrimary,
        );

    final rows = <TableRow>[];
    for (final section in tableElement.children ?? const <md.Node>[]) {
      if (section is! md.Element) continue;
      final isHead = section.tag == 'thead';
      for (final tr in section.children ?? const <md.Node>[]) {
        if (tr is! md.Element || tr.tag != 'tr') continue;
        final cells = (tr.children ?? const <md.Node>[])
            .whereType<md.Element>()
            .map(
              (cell) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Text.rich(
                  TextSpan(
                    children: buildInlineSpans(
                      cell.children ?? const [],
                      isHead ? headerStyle : cellStyle,
                    ),
                  ),
                ),
              ),
            )
            .toList();
        if (cells.isNotEmpty) {
          rows.add(
            TableRow(
              decoration: BoxDecoration(
                color: isHead ? c.surfaceElevated : c.surface,
              ),
              children: cells,
            ),
          );
        }
      }
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    // Normalize column count to prevent Table assertion errors on ragged markdown
    final maxCols =
        rows.map((r) => r.children.length).reduce((a, b) => a > b ? a : b);
    final normalizedRows = rows.map((r) {
      if (r.children.length == maxCols) return r;
      return TableRow(
        decoration: r.decoration,
        children: [
          ...r.children,
          for (var i = r.children.length; i < maxCols; i++)
            const SizedBox.shrink(),
        ],
      );
    }).toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: c.borderSubtle),
          borderRadius: BorderRadius.circular(10),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.symmetric(
              inside: BorderSide(color: c.borderSubtle, width: 0.8),
            ),
            children: normalizedRows,
          ),
        ),
      ),
    );
  }
}

class _CodeBlockCard extends StatefulWidget {
  const _CodeBlockCard({
    required this.language,
    required this.code,
    required this.artifact,
    required this.onOpenArtifact,
  });

  final String language;
  final String code;
  final DetectedArtifact? artifact;
  final void Function(DetectedArtifact artifact) onOpenArtifact;

  @override
  State<_CodeBlockCard> createState() => _CodeBlockCardState();
}

class _CodeBlockCardState extends State<_CodeBlockCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDark;
    final langLabel =
        widget.language.isEmpty ? 'code' : widget.language.toLowerCase();

    return Container(
      decoration: BoxDecoration(
        color: c.codeBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            color: c.codeHeaderBg,
            child: Row(
              children: [
                Text(
                  langLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.textSecondary,
                    fontFamily: 'monospace',
                  ),
                ),
                const Spacer(),
                if (widget.artifact != null) ...[
                  InkWell(
                    onTap: () => widget.onOpenArtifact(widget.artifact!),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            size: 15,
                            color: c.accentWarm,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            'Preview',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.accentWarm,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                InkWell(
                  onTap: _copy,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 14,
                          color: _copied ? c.success : c.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _copied ? 'Copied' : 'Copy',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: _copied ? c.success : c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(13),
            child: SelectableText.rich(
              _buildHighlightedSpan(
                widget.code,
                widget.language,
                isDark: isDark,
                defaultColor: c.textPrimary,
              ),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.5,
                color: c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  TextSpan _buildHighlightedSpan(
    String code,
    String lang, {
    required bool isDark,
    required Color defaultColor,
  }) {
    // Avoid heavy auto-detection on huge streaming blocks
    if (code.length > 12000) {
      return TextSpan(text: code);
    }
    try {
      final result = lang.isNotEmpty
          ? highlight.parse(code, language: lang)
          : highlight.parse(code, autoDetection: false);
      final nodes = result.nodes;
      if (nodes == null || nodes.isEmpty) return TextSpan(text: code);
      return TextSpan(
        children: _convertHighlightNodes(nodes, isDark, defaultColor),
      );
    } catch (_) {
      return TextSpan(text: code);
    }
  }

  List<TextSpan> _convertHighlightNodes(
    List<Node> nodes,
    bool isDark,
    Color defaultColor,
  ) {
    final palette = isDark ? _darkCodePalette : _lightCodePalette;
    final spans = <TextSpan>[];
    for (final node in nodes) {
      final style = node.className != null ? palette[node.className] : null;
      if (node.value != null) {
        spans.add(TextSpan(text: node.value, style: style));
      } else if (node.children != null) {
        spans.add(
          TextSpan(
            style: style,
            children: _convertHighlightNodes(
              node.children!,
              isDark,
              defaultColor,
            ),
          ),
        );
      }
    }
    return spans;
  }

  // Refined muted editorial syntax palette (inspired by GitHub Dark / Claude code theme)
  static const Map<String, TextStyle> _darkCodePalette = {
    'keyword': TextStyle(color: Color(0xFFFF7B72)),
    'built_in': TextStyle(color: Color(0xFFFFA657)),
    'type': TextStyle(color: Color(0xFFFFA657)),
    'literal': TextStyle(color: Color(0xFF79C0FF)),
    'number': TextStyle(color: Color(0xFF79C0FF)),
    'string': TextStyle(color: Color(0xFFA5D6FF)),
    'comment': TextStyle(color: Color(0xFF8B949E), fontStyle: FontStyle.italic),
    'title': TextStyle(color: Color(0xFFD2A8FF)),
    'section': TextStyle(color: Color(0xFF79C0FF), fontWeight: FontWeight.w600),
    'attr': TextStyle(color: Color(0xFF79C0FF)),
    'attribute': TextStyle(color: Color(0xFF79C0FF)),
    'tag': TextStyle(color: Color(0xFF7EE787)),
    'name': TextStyle(color: Color(0xFF7EE787)),
    'meta': TextStyle(color: Color(0xFF8B949E)),
  };

  static const Map<String, TextStyle> _lightCodePalette = {
    'keyword': TextStyle(color: Color(0xFFCF222E)),
    'built_in': TextStyle(color: Color(0xFF953800)),
    'type': TextStyle(color: Color(0xFF953800)),
    'literal': TextStyle(color: Color(0xFF0550AE)),
    'number': TextStyle(color: Color(0xFF0550AE)),
    'string': TextStyle(color: Color(0xFF0A3069)),
    'comment': TextStyle(color: Color(0xFF6E7781), fontStyle: FontStyle.italic),
    'title': TextStyle(color: Color(0xFF8250DF)),
    'section': TextStyle(color: Color(0xFF0550AE), fontWeight: FontWeight.w600),
    'attr': TextStyle(color: Color(0xFF0550AE)),
    'attribute': TextStyle(color: Color(0xFF0550AE)),
    'tag': TextStyle(color: Color(0xFF116329)),
    'name': TextStyle(color: Color(0xFF116329)),
    'meta': TextStyle(color: Color(0xFF6E7781)),
  };
}

/// Claude-inspired sleek monochrome Artifact card.
class _ArtifactCalloutCard extends StatelessWidget {
  const _ArtifactCalloutCard({
    required this.artifact,
    required this.onTap,
  });

  final DetectedArtifact artifact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final icon = switch (artifact.kind) {
      ArtifactKind.html => Icons.web_asset_rounded,
      ArtifactKind.svg => Icons.draw_rounded,
      ArtifactKind.mermaid => Icons.account_tree_outlined,
    };

    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.borderSubtle),
                ),
                child: Icon(icon, size: 18, color: c.textPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      artifact.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${artifact.kindLabel} · Tap to preview',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: c.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.open_in_new_rounded,
                size: 16,
                color: c.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
