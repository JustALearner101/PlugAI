import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/security/secure_storage_service.dart';
import 'package:plugai/core/security/url_security.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:plugai/features/providers/data/adapters/anthropic_adapter.dart';
import 'package:plugai/features/providers/data/adapters/gemini_adapter.dart';
import 'package:plugai/features/providers/data/adapters/openai_compat_adapter.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';
import 'package:uuid/uuid.dart';

class AdapterRegistry {
  AdapterRegistry({
    LlmProviderAdapter? openaiCompat,
    LlmProviderAdapter? anthropic,
    LlmProviderAdapter? gemini,
  })  : _openaiCompat = openaiCompat ?? OpenAiCompatAdapter(),
        _anthropic = anthropic ?? AnthropicAdapter(),
        _gemini = gemini ?? GeminiAdapter();

  final LlmProviderAdapter _openaiCompat;
  final LlmProviderAdapter _anthropic;
  final LlmProviderAdapter _gemini;

  LlmProviderAdapter forType(ProviderAdapterType type) {
    return switch (type) {
      ProviderAdapterType.openaiCompat => _openaiCompat,
      ProviderAdapterType.anthropic => _anthropic,
      ProviderAdapterType.gemini => _gemini,
    };
  }
}

final adapterRegistryProvider = Provider<AdapterRegistry>((ref) {
  return AdapterRegistry();
});

class ModelWithProvider {
  const ModelWithProvider({required this.model, required this.provider});
  final db.Model model;
  final db.Provider provider;
}

class ProviderRepository {
  ProviderRepository({
    required db.AppDatabase database,
    required this.vault,
    required this.registry,
  }) : _db = database;

  final db.AppDatabase _db;
  final ApiKeyVault vault;
  final AdapterRegistry registry;
  static const _uuid = Uuid();

  static String compositeModelId(String providerId, String modelId) =>
      '$providerId::$modelId';

  Future<ProviderConfig> toProviderConfig(db.Provider row) async {
    final key = await vault.readKey(row.apiKeyRef);
    return ProviderConfig(
      id: row.id,
      name: row.name,
      adapterType: ProviderAdapterType.fromDb(row.adapterType),
      baseUrl: row.baseUrl,
      apiKey: key,
      customHeaders: _decodeHeaders(row.customHeadersJson),
    );
  }

  Future<ConnectionTestResult> testUnsavedProvider({
    required String name,
    required ProviderAdapterType adapterType,
    required String baseUrl,
    String? apiKey,
    Map<String, String> customHeaders = const {},
  }) async {
    final normalized = UrlSecurity.validateAndNormalizeBaseUrl(baseUrl);
    final config = ProviderConfig(
      id: 'temp',
      name: name,
      adapterType: adapterType,
      baseUrl: normalized.toString(),
      apiKey: apiKey,
      customHeaders: customHeaders,
    );
    return registry.forType(adapterType).testConnection(config);
  }

  Future<db.Provider> saveProvider({
    String? existingId,
    required String name,
    required ProviderAdapterType adapterType,
    required String baseUrl,
    String? apiKey,
    bool updateApiKey = true,
    Map<String, String> customHeaders = const {},
    List<DiscoveredModel>? discoveredModels,
  }) async {
    final normalized = UrlSecurity.validateAndNormalizeBaseUrl(baseUrl);
    final id = existingId ?? _uuid.v4();
    final keyRef = id;
    final now = DateTime.now().millisecondsSinceEpoch;

    if (updateApiKey && apiKey != null) {
      await vault.writeKey(keyRef, apiKey);
    }

    final existing = existingId != null ? await _db.getProviderById(id) : null;
    final companion = db.ProvidersCompanion(
      id: Value(id),
      name: Value(name.trim()),
      adapterType: Value(adapterType.dbValue),
      baseUrl: Value(normalized.toString()),
      customHeadersJson: Value(jsonEncode(customHeaders)),
      apiKeyRef: Value(keyRef),
      isEnabled: Value(existing?.isEnabled ?? true),
      createdAt: Value(existing?.createdAt ?? now),
    );

    await _db.into(_db.providers).insertOnConflictUpdate(companion);

    if (discoveredModels != null && discoveredModels.isNotEmpty) {
      await _upsertDiscoveredModels(id, discoveredModels);
    }

    return (await _db.getProviderById(id))!;
  }

  Future<List<db.Model>> refreshModelsForProvider(String providerId) async {
    final provider = await _db.getProviderById(providerId);
    if (provider == null) return const [];
    final config = await toProviderConfig(provider);
    final discovered =
        await registry.forType(config.adapterType).fetchModels(config);
    await _upsertDiscoveredModels(providerId, discovered);
    return (_db.select(_db.models)
          ..where((t) => t.providerId.equals(providerId)))
        .get();
  }

