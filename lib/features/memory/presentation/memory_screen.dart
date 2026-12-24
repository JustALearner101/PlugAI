import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/memory/data/memory_repository.dart';

class MemoryScreen extends ConsumerWidget {
  const MemoryScreen({super.key});

  Future<void> _addMemory(BuildContext context, WidgetRef ref) async {
    final text = await showPlugPromptSheet(
      context,
      title: 'Add Memory',
      subtitle: 'Saved locally and shared across every model you use.',
      hint: 'e.g. I am a Flutter developer who prefers concise answers.',
      confirmLabel: 'Save Memory',
      minLines: 2,
      maxLines: 4,
    );
    if (text != null && text.isNotEmpty) {
      await ref.read(memoryRepositoryProvider).addMemory(content: text);
      if (context.mounted) {
        PlugToast.show(context, 'Memory saved', tone: PlugToastTone.success);
      }
    }
  }

  Future<void> _editMemory(
    BuildContext context,
    WidgetRef ref,
    db.Memory memory,
  ) async {
    final text = await showPlugPromptSheet(
      context,
      title: 'Edit Memory',
      initialValue: memory.content,
      confirmLabel: 'Update',
      minLines: 2,
      maxLines: 4,
    );
    if (text != null && text.isNotEmpty) {
      await ref
          .read(memoryRepositoryProvider)
          .updateMemory(memory.id, content: text);
      if (context.mounted) {
        PlugToast.show(context, 'Memory updated', tone: PlugToastTone.success);
      }
    }
  }

  Future<void> _confirmClearAll(BuildContext context, WidgetRef ref) async {
    final ok = await showPlugConfirmSheet(
      context,
      title: 'Clear All Memories?',
      message: 'This permanently removes all saved facts from this device.',
      confirmLabel: 'Clear All',
      destructive: true,
    );
    if (ok == true) {
      await ref.read(memoryRepositoryProvider).clearAll();
      if (context.mounted) {
        PlugToast.show(context, 'All memories cleared');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final settings = ref.watch(appSettingsProvider);
    final memories = ref.watch(memoriesStreamProvider).value ?? const [];

    return Scaffold(
      appBar: PlugAppBar(
        title: 'Memory',
        actions: [
          if (memories.isNotEmpty)
            PlugCircleIconButton(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Clear all memories',
              onTap: () => _confirmClearAll(context, ref),
            ),
          PlugCircleIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Add memory',
            onTap: () => _addMemory(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          PlugSection(
            title: 'Cross-Model Memory',
            footer:
                'Active memories follow you across OpenRouter, SumoPod, Claude, Gemini, and local Ollama. Temporary chats never use or save memories.',
            children: [
              PlugToggleRow(
                title: 'Use Memory in Chats',
                subtitle: 'Include active facts in your system context',
                value: settings.useMemory,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(useMemory: v)),
              ),
              PlugToggleRow(
                title: 'Auto-Extract Memories',
                subtitle:
                    'Detect new facts in background after replies (uses API)',
                value: settings.autoExtractMemory,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(autoExtractMemory: v)),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (memories.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 18),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Icon(
                      Icons.psychology_outlined,
                      size: 22,
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'No saved memories yet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Add preferences or facts you want every model to remember—or long-press any chat message and tap "Save to Memory".',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 18),
                  PlugButton(
                    label: 'Add First Memory',
                    icon: Icons.add_rounded,
                    onPressed: () => _addMemory(context, ref),
                  ),
                ],
              ),
            )
          else
            PlugSection(
              title: 'Saved Facts (${memories.length})',
              children: memories.map((m) {
                return PlugListRow(
                  title: m.content,
                  subtitle: m.source == 'auto' ? 'Auto-extracted' : 'Manual',
                  onTap: () => _editMemory(context, ref, m),
                  onLongPress: () {
                    showPlugActionSheet(
                      context,
                      title: 'Memory Options',
                      actions: [
                        PlugSheetAction(
                          icon: Icons.edit_outlined,
                          label: 'Edit',
                          onTap: () => _editMemory(context, ref, m),
                        ),
                        PlugSheetAction(
                          icon: Icons.delete_outline_rounded,
                          label: 'Delete',
                          destructive: true,
                          onTap: () => ref
                              .read(memoryRepositoryProvider)
                              .deleteMemory(m.id),
                        ),
                      ],
                    );
                  },
                  trailing: PlugToggle(
                    value: m.isEnabled,
                    onChanged: (v) => ref
                        .read(memoryRepositoryProvider)
                        .updateMemory(m.id, isEnabled: v),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
