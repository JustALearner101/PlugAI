import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:plugai/features/chat/domain/chat_tree.dart';

enum ImportMode { merge, replace }

class ImportSummary {
  const ImportSummary({
    required this.providersImported,
    required this.modelsImported,
    required this.personasImported,
    required this.conversationsImported,
    required this.messagesImported,
  });

  final int providersImported;
  final int modelsImported;
  final int personasImported;
  final int conversationsImported;
  final int messagesImported;
}

class BackupService {
  BackupService(this._db);

  static const int schemaVersion = 1;
  final db.AppDatabase _db;

  /// Exports all conversations (with full branching tree), personas, provider
  /// metadata, models, and app settings to JSON.
  /// API keys are strictly excluded for security.
  Future<String> exportFullJson(AppSettings settings) async {
    final providers = await _db.getAllProviders();
    final models = await _db.select(_db.models).get();
    final personas = await _db.select(_db.personas).get();
    final conversations = await _db.select(_db.conversations).get();
    final messages = await _db.select(_db.messages).get();
    final memories = await _db.select(_db.memories).get();
    final attachments = await _db.select(_db.attachments).get();

    final payload = {
      'app': 'PlugAI',
      'backup_schema_version': 2,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'includes_api_keys': false,
      'settings': settings.toJson(),
      'providers': providers
          .map(
            (p) => {
              'id': p.id,
              'name': p.name,
              'adapterType': p.adapterType,
              'baseUrl': p.baseUrl,
              'customHeadersJson': p.customHeadersJson,
              'isEnabled': p.isEnabled,
              'createdAt': p.createdAt,
            },
          )
          .toList(),
      'models': models
          .map(
            (m) => {
              'id': m.id,
              'providerId': m.providerId,
              'modelId': m.modelId,
              'displayName': m.displayName,
              'supportsVision': m.supportsVision,
              'supportsReasoning': m.supportsReasoning,
              'contextLength': m.contextLength,
              'inputPricePer1M': m.inputPricePer1M,
              'outputPricePer1M': m.outputPricePer1M,
              'isFavorite': m.isFavorite,
              'isManual': m.isManual,
            },
          )
          .toList(),
      'personas': personas
          .map(
            (p) => {
              'id': p.id,
              'name': p.name,
              'description': p.description,
              'icon': p.icon,
              'systemPrompt': p.systemPrompt,
              'defaultModelRef': p.defaultModelRef,
              'paramsJson': p.paramsJson,
              'isBuiltIn': p.isBuiltIn,
              'createdAt': p.createdAt,
            },
          )
          .toList(),
      'memories': memories
          .map(
            (m) => {
              'id': m.id,
              'content': m.content,
              'category': m.category,
              'isEnabled': m.isEnabled,
              'source': m.source,
              'createdAt': m.createdAt,
              'updatedAt': m.updatedAt,
            },
          )
          .toList(),
      'conversations': conversations
          .map(
            (c) => {
              'id': c.id,
              'title': c.title,
              'personaId': c.personaId,
              'activeModelRef': c.activeModelRef,
              'systemPromptOverride': c.systemPromptOverride,
              'paramsOverrideJson': c.paramsOverrideJson,
              'currentLeafMessageId': c.currentLeafMessageId,
              'isPinned': c.isPinned,
              'isArchived': c.isArchived,
              'createdAt': c.createdAt,
              'updatedAt': c.updatedAt,
            },
          )
          .toList(),
      'messages': messages
          .map(
            (m) => {
              'id': m.id,
              'conversationId': m.conversationId,
              'parentId': m.parentId,
              'siblingIndex': m.siblingIndex,
              'role': m.role,
              'content': m.content,
              'reasoningContent': m.reasoningContent,
              'reasoningDurationMs': m.reasoningDurationMs,
              'modelIdUsed': m.modelIdUsed,
              'providerNameUsed': m.providerNameUsed,
              'promptTokens': m.promptTokens,
              'completionTokens': m.completionTokens,
              'reasoningTokens': m.reasoningTokens,
              'estimatedCostUsd': m.estimatedCostUsd,
              'ttftMs': m.ttftMs,
              'tokensPerSecond': m.tokensPerSecond,
              'isEstimatedUsage': m.isEstimatedUsage,
              'citationsJson': m.citationsJson,
              'status': m.status,
              'createdAt': m.createdAt,
            },
          )
          .toList(),
      'attachments': attachments
          .where((a) => a.type == 'text_file')
          .map(
            (a) => {
              'id': a.id,
              'messageId': a.messageId,
              'type': a.type,
              'fileName': a.fileName,
              'mimeType': a.mimeType,
              'textContent': a.textContent,
              'sizeBytes': a.sizeBytes,
            },
          )
          .toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<(ImportSummary, AppSettings?)> importFullJson(
    String rawJson, {
    required ImportMode mode,
  }) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic> || decoded['app'] != 'PlugAI') {
      throw const FormatException('Not a valid PlugAI JSON backup file.');
    }

    final providersList = (decoded['providers'] as List?) ?? const [];
    final modelsList = (decoded['models'] as List?) ?? const [];
    final personasList = (decoded['personas'] as List?) ?? const [];
    final memoriesList = (decoded['memories'] as List?) ?? const [];
    final conversationsList = (decoded['conversations'] as List?) ?? const [];
    final messagesList = (decoded['messages'] as List?) ?? const [];
    final attachmentsList = (decoded['attachments'] as List?) ?? const [];

    final insertMode = mode == ImportMode.replace
        ? InsertMode.insertOrReplace
        : InsertMode.insertOrIgnore;

    await _db.transaction(() async {
      if (mode == ImportMode.replace) {
        await _db.delete(_db.attachments).go();
        await _db.delete(_db.messages).go();
        await _db.delete(_db.conversations).go();
        await _db.delete(_db.memories).go();
        await _db.delete(_db.personas).go();
        await _db.delete(_db.models).go();
        await _db.delete(_db.providers).go();
      }

      for (final item in providersList.whereType<Map<String, dynamic>>()) {
        final id = item['id'] as String;
        await _db.into(_db.providers).insert(
              db.ProvidersCompanion(
                id: Value(id),
                name: Value(item['name'] as String),
                adapterType: Value(item['adapterType'] as String),
                baseUrl: Value(item['baseUrl'] as String),
                customHeadersJson:
                    Value((item['customHeadersJson'] as String?) ?? '{}'),
                apiKeyRef: Value(id),
                isEnabled: Value((item['isEnabled'] as bool?) ?? true),
                createdAt: Value(
                  (item['createdAt'] as num?)?.toInt() ??
                      DateTime.now().millisecondsSinceEpoch,
                ),
              ),
              mode: insertMode,
            );
      }

      for (final item in modelsList.whereType<Map<String, dynamic>>()) {
        await _db.into(_db.models).insert(
              db.ModelsCompanion(
                id: Value(item['id'] as String),
                providerId: Value(item['providerId'] as String),
                modelId: Value(item['modelId'] as String),
                displayName: Value(item['displayName'] as String),
                supportsVision: Value((item['supportsVision'] as bool?) ?? false),
                supportsReasoning:
                    Value((item['supportsReasoning'] as bool?) ?? false),
                contextLength: Value((item['contextLength'] as num?)?.toInt()),
                inputPricePer1M:
                    Value((item['inputPricePer1M'] as num?)?.toDouble()),
                outputPricePer1M:
                    Value((item['outputPricePer1M'] as num?)?.toDouble()),
                isFavorite: Value((item['isFavorite'] as bool?) ?? false),
                isManual: Value((item['isManual'] as bool?) ?? false),
              ),
              mode: insertMode,
            );
      }

      for (final item in personasList.whereType<Map<String, dynamic>>()) {
        await _db.into(_db.personas).insert(
              db.PersonasCompanion(
                id: Value(item['id'] as String),
                name: Value(item['name'] as String),
                description: Value((item['description'] as String?) ?? ''),
                icon: Value((item['icon'] as String?) ?? 'spark'),
                systemPrompt: Value(item['systemPrompt'] as String),
                defaultModelRef: Value(item['defaultModelRef'] as String?),
                paramsJson: Value((item['paramsJson'] as String?) ?? '{}'),
                isBuiltIn: Value((item['isBuiltIn'] as bool?) ?? false),
                createdAt: Value(
                  (item['createdAt'] as num?)?.toInt() ??
                      DateTime.now().millisecondsSinceEpoch,
                ),
              ),
              mode: insertMode,
            );
      }

      for (final item in memoriesList.whereType<Map<String, dynamic>>()) {
        final now = DateTime.now().millisecondsSinceEpoch;
        await _db.into(_db.memories).insert(
              db.MemoriesCompanion(
                id: Value(item['id'] as String),
                content: Value(item['content'] as String),
                category: Value((item['category'] as String?) ?? 'general'),
                isEnabled: Value((item['isEnabled'] as bool?) ?? true),
                source: Value((item['source'] as String?) ?? 'manual'),
                createdAt: Value((item['createdAt'] as num?)?.toInt() ?? now),
                updatedAt: Value((item['updatedAt'] as num?)?.toInt() ?? now),
              ),
              mode: insertMode,
            );
      }

      for (final item in conversationsList.whereType<Map<String, dynamic>>()) {
        await _db.into(_db.conversations).insert(
              db.ConversationsCompanion(
                id: Value(item['id'] as String),
                title: Value(item['title'] as String),
                personaId: Value(item['personaId'] as String?),
                activeModelRef: Value(item['activeModelRef'] as String?),
                systemPromptOverride:
                    Value(item['systemPromptOverride'] as String?),
                paramsOverrideJson:
                    Value(item['paramsOverrideJson'] as String?),
                currentLeafMessageId:
                    Value(item['currentLeafMessageId'] as String?),
                isPinned: Value((item['isPinned'] as bool?) ?? false),
                isArchived: Value((item['isArchived'] as bool?) ?? false),
                createdAt: Value((item['createdAt'] as num).toInt()),
                updatedAt: Value((item['updatedAt'] as num).toInt()),
              ),
              mode: insertMode,
            );
      }

      for (final item in messagesList.whereType<Map<String, dynamic>>()) {
        await _db.into(_db.messages).insert(
              db.MessagesCompanion(
                id: Value(item['id'] as String),
                conversationId: Value(item['conversationId'] as String),
                parentId: Value(item['parentId'] as String?),
                siblingIndex: Value((item['siblingIndex'] as num?)?.toInt() ?? 0),
                role: Value(item['role'] as String),
                content: Value(item['content'] as String),
                reasoningContent: Value(item['reasoningContent'] as String?),
                reasoningDurationMs:
                    Value((item['reasoningDurationMs'] as num?)?.toInt()),
                modelIdUsed: Value(item['modelIdUsed'] as String?),
                providerNameUsed: Value(item['providerNameUsed'] as String?),
                promptTokens: Value((item['promptTokens'] as num?)?.toInt()),
                completionTokens:
                    Value((item['completionTokens'] as num?)?.toInt()),
                reasoningTokens:
                    Value((item['reasoningTokens'] as num?)?.toInt()),
                estimatedCostUsd:
                    Value((item['estimatedCostUsd'] as num?)?.toDouble()),
                ttftMs: Value((item['ttftMs'] as num?)?.toInt()),
                tokensPerSecond:
                    Value((item['tokensPerSecond'] as num?)?.toDouble()),
                isEstimatedUsage:
                    Value((item['isEstimatedUsage'] as bool?) ?? false),
                citationsJson: Value(item['citationsJson'] as String?),
                status: Value((item['status'] as String?) ?? 'completed'),
                createdAt: Value((item['createdAt'] as num).toInt()),
              ),
              mode: insertMode,
            );
      }

      for (final item in attachmentsList.whereType<Map<String, dynamic>>()) {
        await _db.into(_db.attachments).insert(
              db.AttachmentsCompanion(
                id: Value(item['id'] as String),
                messageId: Value(item['messageId'] as String),
                type: Value(item['type'] as String),
                fileName: Value(item['fileName'] as String),
                mimeType: Value(item['mimeType'] as String),
                textContent: Value(item['textContent'] as String?),
                sizeBytes: Value((item['sizeBytes'] as num?)?.toInt() ?? 0),
              ),
              mode: insertMode,
            );
      }
    });

    AppSettings? importedSettings;
    if (decoded['settings'] is Map<String, dynamic>) {
      importedSettings =
          AppSettings.fromJson(decoded['settings'] as Map<String, dynamic>);
    }

    return (
      ImportSummary(
        providersImported: providersList.length,
        modelsImported: modelsList.length,
        personasImported: personasList.length,
        conversationsImported: conversationsList.length,
        messagesImported: messagesList.length,
      ),
      importedSettings,
    );
  }

