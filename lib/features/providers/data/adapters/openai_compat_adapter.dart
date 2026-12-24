import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/network/sse_parser.dart';
import 'package:plugai/core/security/url_security.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';

class OpenAiCompatAdapter implements LlmProviderAdapter {
  OpenAiCompatAdapter({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 120),
                validateStatus: (_) => true,
              ),
            );

  final Dio _dio;

  Map<String, String> _buildHeaders(ProviderConfig config) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...config.customHeaders,
    };
    final key = config.apiKey?.trim();
    if (key != null && key.isNotEmpty) {
      headers['Authorization'] = 'Bearer $key';
    }
    return headers;
  }

  String _endpoint(ProviderConfig config, String path, {bool forceV1 = false}) {
    final baseUri = UrlSecurity.validateAndNormalizeBaseUrl(config.baseUrl);
    var base = baseUri.toString().replaceAll(RegExp(r'/+$'), '');
    if (forceV1 && !_hasVersionSuffix(base)) {
      base = '$base/v1';
    }
    return '$base$path';
  }

  static bool _hasVersionSuffix(String baseUrl) {
    return RegExp(r'/v\d+[a-z0-9]*$', caseSensitive: false).hasMatch(baseUrl);
  }

  @override
  Future<List<DiscoveredModel>> fetchModels(ProviderConfig config) async {
    var url = _endpoint(config, '/models');
    try {
      var response = await _dio.get<dynamic>(
        url,
        options: Options(headers: _buildHeaders(config)),
      );
      if (response.statusCode == 404 && !_hasVersionSuffix(config.baseUrl.trim().replaceAll(RegExp(r'/+$'), ''))) {
        url = _endpoint(config, '/models', forceV1: true);
        response = await _dio.get<dynamic>(
          url,
          options: Options(headers: _buildHeaders(config)),
        );
      }
      if (response.statusCode != 200) {
        throw AppFailure.fromHttpStatus(
          response.statusCode,
          _stringifyBody(response.data),
        );
      }

      final data = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (data is! Map<String, dynamic>) {
        return const [];
      }

      final rawList = (data['data'] as List?) ?? (data['models'] as List?) ?? const [];
      final models = <DiscoveredModel>[];
      for (final item in rawList) {
        if (item is! Map<String, dynamic>) continue;
        final id = (item['id'] as String?) ?? (item['name'] as String?) ?? '';
        if (id.isEmpty) continue;

        final displayName = (item['name'] as String?)?.trim().isNotEmpty == true
            ? (item['name'] as String).trim()
            : id;

        // OpenRouter rich metadata support
        final arch = item['architecture'];
        final modality = arch is Map ? arch['modality']?.toString() : null;
        final contextLen = (item['context_length'] as num?)?.toInt() ??
            (item['max_context_length'] as num?)?.toInt();

        double? inputPer1M;
        double? outputPer1M;
        final pricing = item['pricing'];
        if (pricing is Map) {
          final pPrompt = double.tryParse(pricing['prompt']?.toString() ?? '');
          final pCompletion =
              double.tryParse(pricing['completion']?.toString() ?? '');
          if (pPrompt != null && pPrompt >= 0) {
            inputPer1M = pPrompt * 1000000.0;
          }
          if (pCompletion != null && pCompletion >= 0) {
            outputPer1M = pCompletion * 1000000.0;
          }
        }

        models.add(
          DiscoveredModel(
            modelId: id,
            displayName: displayName,
            supportsVision: ModelCapabilityHeuristics.inferVision(
              id,
              modality: modality,
            ),
            supportsReasoning: ModelCapabilityHeuristics.inferReasoning(id),
            contextLength: contextLen,
            inputPricePer1M: inputPer1M,
            outputPricePer1M: outputPer1M,
          ),
        );
      }

      models.sort((a, b) => a.displayName.compareTo(b.displayName));
      return models;
    } on AppFailure {
      rethrow;
    } on DioException catch (e) {
      throw _mapDioError(e, config.baseUrl);
    } catch (e) {
      throw AppFailure(
        type: FailureType.parsingError,
        message: 'Failed to parse models response: $e',
      );
    }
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
        message: models.isEmpty
            ? 'Connected (${sw.elapsedMilliseconds}ms). No models listed — you can add a model ID manually.'
            : 'Connected (${sw.elapsedMilliseconds}ms) • ${models.length} models discovered',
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
      url = _endpoint(config, '/chat/completions');
    } on AppFailure catch (f) {
      yield ErrorEvent(f);
      return;
    }

    final payload = _buildPayload(config, request);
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
      if (response.statusCode == 404 &&
          !_hasVersionSuffix(config.baseUrl.trim().replaceAll(RegExp(r'/+$'), ''))) {
        final fallbackUrl = _endpoint(config, '/chat/completions', forceV1: true);
        response = await _dio.post<ResponseBody>(
          fallbackUrl,
          data: jsonEncode(payload),
          cancelToken: cancelToken,
          options: Options(
            headers: headers,
            responseType: ResponseType.stream,
          ),
        );
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        yield const CompletedEvent(finishReason: 'stopped');
        return;
      }
      yield ErrorEvent(_mapDioError(e, config.baseUrl));
      return;
    }

    if (response.statusCode != 200) {
      final errorText = await _readStreamAsString(response.data?.stream);
      yield ErrorEvent(
        AppFailure.fromHttpStatus(response.statusCode, errorText),
      );
      return;
    }

    final body = response.data;
    if (body == null) {
      yield const ErrorEvent(
        AppFailure(
          type: FailureType.parsingError,
          message: 'Empty response stream from provider.',
        ),
      );
      return;
    }

    final thinkSplitter = ThinkTagStreamSplitter();
    String? finishReason;

    try {
      await for (final frame in parseSseByteStream(body.stream)) {
        if (cancelToken.isCancelled) {
          finishReason = 'stopped';
          break;
        }
        final data = frame.data.trim();
        if (data.isEmpty) continue;
        if (data == '[DONE]') {
          break;
        }

        final dynamic decoded;
        try {
          decoded = jsonDecode(data);
        } catch (_) {
          continue;
        }
        if (decoded is! Map<String, dynamic>) continue;

        // Provider-level error event embedded in SSE
        if (decoded['error'] != null) {
          final errObj = decoded['error'];
          final msg = errObj is Map
              ? (errObj['message']?.toString() ?? errObj.toString())
              : errObj.toString();
          yield ErrorEvent(
            AppFailure(type: FailureType.serverError, message: msg),
          );
          return;
        }

        // Token usage (may arrive in final chunk with empty choices)
        final usage = decoded['usage'];
        if (usage is Map<String, dynamic>) {
          final prompt = (usage['prompt_tokens'] as num?)?.toInt() ?? 0;
          final completion = (usage['completion_tokens'] as num?)?.toInt() ?? 0;
          int? reasoningTokens;
          final details = usage['completion_tokens_details'];
          if (details is Map<String, dynamic>) {
            reasoningTokens = (details['reasoning_tokens'] as num?)?.toInt();
          }
          if (prompt > 0 || completion > 0) {
            yield UsageEvent(
              promptTokens: prompt,
              completionTokens: completion,
              reasoningTokens: reasoningTokens,
            );
          }
        }

        final choices = decoded['choices'];
        if (choices is List && choices.isNotEmpty) {
          final first = choices.first;
          if (first is Map<String, dynamic>) {
            if (first['finish_reason'] is String) {
              finishReason = first['finish_reason'] as String;
            }
            final delta = first['delta'];
            if (delta is Map<String, dynamic>) {
              final reasoning = (delta['reasoning_content'] as String?) ??
                  (delta['reasoning'] as String?);
              if (reasoning != null && reasoning.isNotEmpty) {
                yield ReasoningDeltaEvent(reasoning);
              }

              final content = delta['content'];
              if (content is String && content.isNotEmpty) {
                for (final ev in thinkSplitter.addChunk(content)) {
                  yield ev;
                }
              }
            }
          }
        }
      }

      for (final ev in thinkSplitter.flush()) {
        yield ev;
      }
      yield CompletedEvent(finishReason: finishReason ?? 'stop');
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        for (final ev in thinkSplitter.flush()) {
          yield ev;
        }
        yield const CompletedEvent(finishReason: 'stopped');
      } else {
        yield ErrorEvent(_mapDioError(e, config.baseUrl));
      }
    } catch (e) {
      yield ErrorEvent(
        AppFailure(
          type: FailureType.networkUnreachable,
          message: 'Stream interrupted: $e',
        ),
      );
    }
  }

  Map<String, dynamic> _buildPayload(
    ProviderConfig config,
    LlmChatRequest request,
  ) {
    final messagesPayload = <Map<String, dynamic>>[];

    final sys = request.systemPrompt?.trim();
    if (sys != null && sys.isNotEmpty) {
      messagesPayload.add({'role': 'system', 'content': sys});
    }

    for (final msg in request.messages) {
      final images = msg.imageAttachments;
      final fullText = msg.buildTextWithFiles();

      if (msg.role == 'user' && images.isNotEmpty) {
        final parts = <Map<String, dynamic>>[];
        if (fullText.isNotEmpty) {
          parts.add({'type': 'text', 'text': fullText});
        }
        for (final img in images) {
          parts.add({
            'type': 'image_url',
            'image_url': {
              'url': 'data:${img.mimeType};base64,${img.base64Data}',
            },
          });
        }
        messagesPayload.add({'role': 'user', 'content': parts});
      } else {
        messagesPayload.add({'role': msg.role, 'content': fullText});
      }
    }

    final p = request.parameters;
    final body = <String, dynamic>{
      'model': request.modelId,
      'messages': messagesPayload,
      'stream': true,
    };

    // Include usage for public OpenAI-compat providers (avoid breaking older local servers)
    if (!UrlSecurity.isLocalOrPrivateHost(
      Uri.tryParse(config.baseUrl)?.host ?? '',
    )) {
      body['stream_options'] = {'include_usage': true};
    }

    if (p.temperature != null) body['temperature'] = p.temperature;
    if (p.topP != null) body['top_p'] = p.topP;
    if (p.maxTokens != null && p.maxTokens! > 0) {
      body['max_tokens'] = p.maxTokens;
    }
    if (p.frequencyPenalty != null && p.frequencyPenalty != 0) {
      body['frequency_penalty'] = p.frequencyPenalty;
    }
    if (p.presencePenalty != null && p.presencePenalty != 0) {
      body['presence_penalty'] = p.presencePenalty;
    }

    if (request.supportsReasoning && p.reasoningEffort != 'off') {
      final host = (Uri.tryParse(config.baseUrl)?.host ?? '').toLowerCase();
      if (host.contains('openrouter.ai')) {
        body['reasoning'] = {'effort': p.reasoningEffort};
      } else if (host.contains('api.openai.com')) {
        body['reasoning_effort'] = p.reasoningEffort;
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
        message: 'Connection timed out while waiting for the provider.',
      );
    }
    if (e.type == DioExceptionType.connectionError) {
      final isLocal = UrlSecurity.isLocalOrPrivateHost(
        Uri.tryParse(baseUrl)?.host ?? '',
      );
      return AppFailure(
        type: FailureType.networkUnreachable,
        message: isLocal
            ? 'Cannot reach local server ($baseUrl). Check that Ollama/LM Studio is running and listening on 0.0.0.0 on the same Wi-Fi.'
            : 'Unable to reach $baseUrl. Check your internet connection and Base URL.',
      );
    }
    if (e.response != null) {
      return AppFailure.fromHttpStatus(
        e.response?.statusCode,
        _stringifyBody(e.response?.data),
      );
    }
    return AppFailure(
      type: FailureType.unknown,
      message: e.message ?? 'Network request failed.',
    );
  }
}
