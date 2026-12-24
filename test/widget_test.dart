import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugai/app.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/security/secure_storage_service.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:plugai/features/providers/data/provider_repository.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeStreamingAdapter implements LlmProviderAdapter {
  int callCount = 0;

  @override
  Future<List<DiscoveredModel>> fetchModels(ProviderConfig config) async =>
      const [
        DiscoveredModel(
          modelId: 'deepseek/deepseek-r1',
          displayName: 'DeepSeek R1',
          supportsReasoning: true,
          inputPricePer1M: 0.5,
          outputPricePer1M: 2.0,
        ),
      ];

  @override
  Future<ConnectionTestResult> testConnection(ProviderConfig config) async =>
      ConnectionTestResult(
        isSuccess: true,
        latencyMs: 42,
        models: await fetchModels(config),
      );

  @override
  Stream<LlmStreamEvent> streamChat(
    ProviderConfig config,
    LlmChatRequest request, {
    required CancelToken cancelToken,
  }) async* {
    callCount++;
    yield const ReasoningDeltaEvent('Planning a clean HTML demo.');
    if (callCount == 1) {
      yield const ContentDeltaEvent(
        'Here is your interactive widget:\n\n'
        '```html\n'
        '<!DOCTYPE html><html><head><title>Hello Card</title></head><body><h1>Hi!</h1></body></html>\n'
        '```\n',
      );
    } else {
      yield const ContentDeltaEvent('Regenerated version two response.');
    }
    yield const UsageEvent(
      promptTokens: 32,
      completionTokens: 48,
      reasoningTokens: 12,
    );
    yield const CompletedEvent(finishReason: 'stop');
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('Onboarding skips cleanly into ChatScreen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final testDb = db.AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(testDb),
          apiKeyVaultProvider.overrideWithValue(InMemoryApiKeyVault()),
        ],
        child: const PlugAiApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('PlugAI'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('What can I help with?'), findsOneWidget);
    expect(find.text('Connect your first AI provider'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await testDb.close();
  });

  testWidgets(
    'End-to-end streaming chat renders ReasoningBlock, Artifact card, telemetry, and branching on regenerate',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'plugai_settings_v1':
            '{"onboardingCompleted":true,"themeOption":"amoled","showTokenTelemetry":true}',
      });
      final prefs = await SharedPreferences.getInstance();
      final testDb = db.AppDatabase(NativeDatabase.memory());

      final vault = InMemoryApiKeyVault();
      final fakeAdapter = _FakeStreamingAdapter();
      final registry = AdapterRegistry(
        openaiCompat: fakeAdapter,
        anthropic: fakeAdapter,
        gemini: fakeAdapter,
      );

      final providerRepo = ProviderRepository(
        database: testDb,
        vault: vault,
        registry: registry,
      );
      await tester.runAsync(() async {
        await providerRepo.saveProvider(
          name: 'OpenRouter',
          adapterType: ProviderAdapterType.openaiCompat,
          baseUrl: 'https://openrouter.ai/api/v1',
          apiKey: 'sk-test',
          discoveredModels: await fakeAdapter.fetchModels(
            const ProviderConfig(
              id: 'tmp',
              name: 'OpenRouter',
              adapterType: ProviderAdapterType.openaiCompat,
              baseUrl: 'https://openrouter.ai/api/v1',
            ),
          ),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(testDb),
            apiKeyVaultProvider.overrideWithValue(vault),
            adapterRegistryProvider.overrideWithValue(registry),
          ],
          child: const PlugAiApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Model pill displays DeepSeek R1
      expect(find.text('DeepSeek R1'), findsOneWidget);

      // Type prompt into floating capsule composer and send
      await tester.enterText(
        find.byType(TextField),
        'Make me a tiny HTML card',
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Send message'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify user prompt, Reasoning accordion, Artifact card, and telemetry appear
      expect(find.text('Make me a tiny HTML card'), findsOneWidget);
      expect(find.textContaining('Thought'), findsOneWidget);
      expect(find.text('Hello Card'), findsOneWidget);
      expect(find.textContaining('Interactive HTML'), findsOneWidget);
      expect(find.textContaining('tok'), findsOneWidget);

      // Regenerate creates sibling branch 2/2
      await tester.tap(find.byTooltip('Regenerate'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('2/2'), findsOneWidget);
      expect(find.text('Regenerated version two response.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await testDb.close();
    },
  );
}