  Future<void> _upsertDiscoveredModels(
    String providerId,
    List<DiscoveredModel> discovered,
  ) async {
    final existingRows = await (_db.select(_db.models)
          ..where((t) => t.providerId.equals(providerId)))
        .get();
    final existingMap = {for (final m in existingRows) m.modelId: m};

    await _db.batch((batch) {
      for (final d in discovered) {
        final prev = existingMap[d.modelId];
        batch.insert(
          _db.models,
          db.ModelsCompanion(
            id: Value(compositeModelId(providerId, d.modelId)),
            providerId: Value(providerId),
            modelId: Value(d.modelId),
            displayName: Value(d.displayName),
            supportsVision: Value(prev?.isManual == true
                ? prev!.supportsVision
                : d.supportsVision),
            supportsReasoning: Value(prev?.isManual == true
                ? prev!.supportsReasoning
                : d.supportsReasoning),
            contextLength: Value(d.contextLength ?? prev?.contextLength),
            inputPricePer1M: Value(prev?.inputPricePer1M ?? d.inputPricePer1M),
            outputPricePer1M:
                Value(prev?.outputPricePer1M ?? d.outputPricePer1M),
            isFavorite: Value(prev?.isFavorite ?? false),
            isManual: Value(prev?.isManual ?? false),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<db.Model> addManualModel({
    required String providerId,
    required String modelId,
    String? displayName,
    bool supportsVision = false,
    bool supportsReasoning = false,
    int? contextLength,
    double? inputPricePer1M,
    double? outputPricePer1M,
  }) async {
    final cleanId = modelId.trim();
    final id = compositeModelId(providerId, cleanId);
    final companion = db.ModelsCompanion(
      id: Value(id),
      providerId: Value(providerId),
      modelId: Value(cleanId),
      displayName: Value(
        (displayName != null && displayName.trim().isNotEmpty)
            ? displayName.trim()
            : cleanId,
      ),
      supportsVision: Value(supportsVision),
      supportsReasoning: Value(supportsReasoning),
      contextLength: Value(contextLength),
      inputPricePer1M: Value(inputPricePer1M),
      outputPricePer1M: Value(outputPricePer1M),
      isFavorite: const Value(true),
      isManual: const Value(true),
    );
    await _db.into(_db.models).insertOnConflictUpdate(companion);
    return (await _db.getModelById(id))!;
  }

  Future<void> updateModelMetadata(
    String compositeId, {
    bool? supportsVision,
    bool? supportsReasoning,
    double? inputPricePer1M,
    double? outputPricePer1M,
    int? contextLength,
  }) async {
    await (_db.update(_db.models)..where((t) => t.id.equals(compositeId)))
        .write(
      db.ModelsCompanion(
        supportsVision: supportsVision != null
            ? Value(supportsVision)
            : const Value.absent(),
        supportsReasoning: supportsReasoning != null
            ? Value(supportsReasoning)
            : const Value.absent(),
        inputPricePer1M: Value(inputPricePer1M),
        outputPricePer1M: Value(outputPricePer1M),
        contextLength: contextLength != null
            ? Value(contextLength)
            : const Value.absent(),
      ),
    );
  }

  Future<void> toggleFavoriteModel(String compositeId, bool isFavorite) async {
    await (_db.update(_db.models)..where((t) => t.id.equals(compositeId)))
        .write(db.ModelsCompanion(isFavorite: Value(isFavorite)));
  }

  Future<void> deleteModel(String compositeId) async {
    await (_db.delete(_db.models)..where((t) => t.id.equals(compositeId))).go();
  }

  Future<void> deleteProvider(String providerId) async {
    final provider = await _db.getProviderById(providerId);
    if (provider != null) {
      await vault.deleteKey(provider.apiKeyRef);
    }
    await (_db.delete(_db.providers)..where((t) => t.id.equals(providerId)))
        .go();
  }

  Future<String?> readApiKey(String keyRef) => vault.readKey(keyRef);

  Map<String, String> _decodeHeaders(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return const {};
  }
}

final providerRepositoryProvider = Provider<ProviderRepository>((ref) {
  return ProviderRepository(
    database: ref.watch(appDatabaseProvider),
    vault: ref.watch(apiKeyVaultProvider),
    registry: ref.watch(adapterRegistryProvider),
  );
});

final providersStreamProvider = StreamProvider<List<db.Provider>>((ref) {
  return ref.watch(appDatabaseProvider).watchProviders();
});

final modelsStreamProvider = StreamProvider<List<db.Model>>((ref) {
  return ref.watch(appDatabaseProvider).watchModels();
});

final modelsWithProviderProvider = Provider<List<ModelWithProvider>>((ref) {
  final providers = ref.watch(providersStreamProvider).value ?? const [];
  final models = ref.watch(modelsStreamProvider).value ?? const [];
  final providerMap = {for (final p in providers) p.id: p};
  final result = <ModelWithProvider>[];
  for (final m in models) {
    final p = providerMap[m.providerId];
    if (p != null && p.isEnabled) {
      result.add(ModelWithProvider(model: m, provider: p));
    }
  }
  return result;
});
