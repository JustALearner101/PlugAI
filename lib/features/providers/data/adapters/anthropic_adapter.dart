import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/network/sse_parser.dart';
import 'package:plugai/core/security/url_security.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';

class AnthropicAdapter implements LlmProviderAdapter {
  AnthropicAdapter({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 120),
                validateStatus: (_) => true,
              ),
            );

  static const _anthropicVersion = '2023-06-01';
  final Dio _dio;

  Map<String, String> _buildHeaders(ProviderConfig config) {
    return {
      'Content-Type': 'application/json',
      'anthropic-version': _anthropicVersion,
      if (config.apiKey != null && config.apiKey!.trim().isNotEmpty)
        'x-api-key': config.apiKey!.trim(),
      ...config.customHeaders,
    };
  }

  String _endpoint(ProviderConfig config, String path) {
    final baseUri = UrlSecurity.validateAndNormalizeBaseUrl(config.baseUrl);
    var base = baseUri.toString().replaceAll(RegExp(r'/+$'), '');
    if (base.endsWith('/v1')) {
      base = base.substring(0, base.length - 3);
    }
    return '$base$path';
  }

  @override
  Future<List<DiscoveredModel>> fetchModels(ProviderConfig config) async {
    final url = _endpoint(config, '/v1/models');
    try {
      final response = await _dio.get<dynamic>(
        url,
        options: Options(headers: _buildHeaders(config)),
      );
      if (response.statusCode != 200) {
        throw AppFailure.fromHttpStatus(
          response.statusCode,
          _stringifyBody(response.data),
        );
      }

      final data = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (data is! Map<String, dynamic>) return const [];

      final rawList = (data['data'] as List?) ?? const [];
      final models = <DiscoveredModel>[];
      for (final item in rawList) {
        if (item is! Map<String, dynamic>) continue;
        final id = (item['id'] as String?) ?? '';
        if (id.isEmpty) continue;
        final display = (item['display_name'] as String?)?.trim();
        final pricing = _knownPricing(id);
        models.add(
          DiscoveredModel(
            modelId: id,
            displayName: (display != null && display.isNotEmpty) ? display : id,
            supportsVision: true,
            supportsReasoning: ModelCapabilityHeuristics.inferReasoning(id),
            contextLength: 200000,
            inputPricePer1M: pricing.$1,
            outputPricePer1M: pricing.$2,
          ),
        );
      }
      return models;
    } on AppFailure {
      rethrow;
    } on DioException catch (e) {
      throw _mapDioError(e, config.baseUrl);
    }
  }

  (double?, double?) _knownPricing(String modelId) {
    final id = modelId.toLowerCase();
    if (id.contains('opus')) return (15.0, 75.0);
    if (id.contains('sonnet')) return (3.0, 15.0);
    if (id.contains('haiku')) return (0.8, 4.0);
    return (null, null);
  }

  @override
  Future<ConnectionTestResult> testConnection(ProviderConfig config) async {
    final sw = Stopwatch()..start();
    try {
      final models = await fetchModels(config);
      sw.stop();
      return ConnectionTestResult(
        isSuccess: true,
        latencyMs: sw.elapsedMilliseconds,
        models: models,
        message:
            'Connected to Anthropic (${sw.elapsedMilliseconds}ms) • ${models.length} models',
      );
    } on AppFailure catch (f) {
      sw.stop();
      return ConnectionTestResult(
        isSuccess: false,
        latencyMs: sw.elapsedMilliseconds,
        failure: f,
        message: f.message,
      );
    }
  }

  @override
  Stream<LlmStreamEvent> streamChat(
    ProviderConfig config,
    LlmChatRequest request, {
    required CancelToken cancelToken,
  }) async* {
    final String url;
    try {
      url = _endpoint(config, '/v1/messages');
    } on AppFailure catch (f) {
      yield ErrorEvent(f);
      return;
    }

    final payload = _buildPayload(request);
    final headers = _buildHeaders(config)..['Accept'] = 'text/event-stream';

    Response<ResponseBody> response;
    try {
      response = await _dio.post<ResponseBody>(
        url,
        data: jsonEncode(payload),
        cancelToken: cancelToken,
        options: Options(
          headers: headers,
          responseType: ResponseType.stream,
        ),
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        yield const CompletedEvent(finishReason: 'stopped');
        return;
      }
      yield ErrorEvent(_mapDioError(e, config.baseUrl));
      return;
    }

    if (response.statusCode != 200) {
      final errBody = await _readStreamAsString(response.data?.stream);
      yield ErrorEvent(AppFailure.fromHttpStatus(response.statusCode, errBody));
      return;
    }

    final body = response.data;
    if (body == null) {
      yield const ErrorEvent(
        AppFailure(
          type: FailureType.parsingError,
          message: 'Empty response stream from Anthropic.',
        ),
      );
      return;
    }

    var inputTokens = 0;
    var outputTokens = 0;
    String? stopReason;

    try {
      await for (final frame in parseSseByteStream(body.stream)) {
        if (cancelToken.isCancelled) {
          stopReason = 'stopped';
          break;
        }
        final raw = frame.data.trim();
        if (raw.isEmpty) continue;

        final dynamic decoded;
        try {
          decoded = jsonDecode(raw);
        } catch (_) {
          continue;
        }
        if (decoded is! Map<String, dynamic>) continue;

        final eventType = (decoded['type'] as String?) ?? frame.event ?? '';
        switch (eventType) {
          case 'message_start':
            final msg = decoded['message'];
            if (msg is Map<String, dynamic>) {
              final usage = msg['usage'];
              if (usage is Map<String, dynamic>) {
                inputTokens = (usage['input_tokens'] as num?)?.toInt() ?? 0;
              }
            }
          case 'content_block_delta':
            final delta = decoded['delta'];
            if (delta is Map<String, dynamic>) {
              final deltaType = delta['type'] as String?;
              if (deltaType == 'thinking_delta') {
                final thinking = delta['thinking'] as String?;
                if (thinking != null && thinking.isNotEmpty) {
                  yield ReasoningDeltaEvent(thinking);
                }
              } else if (deltaType == 'text_delta') {
                final text = delta['text'] as String?;
                if (text != null && text.isNotEmpty) {
                  yield ContentDeltaEvent(text);
                }
              }
            }
          case 'message_delta':
            final delta = decoded['delta'];
            if (delta is Map<String, dynamic> && delta['stop_reason'] is String) {
              stopReason = delta['stop_reason'] as String;
            }
            final usage = decoded['usage'];
            if (usage is Map<String, dynamic>) {
              outputTokens =
                  (usage['output_tokens'] as num?)?.toInt() ?? outputTokens;
            }
          case 'message_stop':
            break;
          case 'error':
            final err = decoded['error'];
            final msg = err is Map
                ? (err['message']?.toString() ?? err.toString())
                : err?.toString() ?? 'Anthropic stream error';
            yield ErrorEvent(
              AppFailure(type: FailureType.serverError, message: msg),
            );
            return;
        }
      }

      if (inputTokens > 0 || outputTokens > 0) {
        yield UsageEvent(
          promptTokens: inputTokens,
          completionTokens: outputTokens,
        );
      }
      yield CompletedEvent(finishReason: stopReason ?? 'end_turn');
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        yield const CompletedEvent(finishReason: 'stopped');
      } else {
        yield ErrorEvent(_mapDioError(e, config.baseUrl));
      }
    } catch (e) {
      yield ErrorEvent(
        AppFailure(
          type: FailureType.networkUnreachable,
          message: 'Anthropic stream interrupted: $e',
        ),
      );
    }
  }

  Map<String, dynamic> _buildPayload(LlmChatRequest request) {
    final messagesPayload = <Map<String, dynamic>>[];

    for (final msg in request.messages) {
      if (msg.role == 'system') continue;
      final role = msg.role == 'assistant' ? 'assistant' : 'user';
      final images = msg.imageAttachments;
      final text = msg.buildTextWithFiles();

      if (role == 'user' && images.isNotEmpty) {
        final blocks = <Map<String, dynamic>>[];
        for (final img in images) {
          blocks.add({
            'type': 'image',
            'source': {
              'type': 'base64',
              'media_type': img.mimeType,
              'data': img.base64Data,
            },
          });
        }
        if (text.isNotEmpty) {
          blocks.add({'type': 'text', 'text': text});
        }
        messagesPayload.add({'role': 'user', 'content': blocks});
      } else {
        messagesPayload.add({'role': role, 'content': text});
      }
    }

    final p = request.parameters;
    final enableThinking =
        request.supportsReasoning && p.reasoningEffort != 'off';
    final budgetTokens = switch (p.reasoningEffort) {
      'low' => 2048,
      'high' => 10240,
      _ => 4096,
    };

    var maxTokens = p.maxTokens ?? (enableThinking ? budgetTokens + 4096 : 4096);
    if (enableThinking && maxTokens <= budgetTokens) {
      maxTokens = budgetTokens + 2048;
    }

    final body = <String, dynamic>{
      'model': request.modelId,
      'max_tokens': maxTokens,
      'stream': true,
      'messages': messagesPayload,
    };

    final sys = request.systemPrompt?.trim();
    if (sys != null && sys.isNotEmpty) {
      body['system'] = sys;
    }

    if (enableThinking) {
      body['thinking'] = {
        'type': 'enabled',
        'budget_tokens': budgetTokens,
      };
    } else {
      if (p.temperature != null) {
        body['temperature'] = p.temperature!.clamp(0.0, 1.0);
      }
      if (p.topP != null) {
        body['top_p'] = p.topP!.clamp(0.0, 1.0);
      }
    }

    return body;
  }

  Future<String> _readStreamAsString(Stream<Uint8List>? stream) async {
    if (stream == null) return '';
    final bytes = <int>[];
    await for (final chunk in stream) {
      bytes.addAll(chunk);
      if (bytes.length > 8192) break;
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  String _stringifyBody(dynamic data) {
    if (data == null) return '';
    if (data is String) return data;
    try {
      return jsonEncode(data);
    } catch (_) {
      return data.toString();
    }
  }

  AppFailure _mapDioError(DioException e, String baseUrl) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return const AppFailure(
        type: FailureType.timeout,
        message: 'Timed out waiting for Anthropic API.',
      );
    }
    if (e.response != null) {
      return AppFailure.fromHttpStatus(
        e.response?.statusCode,
        _stringifyBody(e.response?.data),
      );
    }
    return AppFailure(
      type: FailureType.networkUnreachable,
      message: e.message ?? 'Cannot connect to $baseUrl.',
    );
  }
}
