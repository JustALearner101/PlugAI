import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/network/sse_parser.dart';
import 'package:plugai/core/security/url_security.dart';
import 'package:plugai/core/utils/token_estimator.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';

void main() {
  group('UrlSecurity', () {
    test('allows HTTPS for public providers and strips trailing slash', () {
      final uri = UrlSecurity.validateAndNormalizeBaseUrl(
        'https://openrouter.ai/api/v1///',
      );
      expect(uri.toString(), 'https://openrouter.ai/api/v1');
    });

    test('blocks cleartext HTTP for public hosts', () {
      expect(
        () => UrlSecurity.validateAndNormalizeBaseUrl('http://api.openai.com/v1'),
        throwsA(
          isA<AppFailure>().having((f) => f.type, 'type', FailureType.insecureUrl),
        ),
      );
    });

    test('allows cleartext HTTP for local/RFC1918 LAN hosts (Ollama/LM Studio)', () {
      for (final url in [
        'http://localhost:11434/v1',
        'http://127.0.0.1:1234/v1',
        'http://192.168.1.42:11434/v1',
        'http://10.0.0.8:8000/v1',
        'http://172.20.10.2:11434/v1',
        'http://workstation.local:11434/v1',
      ]) {
        final uri = UrlSecurity.validateAndNormalizeBaseUrl(url);
        expect(uri.scheme, 'http');
      }
    });
  });

  group('TokenEstimator', () {
    test('calculates USD cost and formats USD and IDR cleanly', () {
      final cost = TokenEstimator.calculateCostUsd(
        promptTokens: 100000,
        completionTokens: 50000,
        inputPricePer1M: 3.0,
        outputPricePer1M: 15.0,
      );
      // 0.1 * 3 + 0.05 * 15 = 0.3 + 0.75 = 1.05
      expect(cost, closeTo(1.05, 0.0001));
      expect(TokenEstimator.formatCostUsd(cost), r'$1.050');
      expect(
        TokenEstimator.formatCostUsd(cost, idrRate: 16000, showIdr: true),
        'Rp16.800',
      );
    });

    test('formats token counts with optional approximate tilde', () {
      expect(TokenEstimator.formatTokenCount(420), '420');
      expect(TokenEstimator.formatTokenCount(420, approximate: true), '~420');
      expect(TokenEstimator.formatTokenCount(128000), '128.0k');
      expect(TokenEstimator.formatTokenCount(1500000), '1.50M');
    });
  });

  group('SSE Parser & ThinkTagStreamSplitter', () {
    test('parses SSE across arbitrary chunk boundaries and skips comments', () async {
      const payload = ': OPENROUTER PROCESSING\n\n'
          'event: delta\r\n'
          'data: {"hello":"world"}\r\n\r\n'
          'data: [DONE]\n\n';
      final bytes = utf8.encode(payload);
      // Split into tiny 5-byte chunks to torture-test line framing
      final chunks = <Uint8List>[];
      for (var i = 0; i < bytes.length; i += 5) {
        final end = (i + 5 < bytes.length) ? i + 5 : bytes.length;
        chunks.add(Uint8List.fromList(bytes.sublist(i, end)));
      }

      final frames = await parseSseByteStream(Stream.fromIterable(chunks)).toList();
      expect(frames.length, 2);
      expect(frames[0].event, 'delta');
      expect(frames[0].data, '{"hello":"world"}');
      expect(frames[1].data, '[DONE]');
    });

    test('splits <think>...</think> tags even when split mid-tag across chunks', () {
      final splitter = ThinkTagStreamSplitter();
      final events = <LlmStreamEvent>[
        ...splitter.addChunk('Intro <thi'),
        ...splitter.addChunk('nk>step 1 '),
        ...splitter.addChunk('and step 2</th'),
        ...splitter.addChunk('ink>Final answer.'),
        ...splitter.flush(),
      ];

      final reasoning = events
          .whereType<ReasoningDeltaEvent>()
          .map((e) => e.text)
          .join();
      final content = events
          .whereType<ContentDeltaEvent>()
          .map((e) => e.text)
          .join();

      expect(reasoning, 'step 1 and step 2');
      expect(content, 'Intro Final answer.');
    });
  });
}
