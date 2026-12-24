import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ModelParameters {
  const ModelParameters({
    this.temperature,
    this.topP,
    this.maxTokens,
    this.frequencyPenalty,
    this.presencePenalty,
    this.contextWindowLimit,
    this.reasoningEffort = 'medium', // off | low | medium | high
  });

  final double? temperature;
  final double? topP;
  final int? maxTokens;
  final double? frequencyPenalty;
  final double? presencePenalty;
  final int? contextWindowLimit; // null = all messages
  final String reasoningEffort;

  ModelParameters copyWith({
    double? Function()? temperature,
    double? Function()? topP,
    int? Function()? maxTokens,
    double? Function()? frequencyPenalty,
    double? Function()? presencePenalty,
    int? Function()? contextWindowLimit,
    String? reasoningEffort,
  }) {
    return ModelParameters(
      temperature: temperature != null ? temperature() : this.temperature,
      topP: topP != null ? topP() : this.topP,
      maxTokens: maxTokens != null ? maxTokens() : this.maxTokens,
      frequencyPenalty:
          frequencyPenalty != null ? frequencyPenalty() : this.frequencyPenalty,
      presencePenalty:
          presencePenalty != null ? presencePenalty() : this.presencePenalty,
      contextWindowLimit: contextWindowLimit != null
          ? contextWindowLimit()
          : this.contextWindowLimit,
      reasoningEffort: reasoningEffort ?? this.reasoningEffort,
    );
  }

  Map<String, dynamic> toJson() => {
        if (temperature != null) 'temperature': temperature,
        if (topP != null) 'topP': topP,
        if (maxTokens != null) 'maxTokens': maxTokens,
        if (frequencyPenalty != null) 'frequencyPenalty': frequencyPenalty,
        if (presencePenalty != null) 'presencePenalty': presencePenalty,
        if (contextWindowLimit != null) 'contextWindowLimit': contextWindowLimit,
        'reasoningEffort': reasoningEffort,
      };

  String toJsonString() => jsonEncode(toJson());

  factory ModelParameters.fromJson(Map<String, dynamic> json) {
    return ModelParameters(
      temperature: (json['temperature'] as num?)?.toDouble(),
      topP: (json['topP'] as num?)?.toDouble(),
      maxTokens: (json['maxTokens'] as num?)?.toInt(),
      frequencyPenalty: (json['frequencyPenalty'] as num?)?.toDouble(),
      presencePenalty: (json['presencePenalty'] as num?)?.toDouble(),
      contextWindowLimit: (json['contextWindowLimit'] as num?)?.toInt(),
      reasoningEffort: (json['reasoningEffort'] as String?) ?? 'medium',
    );
  }

  factory ModelParameters.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const ModelParameters();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ModelParameters.fromJson(decoded);
      }
    } catch (_) {}
    return const ModelParameters();
  }
}

class AppSettings {
  const AppSettings({
    this.themeOption = AppThemeOption.dark,
    this.defaultSystemPrompt =
        'You are a helpful, accurate, and concise AI assistant.',
    this.defaultParams = const ModelParameters(temperature: 0.7),
    this.showTokenTelemetry = true,
    this.showIdrCurrency = false,
    this.usdToIdrRate = 16200.0,
    this.autoCollapseReasoning = true,
    this.enableHaptics = true,
    this.smartAutoTitle = false,
    this.useMemory = true,
    this.autoExtractMemory = false,
    this.webSearchProvider = 'duckduckgo', // duckduckgo | tavily | brave
    this.defaultModelRef,
    this.onboardingCompleted = false,
  });

  final AppThemeOption themeOption;
  final String defaultSystemPrompt;
  final ModelParameters defaultParams;
  final bool showTokenTelemetry;
  final bool showIdrCurrency;
  final double usdToIdrRate;
  final bool autoCollapseReasoning;
  final bool enableHaptics;
  final bool smartAutoTitle;
  final bool useMemory;
  final bool autoExtractMemory;
  final String webSearchProvider;
  final String? defaultModelRef;
  final bool onboardingCompleted;

