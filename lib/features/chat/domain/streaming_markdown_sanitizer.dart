/// Auto-closes incomplete Markdown constructs while an LLM response is still
/// streaming (e.g. unclosed fenced code blocks, inline code, bold `**`, or
/// display math `$$`) to prevent visual flicker and broken layout mid-stream.
class StreamingMarkdownSanitizer {
  StreamingMarkdownSanitizer._();

  static String sanitize(String raw) {
    if (raw.isEmpty) return raw;

    var out = raw;
    final lines = out.split('\n');

    // 1. Track unclosed fenced code blocks (```)
    var inCodeFence = false;
    for (final line in lines) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```')) {
        inCodeFence = !inCodeFence;
      }
    }

    if (inCodeFence) {
      // Close the active code fence cleanly without touching inline markdown inside code
      if (!out.endsWith('\n')) {
        out = '$out\n';
      }
      return '$out```';
    }

    // 2. Track unclosed display math blocks ($$)
    final doubleDollarCount = RegExp(r'(?<!\\)\$\$').allMatches(out).length;
    if (doubleDollarCount.isOdd) {
      return '$out\n\$\$';
    }

    // 3. Auto-close unclosed inline formatting on the trailing active line
    final lastNewline = out.lastIndexOf('\n');
    final prefix = lastNewline == -1 ? '' : out.substring(0, lastNewline + 1);
    var tail = lastNewline == -1 ? out : out.substring(lastNewline + 1);

    // Unclosed inline code backtick (`)
    final singleBackticks = RegExp(r'(?<!`)`(?!`)').allMatches(tail).length;
    if (singleBackticks.isOdd) {
      tail = '$tail`';
    } else {
      // Unclosed bold (**) only when not inside inline code
      final boldCount = RegExp(r'(?<!\\)\*\*').allMatches(tail).length;
      if (boldCount.isOdd && !tail.endsWith('*')) {
        tail = '$tail**';
      }
    }

    return '$prefix$tail';
  }
}
