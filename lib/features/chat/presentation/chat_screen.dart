import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/errors/app_failure.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/core/utils/image_processor.dart';
import 'package:plugai/core/utils/pdf_extractor.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/artifacts/presentation/artifact_preview_sheet.dart';
import 'package:plugai/features/chat/data/chat_repository.dart';
import 'package:plugai/features/chat/presentation/chat_controller.dart';
import 'package:plugai/features/chat/presentation/widgets/chat_composer.dart';
import 'package:plugai/features/chat/presentation/widgets/chat_drawer.dart';
import 'package:plugai/features/chat/presentation/widgets/chat_settings_sheet.dart';
import 'package:plugai/features/chat/presentation/widgets/message_bubble.dart';
import 'package:plugai/features/chat/presentation/widgets/model_persona_switcher_sheet.dart';
import 'package:plugai/features/personas/data/persona_repository.dart';
import 'package:plugai/features/providers/data/provider_repository.dart';
import 'package:plugai/features/voice/data/voice_service.dart';
import 'package:uuid/uuid.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _composerCtrl = TextEditingController();
  final _composerFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  final _imagePicker = ImagePicker();
  static const _uuid = Uuid();

  final List<DraftAttachment> _pendingAttachments = [];
  bool _userScrolledUp = false;
  String? _processingLabel;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _composerCtrl.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final distFromBottom = pos.maxScrollExtent - pos.pixels;
    final away = distFromBottom > 120;
    if (away != _userScrolledUp) {
      setState(() => _userScrolledUp = away);
    }
  }

  void _scrollToBottom({bool animated = true}) {
    if (!_scrollCtrl.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (animated) {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollCtrl.jumpTo(target);
      }
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    final existingImages =
        _pendingAttachments.where((a) => a.type == 'image').length;
    if (existingImages >= 5) {
      _showToast('Maximum 5 images per message.');
      return;
    }

    try {
      final picked = await _imagePicker.pickImage(source: source);
      if (picked == null) return;

      setState(() => _processingLabel = 'Optimizing image…');
      final processed = await ImageProcessor.compressFileInIsolate(picked.path);
      final storedPath = await ref
          .read(chatRepositoryProvider)
          .persistImageBytes(processed.bytes, 'jpg');

      if (!mounted) return;
      setState(() {
        _pendingAttachments.add(
          DraftAttachment(
            id: _uuid.v4(),
            type: 'image',
            fileName: p.basename(picked.path),
            mimeType: processed.mimeType,
            localPath: storedPath,
            sizeBytes: processed.bytes.length,
          ),
        );
      });
    } catch (e) {
      _showToast('Failed to attach image: $e');
    } finally {
      if (mounted) setState(() => _processingLabel = null);
    }
  }

  Future<void> _pickPdf() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final path = file.path;
      if (path == null) return;

      setState(() => _processingLabel = 'Extracting PDF…');
      final extracted = await PdfExtractor.extractFromFile(path);

      if (!mounted) return;
      if (extracted.text.isEmpty) {
        _showToast(
          'No selectable text found in "${file.name}" (scanned PDFs require image capture).',
        );
        return;
      }

      setState(() {
        _pendingAttachments.add(
          DraftAttachment(
            id: _uuid.v4(),
            type: 'text_file',
            fileName: '${file.name} (${extracted.pageCount}p)',
            mimeType: 'application/pdf',
            textContent: extracted.text,
            sizeBytes: extracted.text.length,
          ),
        );
      });
      if (extracted.truncated) {
        _showToast('Large PDF truncated to ~30k tokens to fit context.');
      }
    } catch (e) {
      _showToast('Failed to extract PDF: $e');
    } finally {
      if (mounted) setState(() => _processingLabel = null);
    }
  }

  Future<void> _pickTextFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ProviderPresets.supportedTextExtensions.toList(),
      );
      if (files.isEmpty) return;

      final file = files.first;
      final path = file.path;
      if (path == null) return;

      final ioFile = File(path);
      final size = await ioFile.length();
      if (size > 512 * 1024) {
        _showToast(
          'File is larger than 512 KB. Only the first 512 KB will be attached.',
        );
      }

      final bytes = await ioFile.readAsBytes();
      final sliced =
          bytes.length > 512 * 1024 ? bytes.sublist(0, 512 * 1024) : bytes;
      final textContent = String.fromCharCodes(sliced);

      if (!mounted) return;
      setState(() {
        _pendingAttachments.add(
          DraftAttachment(
            id: _uuid.v4(),
            type: 'text_file',
            fileName: file.name,
            mimeType: 'text/plain',
            textContent: textContent,
            sizeBytes: sliced.length,
          ),
        );
      });
    } catch (e) {
      _showToast('Failed to read file: $e');
    }
  }

  Future<void> _toggleVoiceInput() async {
    final prefix = _composerCtrl.text.trim();
    final started =
        await ref.read(voiceInputProvider.notifier).toggleListening(
      onTranscript: (recognized) {
        final combined = prefix.isEmpty ? recognized : '$prefix $recognized';
        _composerCtrl.text = combined;
        _composerCtrl.selection = TextSelection.collapsed(
          offset: combined.length,
        );
      },
    );
    if (!started && mounted) {
      final err = ref.read(voiceInputProvider).error;
      if (err != null) {
        PlugToast.show(context, err, tone: PlugToastTone.warning);
      }
    }
  }

  Future<void> _handleSend() async {
    final activeModel = ref.read(activeModelWithProviderProvider);
    if (activeModel == null) {
      context.push('/providers');
      return;
    }

    final hasImages = _pendingAttachments.any((a) => a.type == 'image');
    if (hasImages && !activeModel.model.supportsVision) {
      final proceed = await _showVisionGuardDialog(activeModel.model.displayName);
      if (proceed != true) return;
    }

    final text = _composerCtrl.text;
    final atts = List<DraftAttachment>.from(_pendingAttachments);

    _composerCtrl.clear();
    setState(() {
      _pendingAttachments.clear();
      _userScrolledUp = false;
    });
    _scrollToBottom();

    try {
      await ref.read(chatControllerProvider).sendMessage(
            text: text,
            attachments: atts,
          );
    } on AppFailure catch (f) {
      _showToast(f.message);
    } catch (e) {
      _showToast(e.toString());
    }
  }

  Future<bool?> _showVisionGuardDialog(String modelName) {
    return showPlugConfirmSheet(
      context,
      title: 'Model may not support images',
      message:
          '"$modelName" is not flagged as vision-capable. You can switch to a vision model or send anyway.',
      confirmLabel: 'Send Anyway',
      secondaryLabel: 'Switch Model',
      onSecondaryTap: () => _openModelPersonaSwitcher(),
    );
  }

  void _openModelPersonaSwitcher({
    bool modelOnly = false,
    String? titleOverride,
    void Function(ModelWithProvider)? onPickedOverride,
  }) {
    final activeModel = ref.read(activeModelWithProviderProvider);
    final conv = ref.read(activeConversationStreamProvider).value;
    final activePersonaId =
        conv?.personaId ?? ref.read(draftPersonaIdProvider);

    showPlugSheet<void>(
      context: context,
      builder: (_) => ModelPersonaSwitcherSheet(
        activeModelId: activeModel?.model.id,
        activePersonaId: activePersonaId,
        modelOnlyMode: modelOnly,
        titleOverride: titleOverride,
        onSelectModel: (selected) {
          if (onPickedOverride != null) {
            onPickedOverride(selected);
          } else {
            ref.read(chatControllerProvider).switchModelForActiveChat(selected);
          }
        },
        onSelectPersona: (persona) {
          ref.read(chatControllerProvider).applyPersonaToActiveChat(persona);
        },
        onManageProviders: () => context.push('/providers'),
        onManagePersonas: () => context.push('/personas'),
      ),
    );
  }

  void _openChatSettings() {
    final conv = ref.read(activeConversationStreamProvider).value;
    showPlugSheet<void>(
      context: context,
      builder: (_) => ChatSettingsSheet(conversation: conv),
    );
  }

  void _cycleReasoningEffort() {
    const order = ['off', 'low', 'medium', 'high'];
    final conv = ref.read(activeConversationStreamProvider).value;
    final settings = ref.read(appSettingsProvider);
    final currentParams = conv?.paramsOverrideJson != null
        ? ModelParameters.fromJsonString(conv!.paramsOverrideJson)
        : settings.defaultParams;
    final idx = order.indexOf(currentParams.reasoningEffort);
    final nextEffort = order[(idx + 1) % order.length];
    final nextParams = currentParams.copyWith(reasoningEffort: nextEffort);

    if (conv != null) {
      ref.read(chatRepositoryProvider).updateConversation(
            conv.id,
            paramsOverrideJson: () => nextParams.toJsonString(),
          );
    } else {
      ref.read(appSettingsProvider.notifier).update(
            (s) => s.copyWith(defaultParams: nextParams),
          );
    }
  }

  Future<void> _showEditDialog(db.Message msg) async {
    final next = await showPlugPromptSheet(
      context,
      title: 'Edit & Branch',
      subtitle: 'Creates a new branch while preserving previous responses.',
      initialValue: msg.content,
      hint: 'Update your prompt…',
      confirmLabel: 'Save & Send',
      minLines: 2,
      maxLines: 6,
    );
    if (next != null && next.isNotEmpty) {
      await ref.read(chatControllerProvider).editUserMessage(
            originalMessageId: msg.id,
            newContent: next,
          );
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    PlugToast.show(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final thread = ref.watch(activeThreadProvider);
    final activeModel = ref.watch(activeModelWithProviderProvider);
    final isStreaming = ref.watch(streamingBubbleProvider) != null;
    final isTempMode = ref.watch(temporaryChatModeProvider);
    final webSearchEnabled = ref.watch(webSearchEnabledProvider);
    final voiceState = ref.watch(voiceInputProvider);
    final conv = ref.watch(activeConversationStreamProvider).value;
    final settings = ref.watch(appSettingsProvider);
    final personas = ref.watch(personasStreamProvider).value ?? const [];

    final activePersonaId =
        conv?.personaId ?? ref.watch(draftPersonaIdProvider);
    final activePersona = activePersonaId != null
        ? personas.where((p) => p.id == activePersonaId).firstOrNull
        : null;

    final effectiveParams = conv?.paramsOverrideJson != null
        ? ModelParameters.fromJsonString(conv!.paramsOverrideJson)
        : settings.defaultParams;

    ref.listen(streamingBubbleProvider, (_, next) {
      if (next != null && !_userScrolledUp) {
        _scrollToBottom(animated: false);
      }
    });

    ref.listen(memorySavedSignalProvider, (prev, next) {
      if (prev != null && next > prev && mounted) {
        PlugToast.show(context, 'Memory updated', tone: PlugToastTone.success);
      }
    });

    return Scaffold(
      key: _scaffoldKey,
      drawer: const ChatDrawer(),
      appBar: AppBar(
        leadingWidth: 52,
        leading: IconButton(
          tooltip: 'Conversations',
          icon: const _MinimalMenuIcon(),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: _ModelPillButton(
          modelLabel: activeModel?.model.displayName ?? 'Select Model',
          providerLabel: activeModel?.provider.name,
          hasModel: activeModel != null,
          onTap: () => _openModelPersonaSwitcher(),
        ),
        actions: [
          IconButton(
            tooltip: isTempMode
                ? 'Exit temporary chat'
                : 'Temporary chat (not saved)',
            icon: Icon(
              isTempMode
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_off_outlined,
              size: 20,
              color: isTempMode ? c.accentWarm : c.textPrimary,
            ),
            onPressed: () {
              ref.read(chatControllerProvider).toggleTemporaryMode();
              _composerCtrl.clear();
              setState(() => _pendingAttachments.clear());
              final nowTemp = ref.read(temporaryChatModeProvider);
              PlugToast.show(
                context,
                nowTemp
                    ? 'Temporary Chat ON — not saved, no memory'
                    : 'Switched back to standard chat',
              );
            },
          ),
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.edit_square, size: 20),
            onPressed: () {
              ref.read(chatControllerProvider).startNewChat();
              _composerCtrl.clear();
              setState(() => _pendingAttachments.clear());
            },
          ),
          IconButton(
            tooltip: 'Advanced parameters',
            icon: const Icon(Icons.tune_rounded, size: 20),
            onPressed: _openChatSettings,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (isTempMode)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(bottom: BorderSide(color: c.borderSubtle)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.visibility_off_outlined,
                    size: 14,
                    color: c.accentWarm,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Temporary Chat · Not saved to history · Memory paused',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: c.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                if (thread.isEmpty)
                  _EmptyChatCanvas(
                    hasProvider: activeModel != null,
                    activePersona: activePersona,
                    personas: personas,
                    onQuickPrompt: (prompt) {
                      _composerCtrl.text = prompt;
                      _composerFocus.requestFocus();
                    },
                    onSelectPersona: (p) => ref
                        .read(chatControllerProvider)
                        .applyPersonaToActiveChat(p),
                    onSetupProvider: () => context.push('/providers'),
                  )
                else
                  ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    itemCount: thread.length,
                    itemBuilder: (context, index) {
                      final item = thread[index];
                      return MessageRow(
                        key: ValueKey(item.message.id),
                        item: item,
                        onEditUserMessage: _showEditDialog,
                        onRegenerate: (msg) {
                          ref
                              .read(chatControllerProvider)
                              .regenerateAssistantMessage(
                                assistantMessageId: msg.id,
                              );
                        },
                        onRegenerateWithModel: (msg) {
                          _openModelPersonaSwitcher(
                            modelOnly: true,
                            titleOverride: 'Regenerate with Model',
                            onPickedOverride: (picked) {
                              ref
                                  .read(chatControllerProvider)
                                  .regenerateAssistantMessage(
                                    assistantMessageId: msg.id,
                                    overrideModel: picked,
                                  );
                            },
                          );
                        },
                        onSwitchBranch: (targetId) {
                          ref
                              .read(chatControllerProvider)
                              .switchBranch(targetId);
                        },
                        onDeleteBranch: (msg) {
                          if (conv != null) {
                            ref
                                .read(chatRepositoryProvider)
                                .deleteMessageSubtree(conv.id, msg.id);
                          }
                        },
                        onOpenArtifact: (artifact) {
                          ArtifactPreviewSheet.show(context, artifact);
                        },
                      );
                    },
                  ),

                if (_userScrolledUp && thread.isNotEmpty)
                  Positioned(
                    right: 16,
                    bottom: 12,
                    child: Material(
                      color: c.surface,
                      elevation: 2,
                      shape: CircleBorder(
                        side: BorderSide(color: c.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          setState(() => _userScrolledUp = false);
                          _scrollToBottom();
                        },
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            Icons.arrow_downward_rounded,
                            size: 18,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),

                if (_processingLabel != null)
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: c.surfaceElevated,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: c.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _processingLabel!,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          ChatComposer(
            controller: _composerCtrl,
            focusNode: _composerFocus,
            isStreaming: isStreaming,
            isListeningVoice: voiceState.isListening,
            webSearchEnabled: webSearchEnabled,
            attachments: _pendingAttachments,
            supportsReasoning: activeModel?.model.supportsReasoning ?? false,
            reasoningEffort: effectiveParams.reasoningEffort,
            activePersonaName: activePersona?.name,
            isTemporaryMode: isTempMode,
            onSend: () {
              if (voiceState.isListening) {
                ref.read(voiceInputProvider.notifier).stopListening();
              }
              _handleSend();
            },
            onStop: () => ref.read(chatControllerProvider).stopGeneration(),
            onToggleVoice: _toggleVoiceInput,
            onToggleWebSearch: () =>
                ref.read(webSearchEnabledProvider.notifier).toggle(),
            onPickGallery: () => _pickImage(ImageSource.gallery),
            onPickCamera: () => _pickImage(ImageSource.camera),
            onPickPdf: _pickPdf,
            onPickFile: _pickTextFile,
            onRemoveAttachment: (id) {
              setState(
                () => _pendingAttachments.removeWhere((a) => a.id == id),
              );
            },
            onCycleReasoningEffort: _cycleReasoningEffort,
            onClearPersona: () => ref
                .read(chatControllerProvider)
                .applyPersonaToActiveChat(null),
          ),
        ],
      ),
    );
  }
}

/// Crisp 2-line minimalist hamburger menu icon (ChatGPT Mobile aesthetic).
class _MinimalMenuIcon extends StatelessWidget {
  const _MinimalMenuIcon();

  @override
  Widget build(BuildContext context) {
    final color = context.colors.textPrimary;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 18,
          height: 1.8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 5),
        Container(
          width: 13,
          height: 1.8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

class _ModelPillButton extends StatelessWidget {
  const _ModelPillButton({
    required this.modelLabel,
    required this.providerLabel,
    required this.hasModel,
    required this.onTap,
  });

  final String modelLabel;
  final String? providerLabel;
  final bool hasModel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasModel ? c.success : c.warning,
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  modelLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: c.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Minimalist, refined empty state inspired by Claude & ChatGPT Mobile.
class _EmptyChatCanvas extends StatelessWidget {
  const _EmptyChatCanvas({
    required this.hasProvider,
    required this.activePersona,
    required this.personas,
    required this.onQuickPrompt,
    required this.onSelectPersona,
    required this.onSetupProvider,
  });

  final bool hasProvider;
  final db.Persona? activePersona;
  final List<db.Persona> personas;
  final void Function(String prompt) onQuickPrompt;
  final void Function(db.Persona persona) onSelectPersona;
  final VoidCallback onSetupProvider;

  static const _starterSuggestions = [
    (Icons.code_rounded, 'Build an interactive HTML widget',
        'Build a clean single-file HTML Pomodoro timer with dark mode and subtle animations.'),
    (Icons.account_tree_outlined, 'Draw a Mermaid architecture diagram',
        'Create a Mermaid flowchart explaining OAuth 2.0 PKCE for a mobile app.'),
    (Icons.summarize_outlined, 'Summarize & critique an idea',
        'Help me evaluate the pros and cons of local-first mobile architecture.'),
    (Icons.psychology_outlined, 'Solve step-by-step',
        'Derive the quadratic formula step by step using LaTeX math notation.'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Minimal geometric emblem
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: c.surface,
                shape: BoxShape.circle,
                border: Border.all(color: c.border),
              ),
              child: Icon(
                activePersona != null
                    ? personaIconData(activePersona!.icon)
                    : Icons.blur_on_rounded,
                size: 22,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              activePersona != null
                  ? activePersona!.name
                  : 'What can I help with?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (activePersona != null &&
                activePersona!.description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                activePersona!.description,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 24),

            if (!hasProvider)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Text(
                      'Connect your first AI provider',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Plug in OpenRouter, OpenAI, Anthropic, Gemini, Groq, DeepSeek, or local Ollama. Keys stay encrypted on this device.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    PlugButton(
                      label: 'Add API Provider',
                      icon: Icons.key_rounded,
                      onPressed: onSetupProvider,
                    ),
                  ],
                ),
              )
            else ...[
              // Clean subtle suggestion pills (ChatGPT/Grok style)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: _starterSuggestions.map((s) {
                  return Material(
                    color: c.surface,
                    shape: StadiumBorder(
                      side: BorderSide(color: c.borderSubtle),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onQuickPrompt(s.$3),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(s.$1, size: 15, color: c.textSecondary),
                            const SizedBox(width: 7),
                            Text(
                              s.$2,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: c.textPrimary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (personas.isNotEmpty && activePersona == null) ...[
                const SizedBox(height: 22),
                Text(
                  'OR START WITH A PERSONA',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.8,
                      ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: personas.take(4).map((p) {
                    return Material(
                      color: Colors.transparent,
                      shape: StadiumBorder(
                        side: BorderSide(color: c.borderSubtle),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onSelectPersona(p),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                personaIconData(p.icon),
                                size: 14,
                                color: c.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                p.name,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: c.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