  AppSettings copyWith({
    AppThemeOption? themeOption,
    String? defaultSystemPrompt,
    ModelParameters? defaultParams,
    bool? showTokenTelemetry,
    bool? showIdrCurrency,
    double? usdToIdrRate,
    bool? autoCollapseReasoning,
    bool? enableHaptics,
    bool? smartAutoTitle,
    bool? useMemory,
    bool? autoExtractMemory,
    String? webSearchProvider,
    String? Function()? defaultModelRef,
    bool? onboardingCompleted,
  }) {
    return AppSettings(
      themeOption: themeOption ?? this.themeOption,
      defaultSystemPrompt: defaultSystemPrompt ?? this.defaultSystemPrompt,
      defaultParams: defaultParams ?? this.defaultParams,
      showTokenTelemetry: showTokenTelemetry ?? this.showTokenTelemetry,
      showIdrCurrency: showIdrCurrency ?? this.showIdrCurrency,
      usdToIdrRate: usdToIdrRate ?? this.usdToIdrRate,
      autoCollapseReasoning:
          autoCollapseReasoning ?? this.autoCollapseReasoning,
      enableHaptics: enableHaptics ?? this.enableHaptics,
      smartAutoTitle: smartAutoTitle ?? this.smartAutoTitle,
      useMemory: useMemory ?? this.useMemory,
      autoExtractMemory: autoExtractMemory ?? this.autoExtractMemory,
      webSearchProvider: webSearchProvider ?? this.webSearchProvider,
      defaultModelRef:
          defaultModelRef != null ? defaultModelRef() : this.defaultModelRef,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeOption': themeOption.name,
        'defaultSystemPrompt': defaultSystemPrompt,
        'defaultParams': defaultParams.toJson(),
        'showTokenTelemetry': showTokenTelemetry,
        'showIdrCurrency': showIdrCurrency,
        'usdToIdrRate': usdToIdrRate,
        'autoCollapseReasoning': autoCollapseReasoning,
        'enableHaptics': enableHaptics,
        'smartAutoTitle': smartAutoTitle,
        'useMemory': useMemory,
        'autoExtractMemory': autoExtractMemory,
        'webSearchProvider': webSearchProvider,
        'defaultModelRef': defaultModelRef,
        'onboardingCompleted': onboardingCompleted,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      themeOption: AppThemeOption.values.firstWhere(
        (e) => e.name == json['themeOption'],
        orElse: () => AppThemeOption.dark,
      ),
      defaultSystemPrompt: (json['defaultSystemPrompt'] as String?) ??
          'You are a helpful, accurate, and concise AI assistant.',
      defaultParams: json['defaultParams'] is Map<String, dynamic>
          ? ModelParameters.fromJson(
              json['defaultParams'] as Map<String, dynamic>,
            )
          : const ModelParameters(temperature: 0.7),
      showTokenTelemetry: (json['showTokenTelemetry'] as bool?) ?? true,
      showIdrCurrency: (json['showIdrCurrency'] as bool?) ?? false,
      usdToIdrRate: (json['usdToIdrRate'] as num?)?.toDouble() ?? 16200.0,
      autoCollapseReasoning: (json['autoCollapseReasoning'] as bool?) ?? true,
      enableHaptics: (json['enableHaptics'] as bool?) ?? true,
      smartAutoTitle: (json['smartAutoTitle'] as bool?) ?? false,
      useMemory: (json['useMemory'] as bool?) ?? true,
      autoExtractMemory: (json['autoExtractMemory'] as bool?) ?? false,
      webSearchProvider: (json['webSearchProvider'] as String?) ?? 'duckduckgo',
      defaultModelRef: json['defaultModelRef'] as String?,
      onboardingCompleted: (json['onboardingCompleted'] as bool?) ?? false,
    );
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('Must be overridden in ProviderScope');
});

class AppSettingsNotifier extends Notifier<AppSettings> {
  static const _storageKey = 'plugai_settings_v1';

  @override
  AppSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        return AppSettings.fromJson(map);
      }
    } catch (_) {}
    return const AppSettings();
  }

  Future<void> update(AppSettings Function(AppSettings current) updater) async {
    final next = updater(state);
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_storageKey, jsonEncode(next.toJson()));
  }

  Future<void> replaceAll(AppSettings next) async {
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_storageKey, jsonEncode(next.toJson()));
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);