  /// Exports the active branch of a single conversation to clean Markdown.
  Future<String> exportConversationToMarkdown(String conversationId) async {
    final conv = await _db.getConversation(conversationId);
    if (conv == null) return '';

    final allMessages = await _db.getMessagesForConversation(conversationId);
    final attMap = <String, List<db.Attachment>>{};
    for (final m in allMessages) {
      attMap[m.id] = await _db.getAttachmentsForMessage(m.id);
    }

    final path = ChatTree.resolveActivePath(
      allMessages: allMessages,
      attachmentsByMessage: attMap,
      currentLeafId: conv.currentLeafMessageId,
    );

    final buf = StringBuffer();
    buf.writeln('# ${conv.title}');
    buf.writeln();
    buf.writeln(
      '_Exported from PlugAI on ${DateTime.now().toIso8601String().split('T').first}_',
    );
    buf.writeln();
    buf.writeln('---');
    buf.writeln();

    for (final item in path) {
      final m = item.message;
      if (m.role == 'user') {
        buf.writeln('## User');
      } else {
        final modelLabel =
            m.modelIdUsed != null ? ' (`${m.modelIdUsed}`)' : '';
        buf.writeln('## Assistant$modelLabel');
      }
      buf.writeln();

      if (item.attachments.isNotEmpty) {
        for (final att in item.attachments) {
          buf.writeln('> Attachment: `${att.fileName}` (${att.type})');
        }
        buf.writeln();
      }

      if (m.reasoningContent != null && m.reasoningContent!.trim().isNotEmpty) {
        buf.writeln('<details>');
        buf.writeln('<summary>Reasoning</summary>');
        buf.writeln();
        buf.writeln(m.reasoningContent!.trim());
        buf.writeln();
        buf.writeln('</details>');
        buf.writeln();
      }

      buf.writeln(m.content);
      buf.writeln();
      buf.writeln('---');
      buf.writeln();
    }

    return buf.toString();
  }
}

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(appDatabaseProvider));
});
