import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/features/providers/data/adapters/anthropic_adapter.dart';
import 'package:plugai/features/providers/data/adapters/gemini_adapter.dart';
import 'package:plugai/features/providers/data/adapters/openai_compat_adapter.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';

typedef _MockHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.handler);
  final _MockHandler handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Dio _mockDio(_MockHandler handler) {
  final dio = Dio(BaseOptions(validateStatus: (_) => true));
  dio.httpClientAdapter = _FakeHttpAdapter(handler);
  return dio;
}

void main() {
  group('OpenAiCompatAdapter', () {
    test('discovers OpenRouter models with per-1M pricing and vision/reasoning flags', () async {
      final dio = _mockDio((opts) async {
        expect(opts.path, 'https://openrouter.ai/api/v1/models');
        expect(opts.headers['Authorization'], 'Bearer sk-or-test');
        return ResponseBody.fromString(
          jsonEncode({
            'data': [
              {
                'id': 'deepseek/deepseek-r1',
                'name': 'DeepSeek R1',
                'context_length': 128000,
                'architecture': {'modality': 'text->text'},
                'pricing': {'prompt': '0.00000055', 'completion': '0.00000219'},
              },
              {
                'id': 'openai/gpt-4o',
                'name': 'GPT-4o',
                'context_length': 128000,
                'architecture': {'modality': 'text+image->text'},
                'pricing': {'prompt': '0.0000025', 'completion': '0.00001'},
              },
            ],
          }),
          200,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      });

      final adapter = OpenAiCompatAdapter(dio: dio);
      final models = await adapter.fetchModels(
        const ProviderConfig(
          id: 'p1',
          name: 'OpenRouter',
          adapterType: ProviderAdapterType.openaiCompat,
          baseUrl: 'https://openrouter.ai/api/v1',
          apiKey: 'sk-or-test',
        ),
      );

      expect(models.length, 2);
      final r1 = models.firstWhere((m) => m.modelId == 'deepseek/deepseek-r1');
      expect(r1.supportsReasoning, isTrue);
      expect(r1.supportsVision, isFalse);
      expect(r1.inputPricePer1M, closeTo(0.55, 0.001));
      expect(r1.outputPricePer1M, closeTo(2.19, 0.001));

      final gpt4o = models.firstWhere((m) => m.modelId == 'openai/gpt-4o');
      expect(gpt4o.supportsVision, isTrue);
    });

    test('streams reasoning_content, content deltas, and usage events', () async {
      final sseBody = [
        'data: ${jsonEncode({'choices': [{'delta': {'reasoning_content': 'Checking math...'}}]})}\n\n',
        'data: ${jsonEncode({'choices': [{'delta': {'content': 'The answer is '}}]})}\n\n',
        'data: ${jsonEncode({'choices': [{'delta': {'content': '42.'}, 'finish_reason': 'stop'}]})}\n\n',
        'data: ${jsonEncode({'choices': [], 'usage': {'prompt_tokens': 12, 'completion_tokens': 8, 'completion_tokens_details': {'reasoning_tokens': 5}}})}\n\n',
        'data: [DONE]\n\n',
      ].join();

      final dio = _mockDio((opts) async {
        expect(opts.path, 'https://api.deepseek.com/v1/chat/completions');
        return ResponseBody.fromString(
          sseBody,
          200,
          headers: {Headers.contentTypeHeader: ['text/event-stream']},
        );
      });

      final adapter = OpenAiCompatAdapter(dio: dio);
      final events = await adapter
          .streamChat(
            const ProviderConfig(
              id: 'ds',
              name: 'DeepSeek',
              adapterType: ProviderAdapterType.openaiCompat,
              baseUrl: 'https://api.deepseek.com/v1',
              apiKey: 'sk-ds',
            ),
            const LlmChatRequest(
              modelId: 'deepseek-reasoner',
              messages: [LlmChatMessage(role: 'user', content: '6 * 7?')],
              supportsReasoning: true,
            ),
            cancelToken: CancelToken(),
          )
          .toList();

      expect(
        events.whereType<ReasoningDeltaEvent>().map((e) => e.text).join(),
        'Checking math...',
      );
      expect(
        events.whereType<ContentDeltaEvent>().map((e) => e.text).join(),
        'The answer is 42.',
      );
      final usage = events.whereType<UsageEvent>().single;
      expect(usage.promptTokens, 12);
      expect(usage.completionTokens, 8);
      expect(usage.reasoningTokens, 5);
      expect(events.last, isA<CompletedEvent>());
    });

    test('maps HTTP 401 to unauthorized AppFailure', () async {
      final dio = _mockDio((_) async {
        return ResponseBody.fromString(
          '{"error":{"message":"Invalid API key provided"}}',
          401,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      });

      final adapter = OpenAiCompatAdapter(dio: dio);
      final res = await adapter.testConnection(
        const ProviderConfig(
          id: 'p1',
          name: 'OpenAI',
          adapterType: ProviderAdapterType.openaiCompat,
          baseUrl: 'https://api.openai.com/v1',
          apiKey: 'bad-key',
        ),
      );
      expect(res.isSuccess, isFalse);
      expect(res.failure?.type, FailureType.unauthorized);
      expect(res.message, contains('Invalid API key'));
    });
  });

  group('AnthropicAdapter', () {
    test('streams extended thinking and omits temperature when thinking enabled', () async {
      Map<String, dynamic>? capturedPayload;
      final sseBody = [
        'event: message_start\ndata: ${jsonEncode({'type': 'message_start', 'message': {'usage': {'input_tokens': 20}}})}\n\n',
        'event: content_block_delta\ndata: ${jsonEncode({'type': 'content_block_delta', 'delta': {'type': 'thinking_delta', 'thinking': 'Analyzing carefully'}})}\n\n',
        'event: content_block_delta\ndata: ${jsonEncode({'type': 'content_block_delta', 'delta': {'type': 'text_delta', 'text': 'Hello from Claude!'}})}\n\n',
        'event: message_delta\ndata: ${jsonEncode({'type': 'message_delta', 'delta': {'stop_reason': 'end_turn'}, 'usage': {'output_tokens': 14}})}\n\n',
        'event: message_stop\ndata: {"type":"message_stop"}\n\n',
      ].join();

      final dio = _mockDio((opts) async {
        expect(opts.headers['x-api-key'], 'sk-ant-test');
        expect(opts.headers['anthropic-version'], '2023-06-01');
        capturedPayload = jsonDecode(opts.data as String) as Map<String, dynamic>;
        return ResponseBody.fromString(
          sseBody,
          200,
          headers: {Headers.contentTypeHeader: ['text/event-stream']},
        );
      });

      final adapter = AnthropicAdapter(dio: dio);
      final events = await adapter
          .streamChat(
            const ProviderConfig(
              id: 'anth',
              name: 'Anthropic',
              adapterType: ProviderAdapterType.anthropic,
              baseUrl: 'https://api.anthropic.com',
              apiKey: 'sk-ant-test',
            ),
            const LlmChatRequest(
              modelId: 'claude-sonnet-4-20250514',
              systemPrompt: 'Be helpful.',
              messages: [LlmChatMessage(role: 'user', content: 'Hi')],
              parameters: ModelParameters(temperature: 0.7, reasoningEffort: 'medium'),
              supportsReasoning: true,
            ),
            cancelToken: CancelToken(),
          )
          .toList();

      expect(capturedPayload?['thinking'], isNotNull);
      expect(capturedPayload?.containsKey('temperature'), isFalse);
      expect(capturedPayload?['system'], 'Be helpful.');
      expect(
        events.whereType<ReasoningDeltaEvent>().map((e) => e.text).join(),
        'Analyzing carefully',
      );
      expect(
        events.whereType<ContentDeltaEvent>().map((e) => e.text).join(),
        'Hello from Claude!',
      );
      final usage = events.whereType<UsageEvent>().single;
      expect(usage.promptTokens, 20);
      expect(usage.completionTokens, 14);
    });
  });

  group('GeminiAdapter', () {
    test('authenticates via x-goog-api-key header and separates thought parts', () async {
      final sseBody = [
        'data: ${jsonEncode({'candidates': [{'content': {'parts': [{'text': 'Internal thought', 'thought': true}]}}]})}\n\n',
        'data: ${jsonEncode({'candidates': [{'content': {'parts': [{'text': 'Gemini reply'}]}, 'finishReason': 'STOP'}], 'usageMetadata': {'promptTokenCount': 15, 'candidatesTokenCount': 9, 'thoughtsTokenCount': 6}})}\n\n',
      ].join();

      final dio = _mockDio((opts) async {
        expect(opts.headers['x-goog-api-key'], 'AIzaTestKey');
        expect(opts.path, contains('gemini-2.5-pro:streamGenerateContent?alt=sse'));
        expect(opts.path, isNot(contains('AIzaTestKey')));
        return ResponseBody.fromString(
          sseBody,
          200,
          headers: {Headers.contentTypeHeader: ['text/event-stream']},
        );
      });

      final adapter = GeminiAdapter(dio: dio);
      final events = await adapter
          .streamChat(
            const ProviderConfig(
              id: 'gem',
              name: 'Gemini',
              adapterType: ProviderAdapterType.gemini,
              baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
              apiKey: 'AIzaTestKey',
            ),
            const LlmChatRequest(
              modelId: 'gemini-2.5-pro',
              systemPrompt: 'Concise.',
              messages: [LlmChatMessage(role: 'user', content: 'Explain SSE')],
              supportsReasoning: true,
            ),
            cancelToken: CancelToken(),
          )
          .toList();

      expect(
        events.whereType<ReasoningDeltaEvent>().map((e) => e.text).join(),
        'Internal thought',
      );
      expect(
        events.whereType<ContentDeltaEvent>().map((e) => e.text).join(),
        'Gemini reply',
      );
      final usage = events.whereType<UsageEvent>().single;
      expect(usage.promptTokens, 15);
      expect(usage.completionTokens, 9);
      expect(usage.reasoningTokens, 6);
    });
  });
}
