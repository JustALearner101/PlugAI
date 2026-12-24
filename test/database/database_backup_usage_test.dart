import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/security/secure_storage_service.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/backup/data/backup_service.dart';
import 'package:plugai/features/chat/data/chat_repository.dart';
import 'package:plugai/features/providers/data/provider_repository.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';
import 'package:plugai/features/usage/data/usage_analytics.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late db.AppDatabase database;
  late ChatRepository chatRepo;
  late ProviderRepository providerRepo;
  late InMemoryApiKeyVault vault;
  late BackupService backup;

  setUp(() {
    database = db.AppDatabase(NativeDatabase.memory());
    vault = InMemoryApiKeyVault();
    providerRepo = ProviderRepository(
      database: database,
      vault: vault,
      registry: AdapterRegistry(),
    );
    chatRepo = ChatRepository(database);
    backup = BackupService(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('seeds 4 starter personas on initial database creation', () async {
    final personas = await database.select(database.personas).get();
    expect(personas.length, 4);
    expect(personas.map((p) => p.name), contains('Senior Code Reviewer'));
  });

  test('FTS5 full-text search indexes inserted messages and updates cleanly', () async {
    final conv = await chatRepo.createConversation(title: 'Architecture Notes');
    await chatRepo.insertMessage(
      conversationId: conv.id,
      parentId: null,
      siblingIndex: 0,
      role: 'user',
      content: 'How does Drift FTS5 work with local-first Flutter apps?',
    );
    await chatRepo.insertMessage(
      conversationId: conv.id,
      parentId: null,
      siblingIndex: 1,
      role: 'assistant',
      content: 'SQLite FTS5 provides millisecond trigram and prefix full-text indexing.',
    );

    final hits = await database.searchConversations('millisecond');
    expect(hits.length, 1);
    expect(hits.first.conversationId, conv.id);
    expect(hits.first.snippet, contains('millisecond'));

    final titleHits = await database.searchConversations('Architecture');
    expect(titleHits.length, 1);
  });

  test('BackupService exports full JSON without API keys, round-trips cleanly, and exports Markdown', () async {
    final provider = await providerRepo.saveProvider(
      name: 'OpenRouter',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://openrouter.ai/api/v1',
      apiKey: 'sk-super-secret-never-export',
      discoveredModels: const [
        DiscoveredModel(
          modelId: 'deepseek/deepseek-r1',
          displayName: 'DeepSeek R1',
          supportsReasoning: true,
        ),
      ],
    );

    final conv = await chatRepo.createConversation(
      title: 'Quantum Math',
      activeModelRef: ProviderRepository.compositeModelId(
        provider.id,
        'deepseek/deepseek-r1',
      ),
    );
    final u1 = await chatRepo.insertMessage(
      conversationId: conv.id,
      parentId: null,
      siblingIndex: 0,
      role: 'user',
      content: 'Explain Euler identity.',
    );
    await chatRepo.insertMessage(
      conversationId: conv.id,
      parentId: u1.id,
      siblingIndex: 0,
      role: 'assistant',
      content: r'$$e^{i\pi} + 1 = 0$$',
      reasoningContent: 'Recall Taylor series.',
      modelIdUsed: 'deepseek/deepseek-r1',
    );

    // 1. Export JSON & assert zero secret leakage
    final jsonStr = await backup.exportFullJson(const AppSettings());
    expect(jsonStr, isNot(contains('sk-super-secret-never-export')));
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    expect(decoded['includes_api_keys'], isFalse);

    // 2. Export single chat to Markdown
    final md = await backup.exportConversationToMarkdown(conv.id);
    expect(md, contains('# Quantum Math'));
    expect(md, contains('<summary>Reasoning</summary>'));
    expect(md, contains(r'$$e^{i\pi} + 1 = 0$$'));

    // 3. Import into a fresh in-memory database
    final freshDb = db.AppDatabase(NativeDatabase.memory());
    addTearDown(freshDb.close);
    final freshBackup = BackupService(freshDb);
    final (summary, _) = await freshBackup.importFullJson(
      jsonStr,
      mode: ImportMode.replace,
    );
    expect(summary.conversationsImported, 1);
    expect(summary.messagesImported, 2);
    final restoredMessages = await freshDb.getMessagesForConversation(conv.id);
    expect(restoredMessages.length, 2);
  });

  test('UsageSummary aggregates spend and tokens by model and provider', () async {
    await chatRepo.recordUsageLog(
      conversationId: 'c1',
      providerId: 'p1',
      providerName: 'OpenRouter',
      modelId: 'deepseek/deepseek-r1',
      promptTokens: 1000,
      completionTokens: 500,
      reasoningTokens: 200,
      estimatedCostUsd: 0.012,
    );
    await chatRepo.recordUsageLog(
      conversationId: 'c2',
      providerId: 'p2',
      providerName: 'Anthropic',
      modelId: 'claude-sonnet-4',
      promptTokens: 2000,
      completionTokens: 1000,
      reasoningTokens: 0,
      estimatedCostUsd: 0.021,
    );

    final logs = await database.select(database.usageLogs).get();
    final summary = UsageSummary.aggregate(logs, UsageRange.today);
    expect(summary.requestCount, 2);
    expect(summary.totalTokens, 4700);
    expect(summary.totalCostUsd, closeTo(0.033, 0.0001));
    expect(summary.byProvider.length, 2);
    expect(summary.byModel.first.label, 'claude-sonnet-4');
  });
}
