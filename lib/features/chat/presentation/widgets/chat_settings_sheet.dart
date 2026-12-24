import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/backup/data/backup_service.dart';
import 'package:plugai/features/chat/data/chat_repository.dart';
import 'package:share_plus/share_plus.dart';

class ChatSettingsSheet extends ConsumerStatefulWidget {
  const ChatSettingsSheet({
    super.key,
    required this.conversation,
  });

  final db.Conversation? conversation;

  @override
  ConsumerState<ChatSettingsSheet> createState() => _ChatSettingsSheetState();
}

class _ChatSettingsSheetState extends ConsumerState<ChatSettingsSheet> {
  late TextEditingController _systemPromptCtrl;
  late TextEditingController _maxTokensCtrl;
  late double _temperature;
  late double _topP;
  late double _freqPenalty;
  late double _presPenalty;
  int? _contextWindow;
  String _reasoningEffort = 'medium';

  @override
  void initState() {
    super.initState();
    final settings = ref.read(appSettingsProvider);
    final conv = widget.conversation;
    final params = conv?.paramsOverrideJson != null
        ? ModelParameters.fromJsonString(conv!.paramsOverrideJson)
        : settings.defaultParams;

    _systemPromptCtrl = TextEditingController(
      text: conv?.systemPromptOverride ?? settings.defaultSystemPrompt,
    );
    _maxTokensCtrl = TextEditingController(
      text: params.maxTokens?.toString() ?? '',
    );
    _temperature = params.temperature ?? 0.7;
    _topP = params.topP ?? 1.0;
    _freqPenalty = params.frequencyPenalty ?? 0.0;
    _presPenalty = params.presencePenalty ?? 0.0;
    _contextWindow = params.contextWindowLimit;
    _reasoningEffort = params.reasoningEffort;
  }

  @override
  void dispose() {
    _systemPromptCtrl.dispose();
    _maxTokensCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final maxTok = int.tryParse(_maxTokensCtrl.text.trim());
    final params = ModelParameters(
      temperature: double.parse(_temperature.toStringAsFixed(2)),
      topP: double.parse(_topP.toStringAsFixed(2)),
      maxTokens: (maxTok != null && maxTok > 0) ? maxTok : null,
      frequencyPenalty: double.parse(_freqPenalty.toStringAsFixed(2)),
      presencePenalty: double.parse(_presPenalty.toStringAsFixed(2)),
      contextWindowLimit: _contextWindow,
      reasoningEffort: _reasoningEffort,
    );

    final conv = widget.conversation;
    if (conv != null) {
      await ref.read(chatRepositoryProvider).updateConversation(
            conv.id,
            systemPromptOverride: () => _systemPromptCtrl.text.trim(),
            paramsOverrideJson: () => params.toJsonString(),
          );
    } else {
      await ref.read(appSettingsProvider.notifier).update(
            (s) => s.copyWith(
              defaultSystemPrompt: _systemPromptCtrl.text.trim(),
              defaultParams: params,
            ),
          );
    }

    if (mounted) {
      Navigator.pop(context);
      PlugToast.show(
        context,
        conv != null
            ? 'Saved parameters for this chat'
            : 'Updated global default parameters',
        tone: PlugToastTone.success,
      );
    }
  }

  Future<void> _exportMarkdown() async {
    final conv = widget.conversation;
    if (conv == null) return;
    final md = await ref
        .read(backupServiceProvider)
        .exportConversationToMarkdown(conv.id);
    final dir = await getTemporaryDirectory();
    final safeName = conv.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final file = File(
      p.join(dir.path, '${safeName.isEmpty ? 'chat' : safeName}.md'),
    );
    await file.writeAsString(md);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: conv.title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final conv = widget.conversation;

    return FractionallySizedBox(
      heightFactor: 0.86,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 14, 12),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Advanced Parameters',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      conv != null
                          ? 'Overrides for this conversation'
                          : 'Global defaults for new chats',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
                const Spacer(),
                PlugButton(
                  label: 'Reset',
                  variant: PlugButtonVariant.ghost,
                  compact: true,
                  onPressed: () {
                    setState(() {
                      _temperature = 0.7;
                      _topP = 1.0;
                      _freqPenalty = 0.0;
                      _presPenalty = 0.0;
                      _maxTokensCtrl.clear();
                      _contextWindow = null;
                      _reasoningEffort = 'medium';
                    });
                  },
                ),
              ],
            ),
          ),
          Divider(height: 1, color: c.borderSubtle),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                PlugTextField(
                  controller: _systemPromptCtrl,
                  label: 'System Prompt',
                  hint: 'Define how the model should behave…',
                  minLines: 3,
                  maxLines: 6,
                ),
                const SizedBox(height: 20),

                Text(
                  'Reasoning Effort',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                PlugSegmentedControl<String>(
                  value: _reasoningEffort,
                  options: const [
                    PlugSegmentOption(value: 'off', label: 'Off'),
                    PlugSegmentOption(value: 'low', label: 'Low'),
                    PlugSegmentOption(value: 'medium', label: 'Medium'),
                    PlugSegmentOption(value: 'high', label: 'High'),
                  ],
                  onChanged: (v) => setState(() => _reasoningEffort = v),
                ),
                const SizedBox(height: 20),

                Text(
                  'Context History Window',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Limit how many recent messages are sent to save API tokens.',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 8),
                PlugSegmentedControl<int?>(
                  value: _contextWindow,
                  options: const [
                    PlugSegmentOption(value: null, label: 'All'),
                    PlugSegmentOption(value: 10, label: 'Last 10'),
                    PlugSegmentOption(value: 20, label: 'Last 20'),
                    PlugSegmentOption(value: 40, label: 'Last 40'),
                  ],
                  onChanged: (v) => setState(() => _contextWindow = v),
                ),
                const SizedBox(height: 22),

                PlugSlider(
                  label: 'Temperature',
                  value: _temperature,
                  min: 0.0,
                  max: 2.0,
                  divisions: 40,
                  hint: 'Higher = more creative, lower = more deterministic',
                  onChanged: (v) => setState(() => _temperature = v),
                ),
                PlugSlider(
                  label: 'Top-P',
                  value: _topP,
                  min: 0.05,
                  max: 1.0,
                  divisions: 19,
                  onChanged: (v) => setState(() => _topP = v),
                ),
                PlugSlider(
                  label: 'Frequency Penalty',
                  value: _freqPenalty,
                  min: -2.0,
                  max: 2.0,
                  divisions: 40,
                  onChanged: (v) => setState(() => _freqPenalty = v),
                ),
                PlugSlider(
                  label: 'Presence Penalty',
                  value: _presPenalty,
                  min: -2.0,
                  max: 2.0,
                  divisions: 40,
                  onChanged: (v) => setState(() => _presPenalty = v),
                ),
                const SizedBox(height: 6),

                PlugTextField(
                  controller: _maxTokensCtrl,
                  label: 'Max Output Tokens (optional)',
                  hint: 'Provider default (e.g. 4096)',
                  keyboardType: TextInputType.number,
                  monospace: true,
                ),

                if (conv != null) ...[
                  const SizedBox(height: 20),
                  PlugButton(
                    label: 'Export Conversation as Markdown (.md)',
                    icon: Icons.description_outlined,
                    variant: PlugButtonVariant.secondary,
                    expand: true,
                    onPressed: _exportMarkdown,
                  ),
                ],
                const SizedBox(height: 20),
              ],
            ),
          ),
          Divider(height: 1, color: c.borderSubtle),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
              child: PlugButton(
                label: 'Apply Parameters',
                expand: true,
                onPressed: _save,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
