import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/utils/token_estimator.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:plugai/features/chat/data/chat_repository.dart';
import 'package:plugai/features/chat/domain/chat_tree.dart';
import 'package:plugai/features/memory/data/memory_repository.dart';
import 'package:plugai/features/providers/data/provider_repository.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';
import 'package:plugai/features/search/data/web_search_service.dart';
import 'package:uuid/uuid.dart';

class StreamingBubbleState {
  const StreamingBubbleState({
    required this.conversationId,
    required this.messageId,
    required this.content,
    required this.reasoningContent,
    required this.isThinking,
    required this.reasoningDurationMs,
    required this.modelId,
    required this.providerName,
    this.isSearchingWeb = false,
    this.citations = const [],
    this.error,
  });

  final String conversationId;
  final String messageId;
  final String content;
  final String reasoningContent;
  final bool isThinking;
  final int reasoningDurationMs;
  final String modelId;
  final String providerName;
  final bool isSearchingWeb;
  final List<WebSearchResult> citations;
  final AppFailure? error;

  StreamingBubbleState copyWith({
    String? content,
    String? reasoningContent,
    bool? isThinking,
    int? reasoningDurationMs,
    bool? isSearchingWeb,
    List<WebSearchResult>? citations,
    AppFailure? Function()? error,
  }) {
    return StreamingBubbleState(
      conversationId: conversationId,
      messageId: messageId,
      content: content ?? this.content,
      reasoningContent: reasoningContent ?? this.reasoningContent,
      isThinking: isThinking ?? this.isThinking,
      reasoningDurationMs: reasoningDurationMs ?? this.reasoningDurationMs,
      modelId: modelId,
      providerName: providerName,
      isSearchingWeb: isSearchingWeb ?? this.isSearchingWeb,
      citations: citations ?? this.citations,
      error: error != null ? error() : this.error,
    );
  }
}

class ActiveConversationNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? conversationId) {
    state = conversationId;
  }
}

final activeConversationIdProvider =
    NotifierProvider<ActiveConversationNotifier, String?>(
  ActiveConversationNotifier.new,
);

/// Selected model for new chats before a conversation row exists.
class DraftModelRefNotifier extends Notifier<String?> {
  @override
  String? build() => ref.watch(appSettingsProvider).defaultModelRef;

  void setModel(String? modelRef) => state = modelRef;
}

final draftModelRefProvider =
    NotifierProvider<DraftModelRefNotifier, String?>(DraftModelRefNotifier.new);

class DraftPersonaIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setPersona(String? personaId) => state = personaId;
}

final draftPersonaIdProvider =
    NotifierProvider<DraftPersonaIdNotifier, String?>(
  DraftPersonaIdNotifier.new,
);

/// Per-composer Web Search toggle.
class WebSearchToggleNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
  void set(bool value) => state = value;
}

final webSearchEnabledProvider =
    NotifierProvider<WebSearchToggleNotifier, bool>(
  WebSearchToggleNotifier.new,
);

/// Temporary (Incognito) Chat Mode: zero SQLite writes, no memory read/write.
class TemporaryChatModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final temporaryChatModeProvider =
    NotifierProvider<TemporaryChatModeNotifier, bool>(
  TemporaryChatModeNotifier.new,
);

class TemporaryMessagesNotifier extends Notifier<List<ChatThreadItem>> {
  @override
  List<ChatThreadItem> build() => const [];

  void setAll(List<ChatThreadItem> items) => state = items;
  void clear() => state = const [];
}

final temporaryMessagesProvider =
    NotifierProvider<TemporaryMessagesNotifier, List<ChatThreadItem>>(
  TemporaryMessagesNotifier.new,
);

/// Emits a counter whenever auto-extract saves a new memory so ChatScreen can show a toast.
class MemorySavedSignalNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void notifySaved(int count) {
    if (count > 0) state = state + count;
  }
}

final memorySavedSignalProvider =
    NotifierProvider<MemorySavedSignalNotifier, int>(
  MemorySavedSignalNotifier.new,
);

/// Isolated streaming state so only the single active assistant bubble rebuilds
/// at ~40ms throttle intervals (60/120fps scrolling guarantee).
class StreamingBubbleNotifier extends Notifier<StreamingBubbleState?> {
  @override
  StreamingBubbleState? build() => null;

  void set(StreamingBubbleState? value) => state = value;
}

final streamingBubbleProvider =
    NotifierProvider<StreamingBubbleNotifier, StreamingBubbleState?>(
  StreamingBubbleNotifier.new,
);

