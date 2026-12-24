import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/features/chat/domain/streaming_markdown_sanitizer.dart';
import 'package:plugai/features/providers/data/adapters/openai_compat_adapter.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';

class _FallbackMockAdapter implements HttpClientAdapter {
  _FallbackMockAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  group('StreamingMarkdownSanitizer', () {
    test('auto-closes unclosed fenced code block mid-stream', () {
      const partial = 'Here is Dart:\n```dart\nvoid main() {\n  print("hi");';
      final sanitized = StreamingMarkdownSanitizer.sanitize(partial);
      expect(sanitized.endsWith('\n```'), isTrue);
    });

    test('leaves balanced fenced code block untouched', () {
      const complete = '```dart\nvoid main() {}\n```';
      expect(StreamingMarkdownSanitizer.sanitize(complete), complete);
    });

    test('auto-closes unclosed bold and inline code on trailing line', () {
      expect(
        StreamingMarkdownSanitizer.sanitize('Hello **world'),
        'Hello **world**',
      );
      expect(
        StreamingMarkdownSanitizer.sanitize('Run `flutter test'),
        'Run `flutter test`',
      );
    });

    test('auto-closes unclosed display math block', () {
      const partial = 'Formula:\n\$\$\nE = mc^2';
      expect(
        StreamingMarkdownSanitizer.sanitize(partial),
        'Formula:\n\$\$\nE = mc^2\n\$\$',
      );
    });
  });

  group('OpenAiCompatAdapter /v1 auto-fallback (SumoPod / LiteLLM)', () {
    test('retries /v1/models and /v1/chat/completions when bare domain returns 404', () async {
      final requestedPaths = <String>[];
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _FallbackMockAdapter((opts) async {
        requestedPaths.add(opts.path);
        if (opts.path == 'https://ai.sumopod.com/models') {
          return ResponseBody.fromString('{"detail":"Not Found"}', 404);
        }
        if (opts.path == 'https://ai.sumopod.com/v1/models') {
          return ResponseBody.fromString(
            jsonEncode({
              'data': [
                {'id': 'gpt-4o-mini'},
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        if (opts.path == 'https://ai.sumopod.com/chat/completions') {
          return ResponseBody.fromString('{"detail":"Not Found"}', 404);
        }
        if (opts.path == 'https://ai.sumopod.com/v1/chat/completions') {
          final sse =
              'data: ${jsonEncode({'choices': [{'delta': {'content': 'Works!'}, 'finish_reason': 'stop'}]})}\n\n'
              'data: [DONE]\n\n';
          return ResponseBody.fromString(
            sse,
            200,
            headers: {Headers.contentTypeHeader: ['text/event-stream']},
          );
        }
        return ResponseBody.fromString('Not found', 404);
      });

      final adapter = OpenAiCompatAdapter(dio: dio);
      const config = ProviderConfig(
        id: 'sumo',
        name: 'SumoPod AI',
        adapterType: ProviderAdapterType.openaiCompat,
        baseUrl: 'https://ai.sumopod.com',
        apiKey: 'sk-sumo',
      );

      final models = await adapter.fetchModels(config);
      expect(models.map((m) => m.modelId), ['gpt-4o-mini']);

      final events = await adapter
          .streamChat(
            config,
            const LlmChatRequest(
              modelId: 'gpt-4o-mini',
              messages: [LlmChatMessage(role: 'user', content: 'Hi')],
            ),
            cancelToken: CancelToken(),
          )
          .toList();

      expect(
        events.whereType<ContentDeltaEvent>().map((e) => e.text).join(),
        'Works!',
      );
      expect(requestedPaths, [
        'https://ai.sumopod.com/models',
        'https://ai.sumopod.com/v1/models',
        'https://ai.sumopod.com/chat/completions',
        'https://ai.sumopod.com/v1/chat/completions',
      ]);
    });
  });
}
