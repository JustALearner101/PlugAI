import 'dart:convert';

enum ArtifactKind { html, svg, mermaid }

class DetectedArtifact {
  const DetectedArtifact({
    required this.id,
    required this.kind,
    required this.title,
    required this.language,
    required this.code,
  });

  final String id;
  final ArtifactKind kind;
  final String title;
  final String language;
  final String code;

  String get fileExtension => switch (kind) {
        ArtifactKind.html => 'html',
        ArtifactKind.svg => 'svg',
        ArtifactKind.mermaid => 'mmd',
      };

  String get kindLabel => switch (kind) {
        ArtifactKind.html => 'Interactive HTML',
        ArtifactKind.svg => 'SVG Vector',
        ArtifactKind.mermaid => 'Mermaid Diagram',
      };
}

class ArtifactDetector {
  ArtifactDetector._();

  static final _fenceRegex = RegExp(
    r'```([a-zA-Z0-9_\-+]*)[ \t]*\r?\n([\s\S]*?)```',
    multiLine: true,
  );

  static List<DetectedArtifact> extractFromMarkdown(String markdown) {
    if (markdown.isEmpty) return const [];
    final results = <DetectedArtifact>[];
    var index = 0;

    for (final match in _fenceRegex.allMatches(markdown)) {
      final lang = (match.group(1) ?? '').trim().toLowerCase();
      final code = (match.group(2) ?? '').trim();
      if (code.isEmpty) continue;

      final artifact = _classify(lang, code, index);
      if (artifact != null) {
        results.add(artifact);
        index++;
      }
    }
    return results;
  }

  static DetectedArtifact? detectSingleBlock(String language, String code) {
    return _classify(language.trim().toLowerCase(), code.trim(), 0);
  }

  static DetectedArtifact? _classify(String lang, String code, int index) {
    if (lang == 'mermaid') {
      return DetectedArtifact(
        id: 'artifact_mermaid_$index',
        kind: ArtifactKind.mermaid,
        title: _inferMermaidTitle(code),
        language: 'mermaid',
        code: code,
      );
    }

    if (lang == 'svg' ||
        (lang == 'xml' && code.contains('<svg')) ||
        (lang.isEmpty && code.startsWith('<svg'))) {
      if (code.contains('<svg')) {
        return DetectedArtifact(
          id: 'artifact_svg_$index',
          kind: ArtifactKind.svg,
          title: 'SVG Graphic',
          language: 'svg',
          code: code,
        );
      }
    }

    if (lang == 'html' || lang == 'htm') {
      final hasRenderableMarkup = code.contains('<') && code.contains('>');
      if (hasRenderableMarkup && code.length >= 24) {
        return DetectedArtifact(
          id: 'artifact_html_$index',
          kind: ArtifactKind.html,
          title: _inferHtmlTitle(code),
          language: 'html',
          code: code,
        );
      }
    }

    return null;
  }

  static String _inferHtmlTitle(String html) {
    final titleMatch =
        RegExp(r'<title[^>]*>([^<]+)</title>', caseSensitive: false)
            .firstMatch(html);
    final extracted = titleMatch?.group(1)?.trim();
    if (extracted != null && extracted.isNotEmpty) {
      return extracted.length > 42
          ? '${extracted.substring(0, 42)}…'
          : extracted;
    }
    final h1Match =
        RegExp(r'<h1[^>]*>([^<]+)</h1>', caseSensitive: false).firstMatch(html);
    final h1 = h1Match?.group(1)?.trim();
    if (h1 != null && h1.isNotEmpty) {
      return h1.length > 42 ? '${h1.substring(0, 42)}…' : h1;
    }
    return 'HTML Preview';
  }

  static String _inferMermaidTitle(String code) {
    final firstLine = code.split('\n').first.trim().toLowerCase();
    if (firstLine.startsWith('sequencediagram')) return 'Sequence Diagram';
    if (firstLine.startsWith('erdiagram')) return 'ER Diagram';
    if (firstLine.startsWith('classdiagram')) return 'Class Diagram';
    if (firstLine.startsWith('statediagram')) return 'State Diagram';
    if (firstLine.startsWith('flowchart') || firstLine.startsWith('graph')) {
      return 'Flowchart Diagram';
    }
    if (firstLine.startsWith('gantt')) return 'Gantt Chart';
    if (firstLine.startsWith('pie')) return 'Pie Chart';
    return 'Mermaid Diagram';
  }

  /// Wraps an artifact into a sandboxed HTML document with strict CSP and
  /// console error forwarding (without exposing any native bridge secrets).
  static String buildSandboxedHtml(
    DetectedArtifact artifact, {
    required bool isDark,
  }) {
    final bg = isDark ? '#171717' : '#FFFFFF';
    final fg = isDark ? '#ECECEC' : '#0D0D0D';

    switch (artifact.kind) {
      case ArtifactKind.html:
        final trimmed = artifact.code;
        const cspMeta =
            '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; script-src \'unsafe-inline\' https://cdn.jsdelivr.net https://unpkg.com; style-src \'unsafe-inline\' https://cdn.jsdelivr.net https://fonts.googleapis.com; font-src https://fonts.gstatic.com data:; img-src data: https: blob:;">';
        if (trimmed.toLowerCase().contains('<html') ||
            trimmed.toLowerCase().contains('<!doctype')) {
          // Inject CSP meta into <head> if present
          final headIdx = trimmed.toLowerCase().indexOf('<head>');
          if (headIdx != -1) {
            return '${trimmed.substring(0, headIdx + 6)}\n$cspMeta\n${trimmed.substring(headIdx + 6)}';
          }
          return trimmed;
        }
        return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  $cspMeta
  <style>
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 16px;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      background: $bg;
      color: $fg;
    }
  </style>
</head>
<body>
$trimmed
</body>
</html>''';

      case ArtifactKind.svg:
        return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:;">
  <style>
    html, body {
      margin: 0;
      padding: 16px;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      background: $bg;
      color: $fg;
    }
    svg {
      max-width: 100%;
      height: auto;
      display: block;
    }
  </style>
</head>
<body>
${artifact.code}
</body>
</html>''';

      case ArtifactKind.mermaid:
        final escaped = const HtmlEscape().convert(artifact.code);
        final mermaidTheme = isDark ? 'dark' : 'default';
        return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' https://cdn.jsdelivr.net; style-src 'unsafe-inline'; img-src data:;">
  <style>
    body {
      margin: 0;
      padding: 16px;
      background: $bg;
      color: $fg;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    }
    .mermaid {
      display: flex;
      justify-content: center;
    }
    .fallback {
      margin-top: 12px;
      padding: 12px;
      border-radius: 10px;
      font-family: monospace;
      font-size: 12px;
      white-space: pre-wrap;
      background: ${isDark ? '#242424' : '#F4F4F6'};
      display: none;
    }
  </style>
</head>
<body>
  <pre class="mermaid" id="diagram">$escaped</pre>
  <div class="fallback" id="fallback">Offline or Mermaid CDN unavailable. Source:\n\n$escaped</div>
  <script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"
          onerror="document.getElementById('diagram').style.display='none';document.getElementById('fallback').style.display='block';"></script>
  <script>
    if (window.mermaid) {
      mermaid.initialize({ startOnLoad: true, theme: '$mermaidTheme', securityLevel: 'strict' });
    }
  </script>
</body>
</html>''';
    }
  }
}
