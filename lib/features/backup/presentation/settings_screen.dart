import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:plugai/core/security/secure_storage_service.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/features/backup/data/backup_service.dart';
import 'package:plugai/features/chat/data/chat_repository.dart';
import 'package:plugai/features/search/data/web_search_service.dart';
import 'package:share_plus/share_plus.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  Future<void> _exportJsonBackup() async {
    setState(() => _busy = true);
    try {
      final settings = ref.read(appSettingsProvider);
      final jsonStr =
          await ref.read(backupServiceProvider).exportFullJson(settings);
      final dir = await getTemporaryDirectory();
      final date = DateTime.now().toIso8601String().split('T').first;
      final file = File(p.join(dir.path, 'plugai_backup_$date.json'));
      await file.writeAsString(jsonStr);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'PlugAI Local Backup ($date)',
        ),
      );
    } catch (e) {
      if (mounted) {
        PlugToast.show(context, 'Export failed: $e', tone: PlugToastTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importJsonBackup() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (files.isEmpty) return;
      final path = files.first.path;
      if (path == null || !mounted) return;

      final mode = await showPlugSelectSheet<ImportMode>(
        context,
        title: 'Choose Import Mode',
        selectedValue: ImportMode.merge,
        options: const [
          PlugSelectOption(
            value: ImportMode.merge,
            label: 'Merge with existing data',
            subtitle: 'Keeps current chats and adds missing ones from backup',
          ),
          PlugSelectOption(
            value: ImportMode.replace,
            label: 'Replace local data',
            subtitle: 'Overwrites local chats & personas (API keys stay safe)',
          ),
        ],
      );
      if (mode == null) return;

      setState(() => _busy = true);
      final raw = await File(path).readAsString();
      final (summary, importedSettings) = await ref
          .read(backupServiceProvider)
          .importFullJson(raw, mode: mode);
      if (importedSettings != null && mode == ImportMode.replace) {
        await ref.read(appSettingsProvider.notifier).replaceAll(importedSettings);
      }
      if (mounted) {
        PlugToast.show(
          context,
          'Imported ${summary.conversationsImported} chats & ${summary.messagesImported} messages',
          tone: PlugToastTone.success,
        );
      }
    } catch (e) {
      if (mounted) {
        PlugToast.show(context, 'Import failed: $e', tone: PlugToastTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editIdrRate(AppSettings settings) async {
    final result = await showPlugPromptSheet(
      context,
      title: 'USD to IDR Rate',
      subtitle: 'Used to estimate API costs in Indonesian Rupiah.',
      initialValue: settings.usdToIdrRate.toStringAsFixed(0),
      prefixText: 'Rp ',
      keyboardType: TextInputType.number,
      confirmLabel: 'Save Rate',
    );
    if (result == null) return;
    final rate = double.tryParse(result);
    if (rate != null && rate > 0) {
      await ref
          .read(appSettingsProvider.notifier)
          .update((s) => s.copyWith(usdToIdrRate: rate));
      if (mounted) {
        PlugToast.show(
          context,
          'Updated rate to Rp ${rate.toStringAsFixed(0)} / USD',
          tone: PlugToastTone.success,
        );
      }
    }
  }

  Future<void> _editSearchApiKey(WebSearchProviderType provider) async {
    final existing =
        await ref.read(apiKeyVaultProvider).readKey(provider.vaultKeyRef) ?? '';
    if (!mounted) return;
    final key = await showPlugPromptSheet(
      context,
      title: '${provider.label} Key',
      subtitle: 'Saved encrypted in device hardware keystore.',
      initialValue: existing,
      hint: provider == WebSearchProviderType.tavily ? 'tvly-...' : 'BSA...',
      confirmLabel: 'Save Key',
    );
    if (key == null) return;
    await ref.read(apiKeyVaultProvider).writeKey(provider.vaultKeyRef, key);
    if (mounted) {
      PlugToast.show(
        context,
        key.isEmpty ? 'Search API key cleared' : 'Search API key saved',
        tone: PlugToastTone.success,
      );
    }
  }

  void _showArchivedChatsSheet() {
    showPlugSheet<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final c = ctx.colors;
          final archived =
              ref.watch(archivedConversationsStreamProvider).value ?? const [];
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
                    child: Text(
                      'Archived Conversations',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                  ),
                  if (archived.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'No archived conversations.',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 380),
                      child: SingleChildScrollView(
                        child: PlugSection(
                          children: archived.map((conv) {
                            return PlugListRow(
                              title: conv.title,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  PlugCircleIconButton(
                                    icon: Icons.unarchive_outlined,
                                    tooltip: 'Unarchive',
                                    size: 32,
                                    iconSize: 16,
                                    onTap: () {
                                      ref
                                          .read(chatRepositoryProvider)
                                          .updateConversation(
                                            conv.id,
                                            isArchived: false,
                                          );
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  PlugCircleIconButton(
                                    icon: Icons.delete_outline_rounded,
                                    tooltip: 'Delete permanently',
                                    size: 32,
                                    iconSize: 16,
                                    color: c.danger,
                                    onTap: () {
                                      ref
                                          .read(chatRepositoryProvider)
                                          .deleteConversation(conv.id);
                                    },
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                ],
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
    final settings = ref.watch(appSettingsProvider);

    return Scaffold(
      appBar: const PlugAppBar(title: 'Settings'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          PlugSection(
            title: 'Appearance',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Theme',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 10),
                    PlugSegmentedControl<AppThemeOption>(
                      value: settings.themeOption,
                      options: const [
                        PlugSegmentOption(
                          value: AppThemeOption.light,
                          label: 'Light',
                        ),
                        PlugSegmentOption(
                          value: AppThemeOption.dark,
                          label: 'Dark',
                        ),
                        PlugSegmentOption(
                          value: AppThemeOption.amoled,
                          label: 'AMOLED',
                        ),
                        PlugSegmentOption(
                          value: AppThemeOption.system,
                          label: 'Auto',
                        ),
                      ],
                      onChanged: (opt) {
                        ref.read(appSettingsProvider.notifier).update(
                              (s) => s.copyWith(themeOption: opt),
                            );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          PlugSection(
            title: 'Chat Experience',
            children: [
              PlugToggleRow(
                title: 'Token & Cost Telemetry',
                subtitle: 'Show tokens, tok/s, and estimated cost under replies',
                value: settings.showTokenTelemetry,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(showTokenTelemetry: v)),
              ),
              PlugToggleRow(
                title: 'Display Costs in IDR (Rp)',
                subtitle:
                    'Rate: Rp ${settings.usdToIdrRate.toStringAsFixed(0)} / USD',
                value: settings.showIdrCurrency,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(showIdrCurrency: v)),
                secondaryAction: PlugCircleIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit USD/IDR rate',
                  size: 30,
                  iconSize: 14,
                  onTap: () => _editIdrRate(settings),
                ),
              ),
              PlugToggleRow(
                title: 'Auto-Collapse Reasoning',
                subtitle: 'Fold thinking block once the final answer begins',
                value: settings.autoCollapseReasoning,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(autoCollapseReasoning: v)),
              ),
              PlugToggleRow(
                title: 'Smart Auto-Title',
                subtitle: 'Use active model to summarize chat titles (uses API)',
                value: settings.smartAutoTitle,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(smartAutoTitle: v)),
              ),
              PlugToggleRow(
                title: 'Haptic Feedback',
                value: settings.enableHaptics,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(enableHaptics: v)),
              ),
            ],
          ),

          const SizedBox(height: 22),

          PlugSection(
            title: 'Web Search Grounding',
            footer:
                'DuckDuckGo works immediately with zero API key. For richer citations, plug in your own Tavily or Brave Search API key.',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: PlugSelectField<WebSearchProviderType>(
                  label: 'Search Engine',
                  sheetTitle: 'Web Search Engine',
                  value: WebSearchProviderType.fromId(settings.webSearchProvider),
                  options: WebSearchProviderType.values
                      .map(
                        (e) => PlugSelectOption(value: e, label: e.label),
                      )
                      .toList(),
                  onChanged: (picked) async {
                    await ref.read(appSettingsProvider.notifier).update(
                          (s) => s.copyWith(webSearchProvider: picked.id),
                        );
                    if (picked.requiresApiKey && mounted) {
                      final hasKey = await ref
                          .read(apiKeyVaultProvider)
                          .hasKey(picked.vaultKeyRef);
                      if (!hasKey && mounted) {
                        await _editSearchApiKey(picked);
                      }
                    }
                  },
                ),
              ),
              if (WebSearchProviderType.fromId(settings.webSearchProvider)
                  .requiresApiKey)
                PlugListRow(
                  leadingIcon: Icons.key_outlined,
                  title:
                      'Configure ${WebSearchProviderType.fromId(settings.webSearchProvider).label} Key',
                  subtitle: 'Stored encrypted in device keystore',
                  showChevron: true,
                  onTap: () => _editSearchApiKey(
                    WebSearchProviderType.fromId(settings.webSearchProvider),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 22),

          PlugSection(
            title: 'Data & Backup',
            footer:
                'Full JSON backups include chats, branches, personas, and model metadata. API keys are never exported.',
            children: [
              PlugListRow(
                leadingIcon: Icons.archive_outlined,
                title: 'Archived Conversations',
                showChevron: true,
                onTap: _showArchivedChatsSheet,
              ),
              PlugListRow(
                leadingIcon: Icons.upload_file_outlined,
                title: 'Export Full Backup (.json)',
                subtitle: 'Save or share a portable local snapshot',
                showChevron: true,
                enabled: !_busy,
                onTap: _exportJsonBackup,
              ),
              PlugListRow(
                leadingIcon: Icons.download_outlined,
                title: 'Import Backup (.json)',
                subtitle: 'Merge or restore from a PlugAI backup file',
                showChevron: true,
                enabled: !_busy,
                onTap: _importJsonBackup,
              ),
            ],
          ),

          const SizedBox(height: 28),
          Center(
            child: Text(
              'PlugAI v1.1.0 · Local-First BYOK Client\nZero telemetry · Hardware-backed keystore',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: c.textTertiary, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
