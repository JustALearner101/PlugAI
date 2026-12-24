import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:plugai/database/tables.dart';

part 'app_database.g.dart';

class SearchHit {
  const SearchHit({
    required this.conversationId,
    required this.conversationTitle,
    required this.messageId,
    required this.snippet,
    required this.updatedAt,
  });

  final String conversationId;
  final String conversationTitle;
  final String? messageId;
  final String snippet;
  final int updatedAt;
}

@DriftDatabase(
  tables: [
    Providers,
    Models,
    Personas,
    Conversations,
    Messages,
    Memories,
    Attachments,
    UsageLogs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 2;

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'plugai_local_db');
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexesAndFts();
          await _seedDefaultPersonas();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.createTable(memories);
            await m.addColumn(messages, messages.citationsJson);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<void> _createIndexesAndFts() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_messages_conv ON messages (conversation_id, created_at);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_messages_parent ON messages (parent_id);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_models_provider ON models (provider_id);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_usage_timestamp ON usage_logs (timestamp);',
    );

    // SQLite FTS5 virtual table for instant full-text search across messages
    await customStatement('''
      CREATE VIRTUAL TABLE IF NOT EXISTS messages_fts USING fts5(
        message_id UNINDEXED,
        conversation_id UNINDEXED,
        content
      );
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS messages_ai AFTER INSERT ON messages BEGIN
        INSERT INTO messages_fts (message_id, conversation_id, content)
        VALUES (new.id, new.conversation_id, new.content);
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS messages_au AFTER UPDATE OF content ON messages BEGIN
        DELETE FROM messages_fts WHERE message_id = old.id;
        INSERT INTO messages_fts (message_id, conversation_id, content)
        VALUES (new.id, new.conversation_id, new.content);
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS messages_ad AFTER DELETE ON messages BEGIN
        DELETE FROM messages_fts WHERE message_id = old.id;
      END;
    ''');
  }

  Future<void> _seedDefaultPersonas() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final defaults = [
      PersonasCompanion.insert(
        id: 'persona_general',
        name: 'General Assistant',
        description: const Value('Balanced, clear, and helpful everyday assistant'),
        icon: const Value('spark'),
        systemPrompt:
            'You are a thoughtful, accurate, and concise AI assistant. Give direct answers, structure complex topics cleanly with Markdown, and acknowledge uncertainty honestly.',
        isBuiltIn: const Value(true),
        createdAt: now,
      ),
      PersonasCompanion.insert(
        id: 'persona_coder',
        name: 'Senior Code Reviewer',
        description: const Value('Pragmatic engineering, clean diffs, edge cases'),
        icon: const Value('code'),
        systemPrompt:
            'You are a principal software engineer. Provide idiomatic, production-ready code, highlight edge cases and security pitfalls, and explain trade-offs concisely without filler.',
        isBuiltIn: const Value(true),
        createdAt: now + 1,
      ),
      PersonasCompanion.insert(
        id: 'persona_concise',
        name: 'Concise Mode',
        description: const Value('Zero fluff. Straight to the answer in bullets'),
        icon: const Value('bolt'),
        systemPrompt:
            'Answer as concisely as possible. Skip greetings, disclaimers, and padding. Prefer short bullet points and direct conclusions.',
        isBuiltIn: const Value(true),
        createdAt: now + 2,
      ),
      PersonasCompanion.insert(
        id: 'persona_translator',
        name: 'Natural Translator',
        description: const Value('Idiomatic translation preserving tone & nuance'),
        icon: const Value('translate'),
        systemPrompt:
            'You are an expert bilingual translator. Translate text naturally while preserving original tone, nuance, and technical accuracy. If no target language is specified, translate between Indonesian and English.',
        isBuiltIn: const Value(true),
        createdAt: now + 3,
      ),
    ];

    for (final persona in defaults) {
      await into(personas).insertOnConflictUpdate(persona);
    }
  }

  // --- Full-Text Search (FTS5 + Title LIKE) ---

  Future<List<SearchHit>> searchConversations(String rawQuery) async {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return [];

    // Escape quotes & build prefix-matching FTS5 query safely
    final sanitizedTokens = trimmed
        .replaceAll(RegExp(r'["*^{}()\-:]+'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .map((t) => '"$t"*')
        .toList();

    final results = <String, SearchHit>{};

    // 1. Title matches
    final likePattern = '%$trimmed%';
    final titleRows = await customSelect(
      '''
      SELECT id, title, updated_at
      FROM conversations
      WHERE is_archived = 0 AND title LIKE ?
      ORDER BY updated_at DESC
      LIMIT 25
      ''',
      variables: [Variable.withString(likePattern)],
    ).get();

    for (final row in titleRows) {
      final convId = row.read<String>('id');
      results[convId] = SearchHit(
        conversationId: convId,
        conversationTitle: row.read<String>('title'),
        messageId: null,
        snippet: 'Title match',
        updatedAt: row.read<int>('updated_at'),
      );
    }

    // 2. Message body matches via FTS5
    if (sanitizedTokens.isNotEmpty) {
      final ftsExpr = sanitizedTokens.join(' ');
      try {
        final ftsRows = await customSelect(
          '''
          SELECT
            f.conversation_id,
            f.message_id,
            snippet(messages_fts, 2, '«', '»', '…', 18) AS hit_snippet,
            c.title,
            c.updated_at
          FROM messages_fts f
          JOIN conversations c ON c.id = f.conversation_id
          WHERE messages_fts MATCH ? AND c.is_archived = 0
          ORDER BY c.updated_at DESC
          LIMIT 40
          ''',
          variables: [Variable.withString(ftsExpr)],
        ).get();

        for (final row in ftsRows) {
          final convId = row.read<String>('conversation_id');
          results.putIfAbsent(
            convId,
            () => SearchHit(
              conversationId: convId,
              conversationTitle: row.read<String>('title'),
              messageId: row.read<String>('message_id'),
              snippet: row.read<String>('hit_snippet'),
              updatedAt: row.read<int>('updated_at'),
            ),
          );
        }
      } catch (_) {
        // Fallback LIKE if user inputs exotic punctuation
        final fallbackRows = await customSelect(
          '''
          SELECT m.conversation_id, m.id AS message_id, m.content, c.title, c.updated_at
          FROM messages m
          JOIN conversations c ON c.id = m.conversation_id
          WHERE c.is_archived = 0 AND m.content LIKE ?
          ORDER BY c.updated_at DESC
          LIMIT 30
          ''',
          variables: [Variable.withString(likePattern)],
        ).get();
        for (final row in fallbackRows) {
          final convId = row.read<String>('conversation_id');
          final content = row.read<String>('content');
          results.putIfAbsent(
            convId,
            () => SearchHit(
              conversationId: convId,
              conversationTitle: row.read<String>('title'),
              messageId: row.read<String>('message_id'),
              snippet: content.length > 100
                  ? '${content.substring(0, 100)}…'
                  : content,
              updatedAt: row.read<int>('updated_at'),
            ),
          );
        }
      }
    }

    final sorted = results.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sorted;
  }

  // --- Convenience Queries ---

  Stream<List<Provider>> watchProviders() =>
      (select(providers)..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).watch();

  Future<List<Provider>> getAllProviders() =>
      (select(providers)..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();

  Stream<List<Model>> watchModels() => (select(models)
        ..orderBy([
          (t) => OrderingTerm.desc(t.isFavorite),
          (t) => OrderingTerm.asc(t.displayName),
        ]))
      .watch();

  Stream<List<Model>> watchModelsByProvider(String providerId) => (select(models)
        ..where((t) => t.providerId.equals(providerId))
        ..orderBy([
          (t) => OrderingTerm.desc(t.isFavorite),
          (t) => OrderingTerm.asc(t.displayName),
        ]))
      .watch();

  Future<Model?> getModelById(String id) =>
      (select(models)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Provider?> getProviderById(String id) =>
      (select(providers)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<List<Persona>> watchPersonas() =>
      (select(personas)..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).watch();

  Future<Persona?> getPersonaById(String id) =>
      (select(personas)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<List<Conversation>> watchConversations({bool archived = false}) =>
      (select(conversations)
            ..where((t) => t.isArchived.equals(archived))
            ..orderBy([
              (t) => OrderingTerm.desc(t.isPinned),
              (t) => OrderingTerm.desc(t.updatedAt),
            ]))
          .watch();

  Stream<Conversation?> watchConversation(String id) =>
      (select(conversations)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<Conversation?> getConversation(String id) =>
      (select(conversations)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<List<Message>> watchMessagesForConversation(String conversationId) =>
      (select(messages)
            ..where((t) => t.conversationId.equals(conversationId))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .watch();

  Future<List<Message>> getMessagesForConversation(String conversationId) =>
      (select(messages)
            ..where((t) => t.conversationId.equals(conversationId))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();

  Future<List<Attachment>> getAttachmentsForMessage(String messageId) =>
      (select(attachments)..where((t) => t.messageId.equals(messageId))).get();

  Stream<List<Attachment>> watchAttachmentsForConversation(String conversationId) {
    final query = select(attachments).join([
      innerJoin(messages, messages.id.equalsExp(attachments.messageId)),
    ])
      ..where(messages.conversationId.equals(conversationId));
    return query.watch().map((rows) => rows.map((r) => r.readTable(attachments)).toList());
  }

  Stream<List<UsageLog>> watchUsageLogs() =>
      (select(usageLogs)..orderBy([(t) => OrderingTerm.desc(t.timestamp)])).watch();

  Future<void> clearUsageLogs() => delete(usageLogs).go();

  Stream<List<Memory>> watchMemories() =>
      (select(memories)..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])).watch();

  Future<List<Memory>> getEnabledMemories() => (select(memories)
        ..where((t) => t.isEnabled.equals(true))
        ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
        ..limit(30))
      .get();
}
