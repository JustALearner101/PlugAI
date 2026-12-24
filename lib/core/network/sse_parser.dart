import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:plugai/features/providers/domain/llm_types.dart';

class SseFrame {
  const SseFrame({this.event, required this.data});
  final String? event;
  final String data;
}

/// Parses a byte stream of Server-Sent Events (SSE) safely across arbitrary TCP
/// chunk boundaries, supporting both CRLF and LF, comments (`:keep-alive`), and
/// multi-line `data:` payloads.
Stream<SseFrame> parseSseByteStream(Stream<Uint8List> byteStream) async* {
  final lineStream = byteStream
      .map((chunk) => chunk as List<int>)
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());

  String? currentEvent;
  final dataLines = <String>[];

  await for (final line in lineStream) {
    if (line.isEmpty) {
      if (dataLines.isNotEmpty) {
        yield SseFrame(event: currentEvent, data: dataLines.join('\n'));
        dataLines.clear();
      }
      currentEvent = null;
      continue;
    }

    if (line.startsWith(':')) {
      // SSE comment / keep-alive (e.g. OpenRouter ": OPENROUTER PROCESSING")
      continue;
    }

    if (line.startsWith('event:')) {
      currentEvent = line.substring(6).trim();
    } else if (line.startsWith('data:')) {
      var payload = line.substring(5);
      if (payload.startsWith(' ')) {
        payload = payload.substring(1);
      }
      dataLines.add(payload);
    }
  }

  // Flush trailing data if provider closed stream without a trailing blank line
  if (dataLines.isNotEmpty) {
    yield SseFrame(event: currentEvent, data: dataLines.join('\n'));
  }
}

/// Stateful splitter for `<think>...</think>` tags inside content deltas.
/// Handles tags split across multiple SSE chunks (e.g. `<thi` + `nk>`).
class ThinkTagStreamSplitter {
  static const _openTag = '<think>';
  static const _closeTag = '</think>';

  bool _inThink = false;
  String _buffer = '';

  List<LlmStreamEvent> addChunk(String text) {
    if (text.isEmpty) return const [];
    _buffer += text;
    final events = <LlmStreamEvent>[];

    while (_buffer.isNotEmpty) {
      if (!_inThink) {
        final idx = _buffer.indexOf(_openTag);
        if (idx != -1) {
          if (idx > 0) {
            events.add(ContentDeltaEvent(_buffer.substring(0, idx)));
          }
          _buffer = _buffer.substring(idx + _openTag.length);
          _inThink = true;
          continue;
        }

        final partialLen = _partialSuffixMatchLength(_buffer, _openTag);
        final safeLen = _buffer.length - partialLen;
        if (safeLen > 0) {
          events.add(ContentDeltaEvent(_buffer.substring(0, safeLen)));
          _buffer = _buffer.substring(safeLen);
        }
        break;
      } else {
        final idx = _buffer.indexOf(_closeTag);
        if (idx != -1) {
          if (idx > 0) {
            events.add(ReasoningDeltaEvent(_buffer.substring(0, idx)));
          }
          _buffer = _buffer.substring(idx + _closeTag.length);
          _inThink = false;
          continue;
        }

        final partialLen = _partialSuffixMatchLength(_buffer, _closeTag);
        final safeLen = _buffer.length - partialLen;
        if (safeLen > 0) {
          events.add(ReasoningDeltaEvent(_buffer.substring(0, safeLen)));
          _buffer = _buffer.substring(safeLen);
        }
        break;
      }
    }

    return events;
  }

  List<LlmStreamEvent> flush() {
    if (_buffer.isEmpty) return const [];
    final leftover = _buffer;
    _buffer = '';
    return [
      _inThink ? ReasoningDeltaEvent(leftover) : ContentDeltaEvent(leftover),
    ];
  }

  static int _partialSuffixMatchLength(String text, String tag) {
    final maxCheck = text.length < tag.length - 1 ? text.length : tag.length - 1;
    for (var len = maxCheck; len >= 1; len--) {
      if (text.endsWith(tag.substring(0, len))) {
        return len;
      }
    }
    return 0;
  }
}
