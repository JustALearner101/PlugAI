import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/core/utils/token_estimator.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/artifacts/domain/artifact_detector.dart';
import 'package:plugai/features/chat/domain/chat_tree.dart';
import 'package:plugai/features/chat/presentation/chat_controller.dart';
import 'package:plugai/features/chat/presentation/widgets/reasoning_block.dart';
import 'package:plugai/features/chat/presentation/widgets/rich_markdown_view.dart';
import 'package:plugai/features/memory/data/memory_repository.dart';
import 'package:plugai/features/search/data/web_search_service.dart';
import 'package:plugai/features/search/presentation/citations_strip.dart';
import 'package:plugai/features/voice/data/voice_service.dart';

class MessageRow extends ConsumerWidget {
  const MessageRow({
    super.key,
    required this.item,
    required this.onEditUserMessage,
    required this.onRegenerate,
    required this.onRegenerateWithModel,
    required this.onSwitchBranch,
    required this.onDeleteBranch,
    required this.onOpenArtifact,
  });

  final ChatThreadItem item;
  final void Function(db.Message msg) onEditUserMessage;
  final void Function(db.Message msg) onRegenerate;
  final void Function(db.Message msg) onRegenerateWithModel;
  final void Function(String targetSiblingId) onSwitchBranch;
  final void Function(db.Message msg) onDeleteBranch;
  final void Function(DetectedArtifact artifact) onOpenArtifact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final msg = item.message;
    if (msg.role == 'user') {
      return RepaintBoundary(
        child: _UserMessageBubble(
          item: item,
          onEdit: () => onEditUserMessage(msg),
          onSwitchBranch: onSwitchBranch,
          onDelete: () => onDeleteBranch(msg),
        ),
      );
    }

    // Isolate streaming rebuilds ONLY to the currently streaming assistant bubble
    final streaming = ref.watch(
      streamingBubbleProvider.select(
        (s) => (s != null && s.messageId == msg.id) ? s : null,
      ),
    );

    return RepaintBoundary(
      child: _AssistantMessageSection(
        item: item,
        streaming: streaming,
        onRegenerate: () => onRegenerate(msg),
        onRegenerateWithModel: () => onRegenerateWithModel(msg),
        onSwitchBranch: onSwitchBranch,
        onDelete: () => onDeleteBranch(msg),
        onOpenArtifact: onOpenArtifact,
      ),
    );
  }
}

class _UserMessageBubble extends StatelessWidget {
  const _UserMessageBubble({
    required this.item,
    required this.onEdit,
    required this.onSwitchBranch,
    required this.onDelete,
  });

  final ChatThreadItem item;
  final VoidCallback onEdit;
  final void Function(String targetSiblingId) onSwitchBranch;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final msg = item.message;
    final images = item.attachments.where((a) => a.type == 'image').toList();
    final files = item.attachments.where((a) => a.type == 'text_file').toList();

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (images.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: images.map((img) {
                  final path = img.localPath;
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: (path != null && File(path).existsSync())
                        ? Image.file(
                            File(path),
                            width: 140,
                            height: 140,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: 110,
                            height: 80,
                            color: c.surfaceElevated,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.image_not_supported_outlined,
                              color: c.textTertiary,
                            ),
                          ),
                  );
                }).toList(),
              ),
            ),
          if (files.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: files.map((f) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 14,
                          color: c.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            f.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          if (msg.content.isNotEmpty)
            GestureDetector(
              onLongPress: () => _showUserActionsSheet(context),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.82,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: c.userBubble,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(6),
                    ),
                  ),
                  child: SelectableText(
                    msg.content,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.hasBranches)
                  _BranchNavigator(
                    item: item,
                    onSwitchBranch: onSwitchBranch,
                  ),
                _MicroIconButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit & branch',
                  onTap: onEdit,
                ),
                _MicroIconButton(
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: msg.content));
                    PlugToast.show(context, 'Copied message',
                        tone: PlugToastTone.success);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showUserActionsSheet(BuildContext context) {
    showPlugActionSheet(
      context,
      title: 'Message Actions',
      actions: [
        PlugSheetAction(
          icon: Icons.edit_outlined,
          label: 'Edit message',
          subtitle: 'Creates a new conversation branch',
          onTap: onEdit,
        ),
        PlugSheetAction(
          icon: Icons.copy_rounded,
          label: 'Copy text',
          onTap: () {
            Clipboard.setData(ClipboardData(text: item.message.content));
            PlugToast.show(context, 'Copied message',
                tone: PlugToastTone.success);
          },
        ),
        PlugSheetAction(
          icon: Icons.delete_outline_rounded,
          label: 'Delete branch',
          destructive: true,
          onTap: onDelete,
        ),
      ],
    );
  }
}

