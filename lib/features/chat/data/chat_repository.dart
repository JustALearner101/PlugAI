import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:uuid/uuid.dart';

class DraftAttachment {
  const DraftAttachment({
    required this.id,
    required this.type, // 'image' | 'text_file'
    required this.fileName,
    required this.mimeType,
    this.localPath,
    this.textContent,
    required this.sizeBytes,
  });

  final String id;
  final String type;
  final String fileName;
  final String mimeType;
  final String? localPath;
  final String? textContent;
  final int sizeBytes;
}

class ChatRepository {
  ChatRepository(this._db);

  final db.AppDatabase _db;
  static const _uuid = Uuid();

  Future<db.Conversation> createConversation({
    required String title,
    String? personaId,
    String? activeModelRef,
    String? systemPromptOverride,
    ModelParameters? paramsOverride,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.into(_db.conversations).insert(
          db.ConversationsCompanion.insert(
            id: id,
            title: title,
            personaId: Value(personaId),
            activeModelRef: Value(activeModelRef),
            systemPromptOverride: Value(systemPromptOverride),
            paramsOverrideJson: Value(paramsOverride?.toJsonString()),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await _db.getConversation(id))!;
  }

  Future<void> updateConversation(
    String id, {
    String? title,
    String? Function()? personaId,
    String? Function()? activeModelRef,
    String? Function()? systemPromptOverride,
    String? Function()? paramsOverrideJson,
    String? Function()? currentLeafMessageId,
    bool? isPinned,
    bool? isArchived,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.conversations)..where((t) => t.id.equals(id))).write(
      db.ConversationsCompanion(
        title: title != null ? Value(title) : const Value.absent(),
        personaId: personaId != null ? Value(personaId()) : const Value.absent(),
        activeModelRef: activeModelRef != null
            ? Value(activeModelRef())
            : const Value.absent(),
        systemPromptOverride: systemPromptOverride != null
            ? Value(systemPromptOverride())
            : const Value.absent(),
        paramsOverrideJson: paramsOverrideJson != null
            ? Value(paramsOverrideJson())
            : const Value.absent(),
        currentLeafMessageId: currentLeafMessageId != null
            ? Value(currentLeafMessageId())
            : const Value.absent(),
        isPinned: isPinned != null ? Value(isPinned) : const Value.absent(),
        isArchived:
            isArchived != null ? Value(isArchived) : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteConversation(String id) async {
    await (_db.delete(_db.conversations)..where((t) => t.id.equals(id))).go();
  }

  Future<db.Message> insertMessage({
    String? id,
    required String conversationId,
    required String? parentId,
    required int siblingIndex,
    required String role,
    required String content,
    String? reasoningContent,
    String? modelIdUsed,
    String? providerNameUsed,
    String status = 'completed',
    List<DraftAttachment> draftAttachments = const [],
  }) async {
    final msgId = id ?? _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.into(_db.messages).insert(
          db.MessagesCompanion.insert(
            id: msgId,
            conversationId: conversationId,
            parentId: Value(parentId),
            siblingIndex: Value(siblingIndex),
            role: role,
            content: content,
            reasoningContent: Value(reasoningContent),
            modelIdUsed: Value(modelIdUsed),
            providerNameUsed: Value(providerNameUsed),
            status: Value(status),
            createdAt: now,
          ),
        );

    for (final att in draftAttachments) {
      await _db.into(_db.attachments).insert(
            db.AttachmentsCompanion.insert(
              id: att.id,
              messageId: msgId,
              type: att.type,
              fileName: att.fileName,
              mimeType: att.mimeType,
              localPath: Value(att.localPath),
              textContent: Value(att.textContent),
              sizeBytes: Value(att.sizeBytes),
            ),
          );
    }

    await updateConversation(
      conversationId,
      currentLeafMessageId: () => msgId,
    );

    return (await (_db.select(_db.messages)..where((t) => t.id.equals(msgId)))
        .getSingle());
  }

  Future<void> finalizeAssistantMessage({
    required String messageId,
    required String content,
    String? reasoningContent,
    int? reasoningDurationMs,
    int? promptTokens,
    int? completionTokens,
    int? reasoningTokens,
    double? estimatedCostUsd,
    int? ttftMs,
    double? tokensPerSecond,
    bool isEstimatedUsage = false,
    String? citationsJson,
    required String status,
  }) async {
    await (_db.update(_db.messages)..where((t) => t.id.equals(messageId)))
        .write(
      db.MessagesCompanion(
        content: Value(content),
        reasoningContent: Value(reasoningContent),
        reasoningDurationMs: Value(reasoningDurationMs),
        promptTokens: Value(promptTokens),
        completionTokens: Value(completionTokens),
        reasoningTokens: Value(reasoningTokens),
        estimatedCostUsd: Value(estimatedCostUsd),
        ttftMs: Value(ttftMs),
        tokensPerSecond: Value(tokensPerSecond),
        isEstimatedUsage: Value(isEstimatedUsage),
        citationsJson: Value(citationsJson),
        status: Value(status),
      ),
    );
  }

  Future<void> recordUsageLog({
    required String conversationId,
    required String providerId,
    required String providerName,
    required String modelId,
    required int promptTokens,
    required int completionTokens,
    required int reasoningTokens,
    required double estimatedCostUsd,
  }) async {
    await _db.into(_db.usageLogs).insert(
          db.UsageLogsCompanion.insert(
            id: _uuid.v4(),
            conversationId: Value(conversationId),
            providerId: providerId,
            providerName: providerName,
            modelId: modelId,
            promptTokens: Value(promptTokens),
            completionTokens: Value(completionTokens),
            reasoningTokens: Value(reasoningTokens),
            estimatedCostUsd: Value(estimatedCostUsd),
            timestamp: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> deleteMessageSubtree(
    String conversationId,
    String messageId,
  ) async {
    final all = await _db.getMessagesForConversation(conversationId);
    final childrenMap = <String?, List<db.Message>>{};
    db.Message? target;
    for (final m in all) {
      if (m.id == messageId) target = m;
      childrenMap.putIfAbsent(m.parentId, () => []).add(m);
    }
    if (target == null) return;

    final toDelete = <String>{};
    void collect(String id) {
      if (!toDelete.add(id)) return;
      for (final child in childrenMap[id] ?? const <db.Message>[]) {
        collect(child.id);
      }
    }

    collect(messageId);

    await (_db.delete(_db.messages)..where((t) => t.id.isIn(toDelete))).go();

    // Update currentLeafMessageId to parent or another sibling if available
    final remaining = all.where((m) => !toDelete.contains(m.id)).toList();
    String? newLeaf;
    if (remaining.isNotEmpty) {
      final siblings = remaining
          .where((m) => m.parentId == target!.parentId)
          .toList();
      if (siblings.isNotEmpty) {
        newLeaf = siblings.last.id;
      } else if (target.parentId != null) {
        newLeaf = target.parentId;
      } else {
        newLeaf = remaining.last.id;
      }
    }
    await updateConversation(
      conversationId,
      currentLeafMessageId: () => newLeaf,
    );
  }

  Future<String> persistImageBytes(List<int> bytes, String extension) async {
    final dir = await getApplicationDocumentsDirectory();
    final attDir = Directory(p.join(dir.path, 'plugai_attachments'));
    if (!await attDir.exists()) {
      await attDir.create(recursive: true);
    }
    final filePath = p.join(attDir.path, '${_uuid.v4()}.$extension');
    await File(filePath).writeAsBytes(bytes, flush: true);
    return filePath;
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(ref.watch(appDatabaseProvider));
});

final conversationsStreamProvider = StreamProvider<List<db.Conversation>>((ref) {
  return ref.watch(appDatabaseProvider).watchConversations(archived: false);
});

final archivedConversationsStreamProvider =
    StreamProvider<List<db.Conversation>>((ref) {
  return ref.watch(appDatabaseProvider).watchConversations(archived: true);
});
