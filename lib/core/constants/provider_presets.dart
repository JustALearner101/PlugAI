enum ProviderAdapterType {
  openaiCompat('openai_compat', 'OpenAI-Compatible'),
  anthropic('anthropic', 'Anthropic Native'),
  gemini('gemini', 'Google Gemini Native');

  const ProviderAdapterType(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static ProviderAdapterType fromDb(String value) {
    return ProviderAdapterType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ProviderAdapterType.openaiCompat,
    );
  }
}

class ProviderPreset {
  const ProviderPreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.adapterType,
    required this.baseUrl,
    required this.requiresApiKey,
    this.apiKeyHint = 'sk-...',
    this.defaultHeaders = const {},
    this.isLocal = false,
  });

  final String id;
  final String name;
  final String subtitle;
  final ProviderAdapterType adapterType;
  final String baseUrl;
  final bool requiresApiKey;
  final String apiKeyHint;
  final Map<String, String> defaultHeaders;
  final bool isLocal;
}

class ProviderPresets {
  ProviderPresets._();

  static const List<ProviderPreset> all = [
    ProviderPreset(
      id: 'openrouter',
      name: 'OpenRouter',
      subtitle: '300+ open-source & frontier models in one key',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://openrouter.ai/api/v1',
      requiresApiKey: true,
      apiKeyHint: 'sk-or-v1-...',
      defaultHeaders: {
        'HTTP-Referer': 'https://plugai.app',
        'X-Title': 'PlugAI',
      },
    ),
    ProviderPreset(
      id: 'sumopod',
      name: 'SumoPod AI',
      subtitle: 'GPT-4o, Claude, DeepSeek & more via SumoPod',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://ai.sumopod.com/v1',
      requiresApiKey: true,
      apiKeyHint: 'sk-...',
    ),
    ProviderPreset(
      id: 'openai',
      name: 'OpenAI',
      subtitle: 'GPT-4o, o3, o4-mini & frontier models',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://api.openai.com/v1',
      requiresApiKey: true,
      apiKeyHint: 'sk-proj-...',
    ),
    ProviderPreset(
      id: 'anthropic',
      name: 'Anthropic',
      subtitle: 'Claude models with Extended Thinking',
      adapterType: ProviderAdapterType.anthropic,
      baseUrl: 'https://api.anthropic.com',
      requiresApiKey: true,
      apiKeyHint: 'sk-ant-...',
    ),
    ProviderPreset(
      id: 'gemini',
      name: 'Google Gemini',
      subtitle: 'Gemini 2.5 Pro / Flash with native thinking',
      adapterType: ProviderAdapterType.gemini,
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      requiresApiKey: true,
      apiKeyHint: 'AIza...',
    ),
    ProviderPreset(
      id: 'deepseek',
      name: 'DeepSeek',
      subtitle: 'DeepSeek-V3 & DeepSeek-R1 reasoning',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://api.deepseek.com/v1',
      requiresApiKey: true,
      apiKeyHint: 'sk-...',
    ),
    ProviderPreset(
      id: 'groq',
      name: 'Groq',
      subtitle: 'Ultra-fast Llama, Qwen & DeepSeek inference',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://api.groq.com/openai/v1',
      requiresApiKey: true,
      apiKeyHint: 'gsk_...',
    ),
    ProviderPreset(
      id: 'together',
      name: 'Together AI',
      subtitle: 'Open-source model hosting & fine-tunes',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://api.together.xyz/v1',
      requiresApiKey: true,
      apiKeyHint: 'tgp_v1_...',
    ),
    ProviderPreset(
      id: 'fireworks',
      name: 'Fireworks AI',
      subtitle: 'Fast open-weights inference API',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://api.fireworks.ai/inference/v1',
      requiresApiKey: true,
      apiKeyHint: 'fw_...',
    ),
    ProviderPreset(
      id: 'ollama',
      name: 'Ollama (Local)',
      subtitle: 'Self-hosted models on your PC / LAN',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'http://192.168.1.100:11434/v1',
      requiresApiKey: false,
      apiKeyHint: 'Optional (leave blank for local Ollama)',
      isLocal: true,
    ),
    ProviderPreset(
      id: 'lmstudio',
      name: 'LM Studio (Local)',
      subtitle: 'Local OpenAI-compatible server on LAN',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'http://192.168.1.100:1234/v1',
      requiresApiKey: false,
      apiKeyHint: 'Optional (lm-studio)',
      isLocal: true,
    ),
    ProviderPreset(
      id: 'custom',
      name: 'Custom OpenAI-Compatible',
      subtitle: 'vLLM, LiteLLM, Azure proxy, or any /v1 server',
      adapterType: ProviderAdapterType.openaiCompat,
      baseUrl: 'https://',
      requiresApiKey: false,
      apiKeyHint: 'Bearer token (if required)',
    ),
  ];

  static const Set<String> supportedTextExtensions = {
    'txt', 'md', 'markdown', 'json', 'yaml', 'yml', 'csv', 'tsv', 'xml',
    'html', 'htm', 'css', 'scss', 'js', 'jsx', 'ts', 'tsx', 'dart', 'py',
    'kt', 'kts', 'java', 'swift', 'go', 'rs', 'c', 'h', 'cpp', 'hpp', 'cs',
    'rb', 'php', 'sql', 'sh', 'bash', 'zsh', 'toml', 'ini', 'cfg', 'conf',
    'log', 'graphql', 'proto', 'dockerfile', 'makefile', 'env',
  };
}