/// Editorial full-width assistant response (ChatGPT / Claude / Gemini / Grok style).
class _AssistantMessageSection extends ConsumerWidget {
  const _AssistantMessageSection({
    required this.item,
    required this.streaming,
    required this.onRegenerate,
    required this.onRegenerateWithModel,
    required this.onSwitchBranch,
    required this.onDelete,
    required this.onOpenArtifact,
  });

  final ChatThreadItem item;
  final StreamingBubbleState? streaming;
  final VoidCallback onRegenerate;
  final VoidCallback onRegenerateWithModel;
  final void Function(String targetSiblingId) onSwitchBranch;
  final VoidCallback onDelete;
  final void Function(DetectedArtifact artifact) onOpenArtifact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final settings = ref.watch(appSettingsProvider);
    final msg = item.message;

    final isStreaming = streaming != null;
    final content = isStreaming ? streaming!.content : msg.content;
    final reasoning = isStreaming
        ? streaming!.reasoningContent
        : (msg.reasoningContent ?? '');
    final isThinking = isStreaming && streaming!.isThinking;
    final isSearchingWeb = isStreaming && streaming!.isSearchingWeb;
    final citations = isStreaming
        ? streaming!.citations
        : WebSearchResult.decodeList(msg.citationsJson);
    final speakingMsgId = ref.watch(ttsSpeakingMessageIdProvider);
    final isSpeaking = speakingMsgId == msg.id;
    final durationMs =
        isStreaming ? streaming!.reasoningDurationMs : msg.reasoningDurationMs;
    final modelLabel =
        isStreaming ? streaming!.modelId : (msg.modelIdUsed ?? 'Assistant');

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Subtle minimal model attribution row
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: c.surfaceElevated,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.border),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.blur_on_rounded,
                    size: 13,
                    color: isStreaming ? c.accentWarm : c.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    modelLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                if (msg.status == 'stopped' && !isStreaming) ...[
                  const SizedBox(width: 8),
                  Text(
                    '· Stopped',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
                if (msg.status == 'error' && !isStreaming) ...[
                  const SizedBox(width: 8),
                  Text(
                    '· Error',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: c.danger),
                  ),
                ],
              ],
            ),
          ),

          // Web Search Source Citations
          if (citations.isNotEmpty) CitationsStrip(citations: citations),

          // Reasoning / Thinking accordion
          if (reasoning.trim().isNotEmpty || isThinking)
            ReasoningBlock(
              reasoning: reasoning,
              isThinking: isThinking,
              durationMs: durationMs,
              initiallyExpanded: !settings.autoCollapseReasoning,
            ),

          // Connecting / Searching pulse before first token arrives
          if (isStreaming && content.isEmpty && reasoning.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: isSearchingWeb ? c.accentWarm : c.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isSearchingWeb ? 'Searching the web…' : 'Connecting…',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            )
          else
            RichMarkdownView(
              data: content,
              onOpenArtifact: onOpenArtifact,
              isStreaming: isStreaming,
            ),

          // Understated action & telemetry row once finished
          if (!isStreaming) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (item.hasBranches) ...[
                  _BranchNavigator(
                    item: item,
                    onSwitchBranch: onSwitchBranch,
                  ),
                  const SizedBox(width: 4),
                ],
                _MicroIconButton(
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy response',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: content));
                    PlugToast.show(context, 'Copied response',
                        tone: PlugToastTone.success);
                  },
                ),
                _MicroIconButton(
                  icon: isSpeaking
                      ? Icons.stop_circle_outlined
                      : Icons.volume_up_outlined,
                  tooltip: isSpeaking ? 'Stop reading' : 'Read aloud',
                  color: isSpeaking ? c.accentWarm : null,
                  onTap: () => ref
                      .read(ttsSpeakingMessageIdProvider.notifier)
                      .toggleSpeak(msg.id, content),
                ),
                _MicroIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Regenerate',
                  onTap: onRegenerate,
                ),
                _MicroIconButton(
                  icon: Icons.swap_horiz_rounded,
                  tooltip: 'Regenerate with another model',
                  onTap: onRegenerateWithModel,
                ),
                _MicroIconButton(
                  icon: Icons.more_horiz_rounded,
                  tooltip: 'More',
                  onTap: () => _showDetailsAndActions(context, ref, settings),
                ),
                const Spacer(),
                if (settings.showTokenTelemetry &&
                    ((msg.completionTokens ?? 0) > 0 ||
                        (msg.promptTokens ?? 0) > 0))
                  Flexible(
                    child: Text(
                      _telemetryLine(msg, settings),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _telemetryLine(db.Message msg, AppSettings settings) {
    final parts = <String>[];
    final total = (msg.promptTokens ?? 0) + (msg.completionTokens ?? 0);
    if (total > 0) {
      parts.add(
        '${TokenEstimator.formatTokenCount(total, approximate: msg.isEstimatedUsage)} tok',
      );
    }
    if (msg.tokensPerSecond != null && msg.tokensPerSecond! > 0) {
      parts.add('${msg.tokensPerSecond!.toStringAsFixed(1)} t/s');
    }
    if ((msg.estimatedCostUsd ?? 0) > 0) {
      parts.add(
        TokenEstimator.formatCostUsd(
          msg.estimatedCostUsd!,
          idrRate: settings.usdToIdrRate,
          showIdr: settings.showIdrCurrency,
        ),
      );
    }
    return parts.join(' · ');
  }

  void _showDetailsAndActions(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) {
    final msg = item.message;
    showPlugSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                child: Text(
                  'Message Details',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
              PlugSection(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        _kv(ctx, 'Provider', msg.providerNameUsed ?? '—'),
                        _kv(ctx, 'Model', msg.modelIdUsed ?? '—'),
                        _kv(
                          ctx,
                          'Tokens (In / Out)',
                          '${msg.isEstimatedUsage ? '~' : ''}${msg.promptTokens ?? 0} / ${msg.completionTokens ?? 0}'
                          '${(msg.reasoningTokens ?? 0) > 0 ? ' (+${msg.reasoningTokens} reasoning)' : ''}',
                        ),
                        _kv(
                          ctx,
                          'Speed / TTFT',
                          '${msg.tokensPerSecond != null ? '${msg.tokensPerSecond!.toStringAsFixed(1)} tok/s' : '—'} · '
                          '${msg.ttftMs != null ? '${(msg.ttftMs! / 1000).toStringAsFixed(2)}s' : '—'}',
                        ),
                        _kv(
                          ctx,
                          'Est. Cost',
                          TokenEstimator.formatCostUsd(
                            msg.estimatedCostUsd ?? 0,
                            idrRate: settings.usdToIdrRate,
                            showIdr: settings.showIdrCurrency,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              PlugSection(
                children: [
                  PlugListRow(
                    leadingIcon: Icons.psychology_outlined,
                    title: 'Save to Memory',
                    onTap: () async {
                      Navigator.pop(ctx);
                      final snippet = msg.content.length > 180
                          ? msg.content.substring(0, 180).trim()
                          : msg.content.trim();
                      final edited = await showPlugPromptSheet(
                        context,
                        title: 'Save to Memory',
                        subtitle: 'Edit the fact you want all models to remember.',
                        initialValue: snippet,
                        confirmLabel: 'Save Memory',
                        minLines: 2,
                        maxLines: 4,
                      );
                      if (edited != null && edited.isNotEmpty) {
                        await ref
                            .read(memoryRepositoryProvider)
                            .addMemory(content: edited);
                        if (context.mounted) {
                          PlugToast.show(context, 'Saved to Memory',
                              tone: PlugToastTone.success);
                        }
                      }
                    },
                  ),
                  PlugListRow(
                    leadingIcon: Icons.swap_horiz_rounded,
                    title: 'Regenerate with another model',
                    onTap: () {
                      Navigator.pop(ctx);
                      onRegenerateWithModel();
                    },
                  ),
                  PlugListRow(
                    leadingIcon: Icons.code_rounded,
                    title: 'Copy raw Markdown',
                    onTap: () {
                      Navigator.pop(ctx);
                      Clipboard.setData(ClipboardData(text: msg.content));
                      PlugToast.show(context, 'Copied Markdown',
                          tone: PlugToastTone.success);
                    },
                  ),
                  PlugListRow(
                    leadingIcon: Icons.delete_outline_rounded,
                    title: 'Delete branch',
                    destructive: true,
                    onTap: () {
                      Navigator.pop(ctx);
                      onDelete();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: context.colors.textPrimary,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BranchNavigator extends StatelessWidget {
  const _BranchNavigator({
    required this.item,
    required this.onSwitchBranch,
  });

  final ChatThreadItem item;
  final void Function(String targetSiblingId) onSwitchBranch;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: item.canGoPrevious
              ? () => onSwitchBranch(
                    item.siblingIds[item.currentSiblingPosition - 1],
                  )
              : null,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Icon(
              Icons.chevron_left_rounded,
              size: 16,
              color: item.canGoPrevious ? c.textSecondary : c.textTertiary.withValues(alpha: 0.4),
            ),
          ),
        ),
        Text(
          '${item.currentSiblingPosition + 1}/${item.siblingCount}',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: c.textSecondary,
          ),
        ),
        InkWell(
          onTap: item.canGoNext
              ? () => onSwitchBranch(
                    item.siblingIds[item.currentSiblingPosition + 1],
                  )
              : null,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: item.canGoNext ? c.textSecondary : c.textTertiary.withValues(alpha: 0.4),
            ),
          ),
        ),
      ],
    );
  }
}

class _MicroIconButton extends StatelessWidget {
  const _MicroIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            icon,
            size: 16,
            color: color ?? context.colors.textTertiary,
          ),
        ),
      ),
    );
  }
}
