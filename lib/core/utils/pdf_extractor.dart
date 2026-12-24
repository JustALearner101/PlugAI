import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

class PdfExtractionResult {
  const PdfExtractionResult({
    required this.text,
    required this.pageCount,
    required this.truncated,
  });

  final String text;
  final int pageCount;
  final bool truncated;
}

/// Extracts text from PDF files off the main UI thread using pure-Dart
/// syncfusion_flutter_pdf inside Isolate.run.
class PdfExtractor {
  PdfExtractor._();

  static const int maxExtractedChars = 120000;

  static Future<PdfExtractionResult> extractFromFile(String path) async {
    final bytes = await File(path).readAsBytes();
    return extractFromBytes(bytes);
  }

  static Future<PdfExtractionResult> extractFromBytes(Uint8List bytes) {
    return Isolate.run(() {
      final document = PdfDocument(inputBytes: bytes);
      try {
        final pageCount = document.pages.count;
        final extractor = PdfTextExtractor(document);
        final buf = StringBuffer();
        var truncated = false;

        for (var i = 0; i < pageCount; i++) {
          final pageText = extractor
              .extractText(startPageIndex: i, endPageIndex: i)
              .replaceAll(RegExp(r'\r\n?'), '\n')
              .trim();
          if (pageText.isEmpty) continue;

          final section = '--- Page ${i + 1} ---\n$pageText\n\n';
          if (buf.length + section.length > maxExtractedChars) {
            final remaining = maxExtractedChars - buf.length;
            if (remaining > 60) {
              buf.write(section.substring(0, remaining));
            }
            buf.write('\n[... Truncated after $maxExtractedChars characters ...]');
            truncated = true;
            break;
          }
          buf.write(section);
        }

        return PdfExtractionResult(
          text: buf.toString().trim(),
          pageCount: pageCount,
          truncated: truncated,
        );
      } finally {
        document.dispose();
      }
    });
  }
}
