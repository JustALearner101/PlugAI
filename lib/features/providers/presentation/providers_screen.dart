import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/chat/presentation/chat_controller.dart';
import 'package:plugai/features/providers/data/provider_repository.dart';
import 'package:plugai/features/providers/domain/llm_types.dart';

class ProvidersScreen extends ConsumerWidget {
  const ProvidersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(providersStreamProvider).value ?? const [];
    final allModels = ref.watch(modelsStreamProvider).value ?? const [];

    return Scaffold(
      appBar: PlugAppBar(
        title: 'Providers & Models',
        actions: [
          PlugCircleIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Add Provider',
            onTap: () => _openPresetPicker(context),
          ),
        ],
      ),
      body: providers.isEmpty
          ? _EmptyProvidersView(onAdd: () => _openPresetPicker(context))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
              itemCount: providers.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                if (index == providers.length) {
                  return PlugButton(
                    label: 'Connect Another Provider',
                    icon: Icons.add_rounded,
                    variant: PlugButtonVariant.secondary,
                    expand: true,
                    onPressed: () => _openPresetPicker(context),
                  );
                }
                final provider = providers[index];
                final providerModels =
                    allModels.where((m) => m.providerId == provider.id).toList();
                return _ProviderCard(
                  provider: provider,
                  models: providerModels,
                  onEdit: () => showProviderEditorSheet(
                    context,
                    existing: provider,
                  ),
                );
              },
            ),
    );
  }

  void _openPresetPicker(BuildContext context) {
    showPlugSheet<void>(
      context: context,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.80,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add AI Provider',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Choose a preset or connect any OpenAI-compatible server.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: ctx.colors.borderSubtle),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: PlugSection(
                  children: ProviderPresets.all.map((preset) {
                    return PlugListRow(
                      leadingIcon: preset.isLocal
                          ? Icons.computer_rounded
                          : Icons.cloud_outlined,
                      title: preset.name,
                      subtitle: preset.subtitle,
                      showChevron: true,
                      onTap: () {
                        Navigator.pop(ctx);
                        showProviderEditorSheet(context, preset: preset);
                      },
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyProvidersView extends StatelessWidget {
  const _EmptyProvidersView({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: c.surface,
                shape: BoxShape.circle,
                border: Border.all(color: c.borderSubtle),
              ),
              child: Icon(Icons.key_outlined, size: 24, color: c.textSecondary),
            ),
            const SizedBox(height: 16),
            Text(
              'No Providers Connected',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Bring your own API key from OpenRouter, SumoPod, OpenAI, Anthropic, Gemini, Groq, DeepSeek, or local Ollama.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 22),
            PlugButton(
              label: 'Add First Provider',
              icon: Icons.add_rounded,
              onPressed: onAdd,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProviderCard extends ConsumerStatefulWidget {
  const _ProviderCard({
    required this.provider,
    required this.models,
    required this.onEdit,
  });

  final db.Provider provider;
  final List<db.Model> models;
  final VoidCallback onEdit;

  @override
  ConsumerState<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends ConsumerState<_ProviderCard> {
  bool _refreshing = false;
  bool _expanded = false;

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      final fetched = await ref
          .read(providerRepositoryProvider)
          .refreshModelsForProvider(widget.provider.id);
      if (!mounted) return;
      PlugToast.show(
        context,
        'Synced ${fetched.length} models',
        tone: PlugToastTone.success,
      );
    } on AppFailure catch (f) {
      if (!mounted) return;
      PlugToast.show(
        context,
        '${f.userFriendlyTitle}: ${f.message}',
        tone: PlugToastTone.danger,
        duration: const Duration(seconds: 3),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _openManualModelSheet() {
    final idCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    var vision = false;
    var reasoning = false;

    showPlugSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final inset = MediaQuery.viewInsetsOf(ctx).bottom;
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + inset),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Add Manual Model',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 14),
                    PlugTextField(
                      controller: idCtrl,
                      label: 'Model ID',
                      hint: 'e.g. deepseek/deepseek-r1 or llama3.2:latest',
                      autofocus: true,
                      monospace: true,
                    ),
                    const SizedBox(height: 12),
                    PlugTextField(
                      controller: nameCtrl,
                      label: 'Display Name (optional)',
                      hint: 'Shown in Model Switcher',
                    ),
                    const SizedBox(height: 14),
                    PlugSection(
                      children: [
                        PlugToggleRow(
                          title: 'Supports Vision (Images)',
                          value: vision,
                          onChanged: (v) => setLocal(() => vision = v),
                        ),
                        PlugToggleRow(
                          title: 'Supports Reasoning / Thinking',
                          value: reasoning,
                          onChanged: (v) => setLocal(() => reasoning = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: PlugButton(
                            label: 'Cancel',
                            variant: PlugButtonVariant.secondary,
                            expand: true,
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PlugButton(
                            label: 'Add Model',
                            expand: true,
                            onPressed: () async {
                              final modelId = idCtrl.text.trim();
                              if (modelId.isEmpty) return;
                              final added = await ref
                                  .read(providerRepositoryProvider)
                                  .addManualModel(
                                    providerId: widget.provider.id,
                                    modelId: modelId,
                                    displayName: nameCtrl.text.trim(),
                                    supportsVision: vision,
                                    supportsReasoning: reasoning,
                                  );
                              if (ref.read(draftModelRefProvider) == null) {
                                ref
                                    .read(draftModelRefProvider.notifier)
                                    .setModel(added.id);
                              }
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                              if (mounted) {
                                PlugToast.show(
                                  context,
                                  'Added ${added.displayName}',
                                  tone: PlugToastTone.success,
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openModelMetadataSheet(db.Model model) {
    var vision = model.supportsVision;
    var reasoning = model.supportsReasoning;
    final inPriceCtrl = TextEditingController(
      text: model.inputPricePer1M?.toString() ?? '',
    );
    final outPriceCtrl = TextEditingController(
      text: model.outputPricePer1M?.toString() ?? '',
    );

    showPlugSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final inset = MediaQuery.viewInsetsOf(ctx).bottom;
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + inset),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      model.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    Text(
                      model.modelId,
                      style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                    ),
                    const SizedBox(height: 14),
                    PlugSection(
                      children: [
                        PlugToggleRow(
                          title: 'Vision capable',
                          value: vision,
                          onChanged: (v) => setLocal(() => vision = v),
                        ),
                        PlugToggleRow(
                          title: 'Reasoning / Thinking',
                          value: reasoning,
                          onChanged: (v) => setLocal(() => reasoning = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: PlugTextField(
                            controller: inPriceCtrl,
                            label: r'Input ($/1M tok)',
                            hint: '0.50',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            monospace: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PlugTextField(
                            controller: outPriceCtrl,
                            label: r'Output ($/1M tok)',
                            hint: '1.50',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            monospace: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        PlugButton(
                          label: 'Remove',
                          variant: PlugButtonVariant.destructive,
                          onPressed: () {
                            ref
                                .read(providerRepositoryProvider)
                                .deleteModel(model.id);
                            Navigator.pop(ctx);
                          },
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PlugButton(
                            label: 'Save Changes',
                            expand: true,
                            onPressed: () async {
                              await ref
                                  .read(providerRepositoryProvider)
                                  .updateModelMetadata(
                                    model.id,
                                    supportsVision: vision,
                                    supportsReasoning: reasoning,
                                    inputPricePer1M:
                                        double.tryParse(inPriceCtrl.text.trim()),
                                    outputPricePer1M: double.tryParse(
                                      outPriceCtrl.text.trim(),
                                    ),
                                  );
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                              if (mounted) {
                                PlugToast.show(
                                  context,
                                  'Model metadata updated',
                                  tone: PlugToastTone.success,
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final adapterLabel =
        ProviderAdapterType.fromDb(widget.provider.adapterType).label;
    final displayedModels =
        _expanded ? widget.models : widget.models.take(4).toList();

    return PlugSection(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.provider.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$adapterLabel · ${widget.provider.baseUrl}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PlugCircleIconButton(
                icon: Icons.sync_rounded,
                tooltip: 'Refresh models',
                size: 34,
                iconSize: 17,
                isLoading: _refreshing,
                onTap: _refresh,
              ),
              const SizedBox(width: 6),
              PlugCircleIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'Edit provider',
                size: 34,
                iconSize: 17,
                onTap: widget.onEdit,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
          child: Row(
            children: [
              Text(
                '${widget.models.length} models',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const Spacer(),
              PlugButton(
                label: 'Manual ID',
                icon: Icons.add_rounded,
                variant: PlugButtonVariant.ghost,
                compact: true,
                onPressed: _openManualModelSheet,
              ),
            ],
          ),
        ),
        for (final m in displayedModels)
          PlugListRow(
            title: m.displayName,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            onTap: () => _openModelMetadataSheet(m),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.supportsVision)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.visibility_outlined,
                      size: 14,
                      color: c.textTertiary,
                    ),
                  ),
                if (m.supportsReasoning)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.psychology_alt_outlined,
                      size: 14,
                      color: c.textTertiary,
                    ),
                  ),
                GestureDetector(
                  onTap: () => ref
                      .read(providerRepositoryProvider)
                      .toggleFavoriteModel(m.id, !m.isFavorite),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      m.isFavorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 18,
                      color: m.isFavorite ? c.accentWarm : c.textTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (widget.models.length > 4)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: PlugButton(
                label: _expanded
                    ? 'Show fewer'
                    : 'Show all ${widget.models.length} models',
                variant: PlugButtonVariant.ghost,
                compact: true,
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
            ),
          ),
      ],
    );
  }
}

Future<bool?> showProviderEditorSheet(
  BuildContext context, {
  ProviderPreset? preset,
  db.Provider? existing,
}) {
  return showPlugSheet<bool>(
    context: context,
    builder: (_) => _ProviderEditorSheet(preset: preset, existing: existing),
  );
}

class _ProviderEditorSheet extends ConsumerStatefulWidget {
  const _ProviderEditorSheet({this.preset, this.existing});

  final ProviderPreset? preset;
  final db.Provider? existing;

  @override
  ConsumerState<_ProviderEditorSheet> createState() =>
      _ProviderEditorSheetState();
}

class _ProviderEditorSheetState extends ConsumerState<_ProviderEditorSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _baseUrlCtrl;
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _headersCtrl;
  late ProviderAdapterType _adapterType;

  bool _obscureKey = true;
  bool _testing = false;
  bool _saving = false;
  ConnectionTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final p = widget.preset;

    _nameCtrl = TextEditingController(text: e?.name ?? p?.name ?? '');
    _baseUrlCtrl = TextEditingController(text: e?.baseUrl ?? p?.baseUrl ?? '');
    _apiKeyCtrl = TextEditingController();
    _adapterType = e != null
        ? ProviderAdapterType.fromDb(e.adapterType)
        : (p?.adapterType ?? ProviderAdapterType.openaiCompat);

    final defaultHeaders = e != null
        ? e.customHeadersJson
        : (p != null && p.defaultHeaders.isNotEmpty
            ? const JsonEncoder.withIndent('  ').convert(p.defaultHeaders)
            : '{}');
    _headersCtrl = TextEditingController(text: defaultHeaders);

    if (e != null) {
      ref.read(providerRepositoryProvider).readApiKey(e.apiKeyRef).then((val) {
        if (mounted && val != null && val.isNotEmpty) {
          _apiKeyCtrl.text = val;
        }
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _headersCtrl.dispose();
    super.dispose();
  }

  Map<String, String> _parseHeaders() {
    final raw = _headersCtrl.text.trim();
    if (raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return const {};
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final res =
          await ref.read(providerRepositoryProvider).testUnsavedProvider(
                name: _nameCtrl.text.trim(),
                adapterType: _adapterType,
                baseUrl: _baseUrlCtrl.text.trim(),
                apiKey: _apiKeyCtrl.text.trim(),
                customHeaders: _parseHeaders(),
              );
      if (mounted) setState(() => _testResult = res);
    } on AppFailure catch (f) {
      if (mounted) {
        setState(
          () => _testResult = ConnectionTestResult(
            isSuccess: false,
            latencyMs: 0,
            failure: f,
            message: f.message,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final url = _baseUrlCtrl.text.trim();
    if (name.isEmpty || url.isEmpty) return;

    setState(() => _saving = true);
    try {
      var discovered = _testResult?.models;
      if (discovered == null || discovered.isEmpty) {
        try {
          final res =
              await ref.read(providerRepositoryProvider).testUnsavedProvider(
                    name: name,
                    adapterType: _adapterType,
                    baseUrl: url,
                    apiKey: _apiKeyCtrl.text.trim(),
                    customHeaders: _parseHeaders(),
                  );
          if (res.isSuccess) discovered = res.models;
        } catch (_) {}
      }

      final saved = await ref.read(providerRepositoryProvider).saveProvider(
            existingId: widget.existing?.id,
            name: name,
            adapterType: _adapterType,
            baseUrl: url,
            apiKey: _apiKeyCtrl.text.trim(),
            customHeaders: _parseHeaders(),
            discoveredModels: discovered,
          );

      if (discovered != null &&
          discovered.isNotEmpty &&
          ref.read(draftModelRefProvider) == null) {
        final firstRef =
            ProviderRepository.compositeModelId(saved.id, discovered.first.modelId);
        ref.read(draftModelRefProvider.notifier).setModel(firstRef);
        await ref.read(appSettingsProvider.notifier).update(
              (s) => s.copyWith(
                defaultModelRef: () => firstRef,
                onboardingCompleted: true,
              ),
            );
      }

      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (f) {
      if (mounted) {
        setState(
          () => _testResult = ConnectionTestResult(
            isSuccess: false,
            latencyMs: 0,
            failure: f,
            message: f.message,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showPlugConfirmSheet(
      context,
      title: 'Delete Provider?',
      message:
          'This removes "${widget.existing!.name}", its cached models, and its encrypted API key from this device.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed == true) {
      await ref
          .read(providerRepositoryProvider)
          .deleteProvider(widget.existing!.id);
      if (mounted) Navigator.pop(context, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing != null
                          ? 'Edit Provider'
                          : (widget.preset?.name ?? 'Configure Provider'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (widget.existing != null)
                    PlugCircleIconButton(
                      icon: Icons.delete_outline_rounded,
                      color: c.danger,
                      size: 36,
                      iconSize: 18,
                      tooltip: 'Delete provider',
                      onTap: _confirmDelete,
                    ),
                ],
              ),
              const SizedBox(height: 16),

              PlugTextField(
                controller: _nameCtrl,
                label: 'Provider Name',
                hint: 'e.g. OpenRouter or SumoPod AI',
              ),
              const SizedBox(height: 14),

              PlugSelectField<ProviderAdapterType>(
                label: 'API Protocol',
                sheetTitle: 'Select API Protocol',
                value: _adapterType,
                options: ProviderAdapterType.values
                    .map(
                      (t) => PlugSelectOption(value: t, label: t.label),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _adapterType = v),
              ),
              const SizedBox(height: 14),

              PlugTextField(
                controller: _baseUrlCtrl,
                label: 'Base URL',
                hint: 'https://openrouter.ai/api/v1',
                keyboardType: TextInputType.url,
                monospace: true,
              ),
              const SizedBox(height: 14),

              PlugTextField(
                controller: _apiKeyCtrl,
                label: 'API Key',
                hint: widget.preset?.apiKeyHint ?? 'sk-...',
                helperText: 'Encrypted on-device via Android Keystore / iOS Keychain.',
                obscureText: _obscureKey,
                autocorrect: false,
                enableSuggestions: false,
                monospace: true,
                suffix: IconButton(
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                    color: c.textSecondary,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
              const SizedBox(height: 14),

              PlugCollapsibleSection(
                title: 'Custom HTTP Headers',
                subtitle: 'Optional JSON map (e.g. HTTP-Referer, X-Title)',
                child: PlugTextField(
                  controller: _headersCtrl,
                  hint: '{"X-Custom-Header": "value"}',
                  minLines: 2,
                  maxLines: 4,
                  monospace: true,
                ),
              ),

              if (_testResult != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: (_testResult!.isSuccess ? c.success : c.danger)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (_testResult!.isSuccess ? c.success : c.danger)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _testResult!.isSuccess
                            ? Icons.check_circle_outline_rounded
                            : Icons.error_outline_rounded,
                        size: 18,
                        color: _testResult!.isSuccess ? c.success : c.danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _testResult!.message ?? '',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: _testResult!.isSuccess ? c.success : c.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: PlugButton(
                      label: 'Test & Fetch',
                      variant: PlugButtonVariant.secondary,
                      isLoading: _testing,
                      expand: true,
                      onPressed: _testing ? null : _testConnection,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PlugButton(
                      label: 'Save Provider',
                      isLoading: _saving,
                      expand: true,
                      onPressed: _saving ? null : _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
