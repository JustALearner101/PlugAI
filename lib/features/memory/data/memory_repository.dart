import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';
import 'package:uuid/uuid.dart';

class MemoryRepository {
  MemoryRepository(this._db);

  final db.AppDatabase _db;
  static const _uuid = Uuid();

  Future<db.Memory> addMemory({
    required String content,
    String category = 'general',
    String source = 'manual',
  }) async {
    final trimmed = content.trim();
    final id = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.into(_db.memories).insert(
          db.MemoriesCompanion.insert(
            id: id,
            content: trimmed,
            category: Value(category),
            isEnabled: const Value(true),
            source: Value(source),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (_db.select(_db.memories)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> updateMemory(
    String id, {
    String? content,
    String? category,
    bool? isEnabled,
  }) async {
    await (_db.update(_db.memories)..where((t) => t.id.equals(id))).write(
      db.MemoriesCompanion(
        content: content != null ? Value(content.trim()) : const Value.absent(),
        category: category != null ? Value(category) : const Value.absent(),
        isEnabled: isEnabled != null ? Value(isEnabled) : const Value.absent(),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> deleteMemory(String id) async {
    await (_db.delete(_db.memories)..where((t) => t.id.equals(id))).go();
  }

  Future<void> clearAll() async {
    await _db.delete(_db.memories).go();
  }

  Future<List<db.Memory>> getEnabledMemories() => _db.getEnabledMemories();

  /// Builds a concise `<user_memory>` block injected into the system prompt.
  static String formatMemoriesForSystemPrompt(List<db.Memory> items) {
    if (items.isEmpty) return '';
    final buf = StringBuffer();
    buf.writeln('<user_memory>');
    buf.writeln(
      'Known facts and preferences about the user (apply naturally when relevant without explicitly mentioning this block):',
    );
    for (final m in items) {
      buf.writeln('- ${m.content}');
    }
    buf.writeln('</user_memory>');
    return buf.toString();
  }

  /// Parses an LLM JSON array of extracted durable facts safely.
  static List<String> parseExtractedFacts(String rawOutput) {
    final cleaned = rawOutput
        .trim()
        .replaceAll(RegExp(r'^```(?:json)?\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```\s*$', multiLine: true), '')
        .trim();
    final start = cleaned.indexOf('[');
    final end = cleaned.lastIndexOf(']');
    if (start == -1 || end == -1 || end <= start) return const [];
    try {
      final decoded = jsonDecode(cleaned.substring(start, end + 1));
      if (decoded is List) {
        return decoded
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.length >= 4 && s.length <= 220)
            .take(3)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Optional background memory extraction using the active model.
  /// Returns the number of newly saved facts.
  Future<int> extractAndSaveFromTurn({
    required String userPrompt,
    required String assistantReply,
    required ProviderConfig config,
    required LlmProviderAdapter adapter,
    required String modelId,
  }) async {
    final existing = await _db.getEnabledMemories();
    final existingLower =
        existing.map((m) => m.content.toLowerCase().trim()).toSet();

    final buf = StringBuffer();
    final snippet = assistantReply.length > 400
        ? assistantReply.substring(0, 400)
        : assistantReply;

    await for (final ev in adapter.streamChat(
      config,
      LlmChatRequest(
        modelId: modelId,
        systemPrompt:
            'Extract ONLY durable, long-term personal facts or preferences stated by the user (e.g., profession, preferred language/tech stack, ongoing projects, communication style). '
            'Ignore transient questions. Return ONLY a JSON array of short strings (0 to 2 items). Return [] if nothing worth remembering.',
        messages: [
          LlmChatMessage(
            role: 'user',
            content:
                'Existing memories: ${jsonEncode(existing.map((e) => e.content).toList())}\n\n'
                'New turn:\nUser: $userPrompt\nAssistant: $snippet',
          ),
        ],
        parameters: const ModelParameters(
          temperature: 0.1,
          maxTokens: 160,
          reasoningEffort: 'off',
        ),
      ),
      cancelToken: CancelToken(),
    )) {
      if (ev is ContentDeltaEvent) buf.write(ev.text);
    }

    final facts = parseExtractedFacts(buf.toString());
    var savedCount = 0;
    for (final fact in facts) {
      if (!existingLower.contains(fact.toLowerCase())) {
        await addMemory(content: fact, source: 'auto');
        existingLower.add(fact.toLowerCase());
        savedCount++;
      }
    }
    return savedCount;
  }
}

final memoryRepositoryProvider = Provider<MemoryRepository>((ref) {
  return MemoryRepository(ref.watch(appDatabaseProvider));
});

final memoriesStreamProvider = StreamProvider<List<db.Memory>>((ref) {
  return ref.watch(appDatabaseProvider).watchMemories();
});
