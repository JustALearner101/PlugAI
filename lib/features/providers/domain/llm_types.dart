import 'package:dio/dio.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/settings/app_settings.dart';

class ProviderConfig {
  const ProviderConfig({
    required this.id,
    required this.name,
    required this.adapterType,
    required this.baseUrl,
    this.apiKey,
    this.customHeaders = const {},
  });

  final String id;
  final String name;
  final ProviderAdapterType adapterType;
  final String baseUrl;
  final String? apiKey;
  final Map<String, String> customHeaders;
}

class DiscoveredModel {
  const DiscoveredModel({
    required this.modelId,
    required this.displayName,
    this.supportsVision = false,
    this.supportsReasoning = false,
    this.contextLength,
    this.inputPricePer1M,
    this.outputPricePer1M,
  });

  final String modelId;
  final String displayName;
  final bool supportsVision;
  final bool supportsReasoning;
  final int? contextLength;
  final double? inputPricePer1M;
  final double? outputPricePer1M;
}

class ConnectionTestResult {
  const ConnectionTestResult({
    required this.isSuccess,
    required this.latencyMs,
    this.models = const [],
    this.message,
    this.failure,
  });

  final bool isSuccess;
  final int latencyMs;
  final List<DiscoveredModel> models;
  final String? message;
  final AppFailure? failure;
}

enum LlmAttachmentType { image, textFile }

class LlmMessageAttachment {
  const LlmMessageAttachment({
    required this.type,
    required this.fileName,
    required this.mimeType,
    this.base64Data,
    this.textContent,
  });

  final LlmAttachmentType type;
  final String fileName;
  final String mimeType;
  final String? base64Data;
  final String? textContent;
}

class LlmChatMessage {
  const LlmChatMessage({
    required this.role,
    required this.content,
    this.attachments = const [],
  });

  final String role; // 'user' | 'assistant' | 'system'
  final String content;
  final List<LlmMessageAttachment> attachments;

  /// Builds text content with any attached text/code files wrapped cleanly.
  String buildTextWithFiles() {
    final textFiles = attachments
        .where(
          (a) =>
              a.type == LlmAttachmentType.textFile &&
              a.textContent != null &&
              a.textContent!.isNotEmpty,
        )
        .toList();
    if (textFiles.isEmpty) return content;

    final buf = StringBuffer();
    for (final file in textFiles) {
      buf.writeln('<file name="${file.fileName}">');
      buf.writeln(file.textContent);
      buf.writeln('</file>\n');
    }
    if (content.isNotEmpty) {
      buf.write(content);
    }
    return buf.toString();
  }

  List<LlmMessageAttachment> get imageAttachments => attachments
      .where(
        (a) =>
            a.type == LlmAttachmentType.image &&
            a.base64Data != null &&
            a.base64Data!.isNotEmpty,
      )
      .toList();
}

class LlmChatRequest {
  const LlmChatRequest({
    required this.modelId,
    required this.messages,
    this.systemPrompt,
    this.parameters = const ModelParameters(),
    this.supportsReasoning = false,
  });

  final String modelId;
  final List<LlmChatMessage> messages;
  final String? systemPrompt;
  final ModelParameters parameters;
  final bool supportsReasoning;
}

sealed class LlmStreamEvent {
  const LlmStreamEvent();
}

final class ReasoningDeltaEvent extends LlmStreamEvent {
  const ReasoningDeltaEvent(this.text);
  final String text;
}

final class ContentDeltaEvent extends LlmStreamEvent {
  const ContentDeltaEvent(this.text);
  final String text;
}

final class UsageEvent extends LlmStreamEvent {
  const UsageEvent({
    required this.promptTokens,
    required this.completionTokens,
    this.reasoningTokens,
  });

  final int promptTokens;
  final int completionTokens;
  final int? reasoningTokens;
}

final class CompletedEvent extends LlmStreamEvent {
  const CompletedEvent({this.finishReason});
  final String? finishReason;
}

final class ErrorEvent extends LlmStreamEvent {
  const ErrorEvent(this.failure);
  final AppFailure failure;
}

abstract interface class LlmProviderAdapter {
  Future<List<DiscoveredModel>> fetchModels(ProviderConfig config);

  Future<ConnectionTestResult> testConnection(ProviderConfig config);

  Stream<LlmStreamEvent> streamChat(
    ProviderConfig config,
    LlmChatRequest request, {
    required CancelToken cancelToken,
  });
}

/// Shared capability heuristics when provider metadata omits explicit flags.
class ModelCapabilityHeuristics {
  ModelCapabilityHeuristics._();

  static bool inferVision(String modelId, {String? modality}) {
    if (modality != null && modality.toLowerCase().contains('image')) {
      return true;
    }
    final id = modelId.toLowerCase();
    return id.contains('vision') ||
        id.contains('-vl') ||
        id.contains('4o') ||
        id.contains('gpt-4.1') ||
        id.contains('gpt-5') ||
        id.contains('claude-3') ||
        id.contains('claude-4') ||
        id.contains('claude-sonnet') ||
        id.contains('claude-opus') ||
        id.contains('claude-haiku') ||
        id.contains('gemini') ||
        id.contains('llava') ||
        id.contains('pixtral') ||
        id.contains('qwen2.5-vl') ||
        id.contains('qwen-vl') ||
        id.contains('llama-3.2-11b') ||
        id.contains('llama-3.2-90b') ||
        id.contains('llama-4') ||
        id.contains('grok-2-vision') ||
        id.contains('grok-3') ||
        id.contains('grok-4');
  }

  static bool inferReasoning(String modelId) {
    final id = modelId.toLowerCase();
    return id.contains('deepseek-r1') ||
        id.contains('deepseek-reasoner') ||
        id.contains('qwq') ||
        id.contains('qwen3') ||
        id.contains('thinking') ||
        id.contains('reason') ||
        RegExp(r'(^|/)o[134](-|$)').hasMatch(id) ||
        id.contains('gpt-5') ||
        id.contains('claude-3-7') ||
        id.contains('claude-3.7') ||
        id.contains('claude-4') ||
        id.contains('claude-sonnet-4') ||
        id.contains('claude-opus-4') ||
        id.contains('gemini-2.5') ||
        id.contains('gemini-3') ||
        id.contains('gemini-4') ||
        id.contains('grok-3-mini') ||
        id.contains('grok-4');
  }
}