final activeConversationStreamProvider =
    StreamProvider<db.Conversation?>((ref) {
  final isTemp = ref.watch(temporaryChatModeProvider);
  if (isTemp) return Stream.value(null);
  final id = ref.watch(activeConversationIdProvider);
  if (id == null) return Stream.value(null);
  return ref.watch(appDatabaseProvider).watchConversation(id);
});

final activeMessagesStreamProvider = StreamProvider<List<db.Message>>((ref) {
  final isTemp = ref.watch(temporaryChatModeProvider);
  if (isTemp) return Stream.value(const []);
  final id = ref.watch(activeConversationIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(appDatabaseProvider).watchMessagesForConversation(id);
});

final activeAttachmentsStreamProvider =
    StreamProvider<List<db.Attachment>>((ref) {
  final isTemp = ref.watch(temporaryChatModeProvider);
  if (isTemp) return Stream.value(const []);
  final id = ref.watch(activeConversationIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(appDatabaseProvider).watchAttachmentsForConversation(id);
});

final activeThreadProvider = Provider<List<ChatThreadItem>>((ref) {
  final isTemp = ref.watch(temporaryChatModeProvider);
  if (isTemp) {
    return ref.watch(temporaryMessagesProvider);
  }

  final conv = ref.watch(activeConversationStreamProvider).value;
  final messages = ref.watch(activeMessagesStreamProvider).value ?? const [];
  final attachments =
      ref.watch(activeAttachmentsStreamProvider).value ?? const [];

  final attMap = <String, List<db.Attachment>>{};
  for (final att in attachments) {
    attMap.putIfAbsent(att.messageId, () => []).add(att);
  }

  return ChatTree.resolveActivePath(
    allMessages: messages,
    attachmentsByMessage: attMap,
    currentLeafId: conv?.currentLeafMessageId,
  );
});

final activeModelWithProviderProvider = Provider<ModelWithProvider?>((ref) {
  final all = ref.watch(modelsWithProviderProvider);
  if (all.isEmpty) return null;

  final conv = ref.watch(activeConversationStreamProvider).value;
  final targetRef = conv?.activeModelRef ?? ref.watch(draftModelRefProvider);

  if (targetRef != null) {
    for (final item in all) {
      if (item.model.id == targetRef) return item;
    }
  }
  return all.first;
});

class ChatController {
  ChatController(this._ref);

  final Ref _ref;
  CancelToken? _activeCancelToken;
  Timer? _flushTimer;
  static const _uuid = Uuid();

  bool get isStreaming => _ref.read(streamingBubbleProvider) != null;

  void stopGeneration() {
    _activeCancelToken?.cancel('Stopped by user');
  }

  Future<void> startNewChat({
    String? personaId,
    String? modelRef,
    bool temporary = false,
  }) async {
    stopGeneration();
    _ref.read(temporaryChatModeProvider.notifier).set(temporary);
    _ref.read(temporaryMessagesProvider.notifier).clear();
    _ref.read(activeConversationIdProvider.notifier).select(null);
    _ref.read(draftPersonaIdProvider.notifier).setPersona(personaId);
    if (modelRef != null) {
      _ref.read(draftModelRefProvider.notifier).setModel(modelRef);
    }
  }

  void toggleTemporaryMode() {
    final next = !_ref.read(temporaryChatModeProvider);
    startNewChat(temporary: next);
  }

  Future<void> switchModelForActiveChat(ModelWithProvider selected) async {
    final isTemp = _ref.read(temporaryChatModeProvider);
    final convId = _ref.read(activeConversationIdProvider);
    _ref.read(draftModelRefProvider.notifier).setModel(selected.model.id);
    await _ref.read(appSettingsProvider.notifier).update(
          (s) => s.copyWith(defaultModelRef: () => selected.model.id),
        );
    if (!isTemp && convId != null) {
      await _ref.read(chatRepositoryProvider).updateConversation(
            convId,
            activeModelRef: () => selected.model.id,
          );
    }
  }

  Future<void> applyPersonaToActiveChat(db.Persona? persona) async {
    final isTemp = _ref.read(temporaryChatModeProvider);
    final convId = _ref.read(activeConversationIdProvider);
    _ref.read(draftPersonaIdProvider.notifier).setPersona(persona?.id);
    if (persona?.defaultModelRef != null) {
      _ref
          .read(draftModelRefProvider.notifier)
          .setModel(persona!.defaultModelRef);
    }
    if (!isTemp && convId != null) {
      await _ref.read(chatRepositoryProvider).updateConversation(
            convId,
            personaId: () => persona?.id,
            activeModelRef: persona?.defaultModelRef != null
                ? () => persona!.defaultModelRef
                : null,
          );
    }
  }

  Future<void> switchBranch(String targetSiblingId) async {
    if (_ref.read(temporaryChatModeProvider)) return;
    final convId = _ref.read(activeConversationIdProvider);
    if (convId == null) return;
    final all =
        await _ref.read(appDatabaseProvider).getMessagesForConversation(convId);
    final leafId = ChatTree.resolveLeafForBranch(all, targetSiblingId);
    await _ref.read(chatRepositoryProvider).updateConversation(
          convId,
          currentLeafMessageId: () => leafId,
        );
  }

  Future<void> sendMessage({
    required String text,
    List<DraftAttachment> attachments = const [],
  }) async {
    if (isStreaming) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty) return;

    final selected = _ref.read(activeModelWithProviderProvider);
    if (selected == null) {
      throw const AppFailure(
        type: FailureType.badRequest,
        message: 'No model configured yet. Add an API provider in Settings first.',
      );
    }

    final settings = _ref.read(appSettingsProvider);
    if (settings.enableHaptics) {
      unawaited(HapticFeedback.lightImpact());
    }

    if (_ref.read(temporaryChatModeProvider)) {
      await _sendTemporaryMessage(
        text: trimmed,
        attachments: attachments,
        modelWithProvider: selected,
      );
      return;
    }

    final repo = _ref.read(chatRepositoryProvider);
    final database = _ref.read(appDatabaseProvider);

    var convId = _ref.read(activeConversationIdProvider);
    var isFirstTurn = false;
    String? parentId;

    if (convId == null) {
      isFirstTurn = true;
      final personaId = _ref.read(draftPersonaIdProvider);
      final initialTitle = _buildQuickTitle(trimmed, attachments);
      final conv = await repo.createConversation(
        title: initialTitle,
        personaId: personaId,
        activeModelRef: selected.model.id,
      );
      convId = conv.id;
      _ref.read(activeConversationIdProvider.notifier).select(convId);
    } else {
      final conv = await database.getConversation(convId);
      parentId = conv?.currentLeafMessageId;
      if (conv?.activeModelRef != selected.model.id) {
        await repo.updateConversation(
          convId,
          activeModelRef: () => selected.model.id,
        );
      }
    }

    final allMessages = await database.getMessagesForConversation(convId);
    final siblingIdx = ChatTree.nextSiblingIndex(allMessages, parentId);

    final userMsg = await repo.insertMessage(
      conversationId: convId,
      parentId: parentId,
      siblingIndex: siblingIdx,
      role: 'user',
      content: trimmed,
      draftAttachments: attachments,
    );

    await _generateAssistantReply(
      conversationId: convId,
      parentUserMessageId: userMsg.id,
      modelWithProvider: selected,
      shouldAutoTitle: isFirstTurn && settings.smartAutoTitle,
      latestUserPrompt: trimmed,
    );
  }

  Future<void> _sendTemporaryMessage({
    required String text,
    required List<DraftAttachment> attachments,
    required ModelWithProvider modelWithProvider,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final userMsgId = _uuid.v4();
    final assistantMsgId = _uuid.v4();
    const tempConvId = 'temporary_session';

    final userMsg = db.Message(
      id: userMsgId,
      conversationId: tempConvId,
      parentId: _ref.read(temporaryMessagesProvider).lastOrNull?.message.id,
      siblingIndex: 0,
      role: 'user',
      content: text,
      isEstimatedUsage: false,
      status: 'completed',
      createdAt: now,
    );
    final dbAtts = attachments
        .map(
          (a) => db.Attachment(
            id: a.id,
            messageId: userMsgId,
            type: a.type,
            fileName: a.fileName,
            mimeType: a.mimeType,
            localPath: a.localPath,
            textContent: a.textContent,
            sizeBytes: a.sizeBytes,
          ),
        )
        .toList();

    final placeholderAssistant = db.Message(
      id: assistantMsgId,
      conversationId: tempConvId,
      parentId: userMsgId,
      siblingIndex: 0,
      role: 'assistant',
      content: '',
      modelIdUsed: modelWithProvider.model.modelId,
      providerNameUsed: modelWithProvider.provider.name,
      isEstimatedUsage: false,
      status: 'streaming',
      createdAt: now + 1,
    );

    final currentList = [
      ..._ref.read(temporaryMessagesProvider),
      ChatThreadItem(
        message: userMsg,
        attachments: dbAtts,
        siblingIds: [userMsgId],
        currentSiblingPosition: 0,
      ),
      ChatThreadItem(
        message: placeholderAssistant,
        attachments: const [],
        siblingIds: [assistantMsgId],
        currentSiblingPosition: 0,
      ),
    ];
    _ref.read(temporaryMessagesProvider.notifier).setAll(currentList);

    final historyPath = currentList.sublist(0, currentList.length - 1);
    final settings = _ref.read(appSettingsProvider);
    final personaId = _ref.read(draftPersonaIdProvider);
    final persona = personaId != null
        ? await _ref.read(appDatabaseProvider).getPersonaById(personaId)
        : null;
    final systemPrompt = (persona?.systemPrompt.trim().isNotEmpty == true)
        ? persona!.systemPrompt.trim()
        : settings.defaultSystemPrompt.trim();

    final result = await _runStreamPipeline(
      conversationId: tempConvId,
      assistantMessageId: assistantMsgId,
      historyPath: historyPath,
      baseSystemPrompt: systemPrompt,
      effectiveParams: settings.defaultParams,
      modelWithProvider: modelWithProvider,
      latestUserPrompt: text,
      isTemporary: true,
    );

    final finalizedMsg = db.Message(
      id: assistantMsgId,
      conversationId: tempConvId,
      parentId: userMsgId,
      siblingIndex: 0,
      role: 'assistant',
      content: result.persistedContent,
      reasoningContent: result.reasoningContent,
      reasoningDurationMs: result.reasoningDurationMs,
      modelIdUsed: modelWithProvider.model.modelId,
      providerNameUsed: modelWithProvider.provider.name,
      promptTokens: result.promptTokens,
      completionTokens: result.completionTokens,
      reasoningTokens: result.reasoningTokens,
      estimatedCostUsd: result.costUsd,
      ttftMs: result.ttftMs,
      tokensPerSecond: result.tps,
      isEstimatedUsage: result.isEstimated,
      citationsJson: result.citationsJson,
      status: result.status,
      createdAt: now + 1,
    );

    final updated = [..._ref.read(temporaryMessagesProvider)];
    final idx = updated.indexWhere((i) => i.message.id == assistantMsgId);
    if (idx != -1) {
      updated[idx] = ChatThreadItem(
        message: finalizedMsg,
        attachments: const [],
        siblingIds: [assistantMsgId],
        currentSiblingPosition: 0,
      );
      _ref.read(temporaryMessagesProvider.notifier).setAll(updated);
    }
  }

  Future<void> editUserMessage({
    required String originalMessageId,
    required String newContent,
  }) async {
    if (isStreaming || _ref.read(temporaryChatModeProvider)) return;
    final convId = _ref.read(activeConversationIdProvider);
    final selected = _ref.read(activeModelWithProviderProvider);
    if (convId == null || selected == null) return;

    final database = _ref.read(appDatabaseProvider);
    final repo = _ref.read(chatRepositoryProvider);
    final all = await database.getMessagesForConversation(convId);
    final original = all.where((m) => m.id == originalMessageId).firstOrNull;
    if (original == null) return;

    final origAtts = await database.getAttachmentsForMessage(originalMessageId);
    final clonedAtts = origAtts
        .map(
          (a) => DraftAttachment(
            id: '${a.id}_edit_${DateTime.now().microsecondsSinceEpoch}',
            type: a.type,
            fileName: a.fileName,
            mimeType: a.mimeType,
            localPath: a.localPath,
            textContent: a.textContent,
            sizeBytes: a.sizeBytes,
          ),
        )
        .toList();

    final siblingIdx = ChatTree.nextSiblingIndex(all, original.parentId);
    final editedUserMsg = await repo.insertMessage(
      conversationId: convId,
      parentId: original.parentId,
      siblingIndex: siblingIdx,
      role: 'user',
      content: newContent.trim(),
      draftAttachments: clonedAtts,
    );

    await _generateAssistantReply(
      conversationId: convId,
      parentUserMessageId: editedUserMsg.id,
      modelWithProvider: selected,
      latestUserPrompt: newContent.trim(),
    );
  }

  Future<void> regenerateAssistantMessage({
    required String assistantMessageId,
    ModelWithProvider? overrideModel,
  }) async {
    if (isStreaming || _ref.read(temporaryChatModeProvider)) return;
    final convId = _ref.read(activeConversationIdProvider);
    final selected = overrideModel ?? _ref.read(activeModelWithProviderProvider);
    if (convId == null || selected == null) return;

    final database = _ref.read(appDatabaseProvider);
    final all = await database.getMessagesForConversation(convId);
    final target = all.where((m) => m.id == assistantMessageId).firstOrNull;
    if (target == null || target.parentId == null) return;

    final parentUser = all.where((m) => m.id == target.parentId).firstOrNull;

    if (overrideModel != null) {
      await _ref.read(chatRepositoryProvider).updateConversation(
            convId,
            activeModelRef: () => overrideModel.model.id,
          );
    }

    await _generateAssistantReply(
      conversationId: convId,
      parentUserMessageId: target.parentId!,
      modelWithProvider: selected,
      latestUserPrompt: parentUser?.content,
    );
  }

  Future<void> _generateAssistantReply({
    required String conversationId,
    required String parentUserMessageId,
    required ModelWithProvider modelWithProvider,
    bool shouldAutoTitle = false,
    String? latestUserPrompt,
  }) async {
    final database = _ref.read(appDatabaseProvider);
    final repo = _ref.read(chatRepositoryProvider);
    final settings = _ref.read(appSettingsProvider);

    final conv = await database.getConversation(conversationId);
    if (conv == null) return;

    final allMessages = await database.getMessagesForConversation(conversationId);
    final attMap = <String, List<db.Attachment>>{};
    for (final m in allMessages) {
      final atts = await database.getAttachmentsForMessage(m.id);
      if (atts.isNotEmpty) attMap[m.id] = atts;
    }

    final historyPath = ChatTree.resolveActivePath(
      allMessages: allMessages,
      attachmentsByMessage: attMap,
      currentLeafId: parentUserMessageId,
    );

    final persona = conv.personaId != null
        ? await database.getPersonaById(conv.personaId!)
        : null;
    final effectiveSystemPrompt =
        (conv.systemPromptOverride?.trim().isNotEmpty == true)
            ? conv.systemPromptOverride!.trim()
            : (persona?.systemPrompt.trim().isNotEmpty == true)
                ? persona!.systemPrompt.trim()
                : settings.defaultSystemPrompt.trim();

    final effectiveParams = _mergeParameters(
      settings.defaultParams,
      persona != null ? ModelParameters.fromJsonString(persona.paramsJson) : null,
      conv.paramsOverrideJson != null
          ? ModelParameters.fromJsonString(conv.paramsOverrideJson)
          : null,
    );

    final siblingIdx = ChatTree.nextSiblingIndex(allMessages, parentUserMessageId);
    final assistantMsg = await repo.insertMessage(
      conversationId: conversationId,
      parentId: parentUserMessageId,
      siblingIndex: siblingIdx,
      role: 'assistant',
      content: '',
      modelIdUsed: modelWithProvider.model.modelId,
      providerNameUsed: modelWithProvider.provider.name,
      status: 'streaming',
    );

    final result = await _runStreamPipeline(
      conversationId: conversationId,
      assistantMessageId: assistantMsg.id,
      historyPath: historyPath,
      baseSystemPrompt: effectiveSystemPrompt,
      effectiveParams: effectiveParams,
      modelWithProvider: modelWithProvider,
      latestUserPrompt: latestUserPrompt ?? '',
      isTemporary: false,
    );

    await repo.finalizeAssistantMessage(
      messageId: assistantMsg.id,
      content: result.persistedContent,
      reasoningContent: result.reasoningContent,
      reasoningDurationMs: result.reasoningDurationMs,
      promptTokens: result.promptTokens,
      completionTokens: result.completionTokens,
      reasoningTokens: result.reasoningTokens,
      estimatedCostUsd: result.costUsd,
      ttftMs: result.ttftMs,
      tokensPerSecond: result.tps,
      isEstimatedUsage: result.isEstimated,
      citationsJson: result.citationsJson,
      status: result.status,
    );

    if (result.status != 'error' &&
        ((result.promptTokens ?? 0) > 0 ||
            (result.completionTokens ?? 0) > 0)) {
      await repo.recordUsageLog(
        conversationId: conversationId,
        providerId: modelWithProvider.provider.id,
        providerName: modelWithProvider.provider.name,
        modelId: modelWithProvider.model.modelId,
        promptTokens: result.promptTokens ?? 0,
        completionTokens: result.completionTokens ?? 0,
        reasoningTokens: result.reasoningTokens ?? 0,
        estimatedCostUsd: result.costUsd,
      );
    }

    if (settings.enableHaptics && result.status == 'completed') {
      unawaited(HapticFeedback.selectionClick());
    }

    if (shouldAutoTitle &&
        result.status == 'completed' &&
        latestUserPrompt != null &&
        latestUserPrompt.isNotEmpty) {
      unawaited(
        _generateSmartTitle(
          conversationId: conversationId,
          userPrompt: latestUserPrompt,
          assistantReply: result.persistedContent,
          modelWithProvider: modelWithProvider,
        ),
      );
    }

    // Optional background Auto-Extract Memory (only if enabled & non-temporary)
    if (settings.useMemory &&
        settings.autoExtractMemory &&
        result.status == 'completed' &&
        latestUserPrompt != null &&
        latestUserPrompt.length >= 12) {
      unawaited(
        _autoExtractMemories(
          userPrompt: latestUserPrompt,
          assistantReply: result.persistedContent,
          modelWithProvider: modelWithProvider,
        ),
      );
    }
  }

  Future<_StreamOutcome> _runStreamPipeline({
    required String conversationId,
    required String assistantMessageId,
    required List<ChatThreadItem> historyPath,
    required String baseSystemPrompt,
    required ModelParameters effectiveParams,
    required ModelWithProvider modelWithProvider,
    required String latestUserPrompt,
    required bool isTemporary,
  }) async {
    final providerRepo = _ref.read(providerRepositoryProvider);
    final registry = _ref.read(adapterRegistryProvider);
    final settings = _ref.read(appSettingsProvider);
    final webSearchEnabled = _ref.read(webSearchEnabledProvider);

    final systemBuf = StringBuffer(baseSystemPrompt);

    // 1. Cross-Model Memory Injection (skipped in Temporary Mode)
    if (!isTemporary && settings.useMemory) {
      final enabledMemories =
          await _ref.read(memoryRepositoryProvider).getEnabledMemories();
      final memBlock =
          MemoryRepository.formatMemoriesForSystemPrompt(enabledMemories);
      if (memBlock.isNotEmpty) {
        systemBuf.writeln('\n\n$memBlock');
      }
    }

    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;

    _ref.read(streamingBubbleProvider.notifier).set(
          StreamingBubbleState(
            conversationId: conversationId,
            messageId: assistantMessageId,
            content: '',
            reasoningContent: '',
            isThinking: false,
            reasoningDurationMs: 0,
            modelId: modelWithProvider.model.modelId,
            providerName: modelWithProvider.provider.name,
            isSearchingWeb: webSearchEnabled && latestUserPrompt.isNotEmpty,
          ),
        );

    // 2. Optional Live Web Search Grounding
    List<WebSearchResult> citations = const [];
    if (webSearchEnabled && latestUserPrompt.isNotEmpty) {
      try {
        final searchProvider =
            WebSearchProviderType.fromId(settings.webSearchProvider);
        citations = await _ref.read(webSearchServiceProvider).search(
              latestUserPrompt,
              provider: searchProvider,
            );
        if (citations.isNotEmpty) {
          systemBuf.writeln('\n\n${WebSearchService.formatGroundingBlock(citations)}');
        }
      } catch (_) {
        // Proceed without search results if network search fails
      }
      final current = _ref.read(streamingBubbleProvider);
      if (current != null && current.messageId == assistantMessageId) {
        _ref.read(streamingBubbleProvider.notifier).set(
              current.copyWith(isSearchingWeb: false, citations: citations),
            );
      }
    }

    final finalSystemPrompt = systemBuf.toString().trim();

    // 3. Sliding context window + multimodal attachments
    final windowLimit = effectiveParams.contextWindowLimit;
    final trimmedPath = (windowLimit != null &&
            windowLimit > 0 &&
            historyPath.length > windowLimit)
        ? historyPath.sublist(historyPath.length - windowLimit)
        : historyPath;

    final llmMessages = <LlmChatMessage>[];
    var estimatedPromptChars = finalSystemPrompt.length;
    for (final item in trimmedPath) {
      final convertedAtts = <LlmMessageAttachment>[];
      for (final att in item.attachments) {
        if (att.type == 'image' && att.localPath != null) {
          final file = File(att.localPath!);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            convertedAtts.add(
              LlmMessageAttachment(
                type: LlmAttachmentType.image,
                fileName: att.fileName,
                mimeType: att.mimeType,
                base64Data: base64Encode(bytes),
              ),
            );
          }
        } else if (att.type == 'text_file') {
          convertedAtts.add(
            LlmMessageAttachment(
              type: LlmAttachmentType.textFile,
              fileName: att.fileName,
              mimeType: att.mimeType,
              textContent: att.textContent ?? '',
            ),
          );
          estimatedPromptChars += (att.textContent?.length ?? 0);
        }
      }
      estimatedPromptChars += item.message.content.length;
      llmMessages.add(
        LlmChatMessage(
          role: item.message.role,
          content: item.message.content,
          attachments: convertedAtts,
        ),
      );
    }

    final contentBuf = StringBuffer();
    final reasoningBuf = StringBuffer();
    final requestSw = Stopwatch()..start();
    final thinkingSw = Stopwatch();
    int? ttftMs;
    int? promptTokens;
    int? completionTokens;
    int? reasoningTokens;
    var isThinking = false;
    var finalStatus = 'completed';
    AppFailure? streamFailure;
    var dirty = false;

    void flushState() {
      if (!dirty) return;
      dirty = false;
      final current = _ref.read(streamingBubbleProvider);
      if (current == null || current.messageId != assistantMessageId) return;
      _ref.read(streamingBubbleProvider.notifier).set(
            current.copyWith(
              content: contentBuf.toString(),
              reasoningContent: reasoningBuf.toString(),
              isThinking: isThinking,
              reasoningDurationMs: thinkingSw.elapsedMilliseconds,
            ),
          );
    }

    _flushTimer?.cancel();
    _flushTimer = Timer.periodic(
      const Duration(milliseconds: 40),
      (_) => flushState(),
    );

    try {
      final config =
          await providerRepo.toProviderConfig(modelWithProvider.provider);
      final adapter = registry.forType(config.adapterType);
      final request = LlmChatRequest(
        modelId: modelWithProvider.model.modelId,
        systemPrompt: finalSystemPrompt,
        messages: llmMessages,
        parameters: effectiveParams,
        supportsReasoning: modelWithProvider.model.supportsReasoning,
      );

      await for (final event in adapter.streamChat(
        config,
        request,
        cancelToken: cancelToken,
      )) {
        switch (event) {
          case ReasoningDeltaEvent(:final text):
            ttftMs ??= requestSw.elapsedMilliseconds;
            if (!thinkingSw.isRunning) thinkingSw.start();
            isThinking = true;
            reasoningBuf.write(text);
            dirty = true;
          case ContentDeltaEvent(:final text):
            ttftMs ??= requestSw.elapsedMilliseconds;
            if (isThinking) {
              thinkingSw.stop();
              isThinking = false;
            }
            contentBuf.write(text);
            dirty = true;
          case UsageEvent(
              promptTokens: final pt,
              completionTokens: final ct,
              reasoningTokens: final rt,
            ):
            promptTokens = pt;
            completionTokens = ct;
            reasoningTokens = rt;
          case CompletedEvent(:final finishReason):
            if (finishReason == 'stopped' || cancelToken.isCancelled) {
              finalStatus = 'stopped';
            }
          case ErrorEvent(:final failure):
            streamFailure = failure;
            finalStatus = 'error';
        }
      }
    } catch (e) {
      streamFailure = e is AppFailure
          ? e
          : AppFailure(type: FailureType.unknown, message: e.toString());
      finalStatus = 'error';
    } finally {
      _flushTimer?.cancel();
      _flushTimer = null;
      requestSw.stop();
      if (thinkingSw.isRunning) thinkingSw.stop();
      _activeCancelToken = null;
      _ref.read(streamingBubbleProvider.notifier).set(null);
    }

    final finalContent = contentBuf.toString();
    final finalReasoning =
        reasoningBuf.isNotEmpty ? reasoningBuf.toString() : null;

    var isEstimated = false;
    if (promptTokens == null && completionTokens == null) {
      isEstimated = true;
      promptTokens = (estimatedPromptChars / 3.8).ceil();
      completionTokens = TokenEstimator.estimateTokens(
        '$finalContent ${finalReasoning ?? ''}',
      );
    }

    final genSeconds = (requestSw.elapsedMilliseconds - (ttftMs ?? 0)) / 1000.0;
    final tps = (completionTokens != null &&
            completionTokens > 0 &&
            genSeconds > 0.05)
        ? completionTokens / genSeconds
        : null;

    final costUsd = TokenEstimator.calculateCostUsd(
      promptTokens: promptTokens ?? 0,
      completionTokens: (completionTokens ?? 0) + (reasoningTokens ?? 0),
      inputPricePer1M: modelWithProvider.model.inputPricePer1M,
      outputPricePer1M: modelWithProvider.model.outputPricePer1M,
    );

    final persistedContent = finalStatus == 'error' && finalContent.isEmpty
        ? '**${streamFailure?.userFriendlyTitle ?? 'Error'}**\n\n${streamFailure?.message ?? 'Unknown error occurred.'}'
        : finalContent;

    return _StreamOutcome(
      persistedContent: persistedContent,
      reasoningContent: finalReasoning,
      reasoningDurationMs:
          finalReasoning != null ? thinkingSw.elapsedMilliseconds : null,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      reasoningTokens: reasoningTokens,
      costUsd: costUsd,
      ttftMs: ttftMs,
      tps: tps,
      isEstimated: isEstimated,
      citationsJson:
          citations.isNotEmpty ? WebSearchResult.encodeList(citations) : null,
      status: finalStatus,
    );
  }

  Future<void> _autoExtractMemories({
    required String userPrompt,
    required String assistantReply,
    required ModelWithProvider modelWithProvider,
  }) async {
    try {
      final providerRepo = _ref.read(providerRepositoryProvider);
      final registry = _ref.read(adapterRegistryProvider);
      final config =
          await providerRepo.toProviderConfig(modelWithProvider.provider);
      final adapter = registry.forType(config.adapterType);
      final count = await _ref.read(memoryRepositoryProvider).extractAndSaveFromTurn(
            userPrompt: userPrompt,
            assistantReply: assistantReply,
            config: config,
            adapter: adapter,
            modelId: modelWithProvider.model.modelId,
          );
      if (count > 0) {
        _ref.read(memorySavedSignalProvider.notifier).notifySaved(count);
      }
    } catch (_) {}
  }

  Future<void> _generateSmartTitle({
    required String conversationId,
    required String userPrompt,
    required String assistantReply,
    required ModelWithProvider modelWithProvider,
  }) async {
    try {
      final providerRepo = _ref.read(providerRepositoryProvider);
      final registry = _ref.read(adapterRegistryProvider);
      final config =
          await providerRepo.toProviderConfig(modelWithProvider.provider);
      final adapter = registry.forType(config.adapterType);
      final buf = StringBuffer();
      final snippet = assistantReply.length > 260
          ? assistantReply.substring(0, 260)
          : assistantReply;

      await for (final ev in adapter.streamChat(
        config,
        LlmChatRequest(
          modelId: modelWithProvider.model.modelId,
          systemPrompt:
              'Generate a concise 3-to-6-word chat title. Return ONLY the title text without quotes or punctuation.',
          messages: [
            LlmChatMessage(
              role: 'user',
              content: 'User: $userPrompt\nAssistant: $snippet',
            ),
          ],
          parameters: const ModelParameters(
            temperature: 0.3,
            maxTokens: 24,
            reasoningEffort: 'off',
          ),
        ),
        cancelToken: CancelToken(),
      )) {
        if (ev is ContentDeltaEvent) buf.write(ev.text);
      }

      final cleanTitle =
          buf.toString().replaceAll(RegExp(r'^["\x27]+|["\x27]+$'), '').trim();
      if (cleanTitle.isNotEmpty && cleanTitle.length <= 64) {
        await _ref
            .read(chatRepositoryProvider)
            .updateConversation(conversationId, title: cleanTitle);
      }
    } catch (_) {}
  }

  ModelParameters _mergeParameters(
    ModelParameters base,
    ModelParameters? persona,
    ModelParameters? conv,
  ) {
    return ModelParameters(
      temperature: conv?.temperature ?? persona?.temperature ?? base.temperature,
      topP: conv?.topP ?? persona?.topP ?? base.topP,
      maxTokens: conv?.maxTokens ?? persona?.maxTokens ?? base.maxTokens,
      frequencyPenalty: conv?.frequencyPenalty ??
          persona?.frequencyPenalty ??
          base.frequencyPenalty,
      presencePenalty: conv?.presencePenalty ??
          persona?.presencePenalty ??
          base.presencePenalty,
      contextWindowLimit: conv?.contextWindowLimit ??
          persona?.contextWindowLimit ??
          base.contextWindowLimit,
      reasoningEffort: conv?.reasoningEffort ??
          persona?.reasoningEffort ??
          base.reasoningEffort,
    );
  }

  String _buildQuickTitle(String text, List<DraftAttachment> attachments) {
    if (text.isEmpty && attachments.isNotEmpty) {
      return attachments.first.fileName;
    }
    final singleLine = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= 44) return singleLine;
    return '${singleLine.substring(0, 44).trim()}…';
  }
}

class _StreamOutcome {
  const _StreamOutcome({
    required this.persistedContent,
    required this.reasoningContent,
    required this.reasoningDurationMs,
    required this.promptTokens,
    required this.completionTokens,
    required this.reasoningTokens,
    required this.costUsd,
    required this.ttftMs,
    required this.tps,
    required this.isEstimated,
    required this.citationsJson,
    required this.status,
  });

  final String persistedContent;
  final String? reasoningContent;
  final int? reasoningDurationMs;
  final int? promptTokens;
  final int? completionTokens;
  final int? reasoningTokens;
  final double costUsd;
  final int? ttftMs;
  final double? tps;
  final bool isEstimated;
  final String? citationsJson;
  final String status;
}

final chatControllerProvider = Provider<ChatController>((ref) {
  return ChatController(ref);
});
