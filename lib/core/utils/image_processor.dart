import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class ProcessedImageResult {
  const ProcessedImageResult({
    required this.bytes,
    required this.mimeType,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final String mimeType;
  final int width;
  final int height;

  String get base64Data => base64Encode(bytes);
}

/// Resizes and JPEG-compresses vision attachments off the UI thread using Dart Isolate.
class ImageProcessor {
  ImageProcessor._();

  static const int defaultMaxDimension = 1568;
  static const int defaultQuality = 85;

  static Future<ProcessedImageResult> compressFileInIsolate(
    String path, {
    int maxDimension = defaultMaxDimension,
    int quality = defaultQuality,
  }) async {
    final rawBytes = await File(path).readAsBytes();
    return compressBytesInIsolate(
      rawBytes,
      maxDimension: maxDimension,
      quality: quality,
    );
  }

  static Future<ProcessedImageResult> compressBytesInIsolate(
    Uint8List rawBytes, {
    int maxDimension = defaultMaxDimension,
    int quality = defaultQuality,
  }) async {
    return Isolate.run(() {
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) {
        return ProcessedImageResult(
          bytes: rawBytes,
          mimeType: 'image/jpeg',
          width: 0,
          height: 0,
        );
      }

      img.Image processed = decoded;
      final longest =
          decoded.width > decoded.height ? decoded.width : decoded.height;
      if (longest > maxDimension) {
        if (decoded.width >= decoded.height) {
          processed = img.copyResize(
            decoded,
            width: maxDimension,
            interpolation: img.Interpolation.linear,
          );
        } else {
          processed = img.copyResize(
            decoded,
            height: maxDimension,
            interpolation: img.Interpolation.linear,
          );
        }
      }

      final encoded = Uint8List.fromList(
        img.encodeJpg(processed, quality: quality),
      );
      return ProcessedImageResult(
        bytes: encoded,
        mimeType: 'image/jpeg',
        width: processed.width,
        height: processed.height,
      );
    });
  }
}
