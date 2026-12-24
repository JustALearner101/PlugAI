import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/network/sse_parser.dart';
import 'package:plugai/core/security/url_security.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';

class GeminiAdapter implements LlmProviderAdapter {
  GeminiAdapter({Dio? dio})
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
    return {
      'Content-Type': 'application/json',
      if (config.apiKey != null && config.apiKey!.trim().isNotEmpty)
        'x-goog-api-key': config.apiKey!.trim(),
      ...config.customHeaders,
    };
  }

  String _endpoint(ProviderConfig config, String path) {
    final baseUri = UrlSecurity.validateAndNormalizeBaseUrl(config.baseUrl);
    final base = baseUri.toString().replaceAll(RegExp(r'/+$'), '');
    return '$base$path';
  }

  @override
  Future<List<DiscoveredModel>> fetchModels(ProviderConfig config) async {
    final url = _endpoint(config, '/models?pageSize=100');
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

      final rawList = (data['models'] as List?) ?? const [];
      final models = <DiscoveredModel>[];
      for (final item in rawList) {
        if (item is! Map<String, dynamic>) continue;
        final methods =
            (item['supportedGenerationMethods'] as List?)?.cast<String>() ??
                const [];
        if (methods.isNotEmpty && !methods.contains('generateContent')) {
          continue;
        }

        final fullName = (item['name'] as String?) ?? '';
        if (fullName.isEmpty) continue;
        final cleanId = fullName.startsWith('models/')
            ? fullName.substring('models/'.length)
            : fullName;
        final display = (item['displayName'] as String?)?.trim();
        final inputLimit = (item['inputTokenLimit'] as num?)?.toInt();
        final pricing = _knownPricing(cleanId);

        models.add(
          DiscoveredModel(
            modelId: cleanId,
            displayName:
                (display != null && display.isNotEmpty) ? display : cleanId,
            supportsVision: true,
            supportsReasoning: ModelCapabilityHeuristics.inferReasoning(cleanId),
            contextLength: inputLimit,
            inputPricePer1M: pricing.$1,
            outputPricePer1M: pricing.$2,
          ),
        );
      }

      models.sort((a, b) => a.displayName.compareTo(b.displayName));
      return models;
    } on AppFailure {
      rethrow;
    } on DioException catch (e) {
      throw _mapDioError(e, config.baseUrl);
    }
  }

  (double?, double?) _knownPricing(String modelId) {
    final id = modelId.toLowerCase();
    if (id.contains('flash-lite')) return (0.075, 0.30);
    if (id.contains('flash')) return (0.15, 0.60);
    if (id.contains('pro')) return (1.25, 10.0);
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
            'Connected to Gemini (${sw.elapsedMilliseconds}ms) • ${models.length} models',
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
    final cleanModel = request.modelId.startsWith('models/')
        ? request.modelId.substring('models/'.length)
        : request.modelId;

    final String url;
    try {
      url = _endpoint(config, '/models/$cleanModel:streamGenerateContent?alt=sse');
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
          message: 'Empty response stream from Gemini.',
        ),
      );
      return;
    }

    int lastPrompt = 0;
    int lastCompletion = 0;
    int? lastThoughts;
    String? finishReason;

    try {
      await for (final frame in parseSseByteStream(body.stream)) {
        if (cancelToken.isCancelled) {
          finishReason = 'stopped';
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

        if (decoded['error'] != null) {
          final err = decoded['error'];
          final msg = err is Map
              ? (err['message']?.toString() ?? err.toString())
              : err.toString();
          yield ErrorEvent(
            AppFailure(type: FailureType.serverError, message: msg),
          );
          return;
        }

        final candidates = decoded['candidates'];
        if (candidates is List && candidates.isNotEmpty) {
          final cand = candidates.first;
          if (cand is Map<String, dynamic>) {
            if (cand['finishReason'] is String) {
              finishReason = cand['finishReason'] as String;
            }
            final content = cand['content'];
            if (content is Map<String, dynamic>) {
              final parts = content['parts'];
              if (parts is List) {
                for (final part in parts) {
                  if (part is! Map<String, dynamic>) continue;
                  final text = part['text'] as String?;
                  if (text == null || text.isEmpty) continue;
                  final isThought = part['thought'] == true;
                  if (isThought) {
                    yield ReasoningDeltaEvent(text);
                  } else {
                    yield ContentDeltaEvent(text);
                  }
                }
              }
            }
          }
        }

        final usage = decoded['usageMetadata'];
        if (usage is Map<String, dynamic>) {
          lastPrompt = (usage['promptTokenCount'] as num?)?.toInt() ?? lastPrompt;
          lastCompletion =
              (usage['candidatesTokenCount'] as num?)?.toInt() ?? lastCompletion;
          final thoughts = (usage['thoughtsTokenCount'] as num?)?.toInt();
          if (thoughts != null) lastThoughts = thoughts;
        }
      }

      if (lastPrompt > 0 || lastCompletion > 0) {
        yield UsageEvent(
          promptTokens: lastPrompt,
          completionTokens: lastCompletion,
          reasoningTokens: lastThoughts,
        );
      }
      yield CompletedEvent(finishReason: finishReason ?? 'STOP');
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
          message: 'Gemini stream interrupted: $e',
        ),
      );
    }
  }

  Map<String, dynamic> _buildPayload(LlmChatRequest request) {
    final contents = <Map<String, dynamic>>[];

    for (final msg in request.messages) {
      if (msg.role == 'system') continue;
      final role = msg.role == 'assistant' ? 'model' : 'user';
      final parts = <Map<String, dynamic>>[];

      final text = msg.buildTextWithFiles();
      if (text.isNotEmpty) {
        parts.add({'text': text});
      }
      for (final img in msg.imageAttachments) {
        parts.add({
          'inlineData': {
            'mimeType': img.mimeType,
            'data': img.base64Data,
          },
        });
      }

      if (parts.isNotEmpty) {
        contents.add({'role': role, 'parts': parts});
      }
    }

    final p = request.parameters;
    final genConfig = <String, dynamic>{};
    if (p.temperature != null) genConfig['temperature'] = p.temperature;
    if (p.topP != null) genConfig['topP'] = p.topP;
    if (p.maxTokens != null && p.maxTokens! > 0) {
      genConfig['maxOutputTokens'] = p.maxTokens;
    }

    if (request.supportsReasoning && p.reasoningEffort != 'off') {
      final budget = switch (p.reasoningEffort) {
        'low' => 1024,
        'high' => 8192,
        _ => 4096,
      };
      genConfig['thinkingConfig'] = {
        'includeThoughts': true,
        'thinkingBudget': budget,
      };
    }

    final body = <String, dynamic>{
      'contents': contents,
      if (genConfig.isNotEmpty) 'generationConfig': genConfig,
    };

    final sys = request.systemPrompt?.trim();
    if (sys != null && sys.isNotEmpty) {
      body['systemInstruction'] = {
        'parts': [
          {'text': sys},
        ],
      };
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
        message: 'Timed out waiting for Gemini API.',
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
