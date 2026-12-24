import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/core/utils/token_estimator.dart';
import 'package:plugai/features/chat/data/chat_repository.dart';

/// Floating capsule composer inspired by ChatGPT, Grok, and Gemini Mobile.
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isStreaming,
    required this.isListeningVoice,
    required this.webSearchEnabled,
    required this.attachments,
    required this.supportsReasoning,
    required this.reasoningEffort,
    required this.activePersonaName,
    required this.isTemporaryMode,
    required this.onSend,
    required this.onStop,
    required this.onToggleVoice,
    required this.onToggleWebSearch,
    required this.onPickGallery,
    required this.onPickCamera,
    required this.onPickPdf,
    required this.onPickFile,
    required this.onRemoveAttachment,
    required this.onCycleReasoningEffort,
    required this.onClearPersona,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isStreaming;
  final bool isListeningVoice;
  final bool webSearchEnabled;
  final List<DraftAttachment> attachments;
  final bool supportsReasoning;
  final String reasoningEffort;
  final String? activePersonaName;
  final bool isTemporaryMode;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final VoidCallback onToggleVoice;
  final VoidCallback onToggleWebSearch;
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;
  final VoidCallback onPickPdf;
  final VoidCallback onPickFile;
  final void Function(String id) onRemoveAttachment;
  final VoidCallback onCycleReasoningEffort;
  final VoidCallback onClearPersona;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Container(
          decoration: BoxDecoration(
            color: c.composerBg,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: isListeningVoice
                  ? c.accentWarm
                  : (isTemporaryMode ? c.border : c.borderSubtle),
              width: isListeningVoice ? 1.4 : 1,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (attachments.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: attachments.map((att) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _AttachmentChip(
                            attachment: att,
                            onRemove: () => onRemoveAttachment(att.id),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),

              TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 6,
                textInputAction: TextInputAction.newline,
                textCapitalization: TextCapitalization.sentences,
                style: Theme.of(context).textTheme.bodyLarge,
                decoration: InputDecoration(
                  hintText: isListeningVoice
                      ? 'Listening… speak now'
                      : (isTemporaryMode
                          ? 'Temporary message (not saved)…'
                          : 'Message PlugAI…'),
                  hintStyle: TextStyle(
                    color: isListeningVoice ? c.accentWarm : c.textTertiary,
                    fontSize: 15.5,
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                ),
              ),

              const SizedBox(height: 6),

              Row(
                children: [
                  _CapsuleActionIcon(
                    icon: Icons.add_rounded,
                    tooltip: 'Attach photo, PDF, or code',
                    onTap: () => _showAttachSheet(context),
                  ),
                  const SizedBox(width: 6),
                  _TogglePill(
                    icon: Icons.language_rounded,
                    label: 'Web',
                    active: webSearchEnabled,
                    onTap: onToggleWebSearch,
                  ),
                  if (supportsReasoning) ...[
                    const SizedBox(width: 6),
                    _TogglePill(
                      icon: Icons.psychology_alt_outlined,
                      label: reasoningEffort == 'off'
                          ? 'Think'
                          : _capitalize(reasoningEffort),
                      active: reasoningEffort != 'off',
                      onTap: onCycleReasoningEffort,
                    ),
                  ],
                  if (activePersonaName != null) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: _TogglePill(
                        icon: Icons.person_outline_rounded,
                        label: activePersonaName!,
                        active: true,
                        onTap: onClearPersona,
                        trailingClose: true,
                      ),
                    ),
                  ],
                  const Spacer(),
                  _CapsuleActionIcon(
                    icon: isListeningVoice
                        ? Icons.mic_rounded
                        : Icons.mic_none_rounded,
                    tooltip:
                        isListeningVoice ? 'Stop dictation' : 'Voice dictation',
                    active: isListeningVoice,
                    onTap: onToggleVoice,
                  ),
                  const SizedBox(width: 6),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) {
                      final canSend =
                          value.text.trim().isNotEmpty || attachments.isNotEmpty;
                      if (isStreaming) {
                        return _CircleSubmitButton(
                          background: c.accentPrimary,
                          foreground: c.accentOnPrimary,
                          icon: Icons.stop_rounded,
                          tooltip: 'Stop generating',
                          onTap: onStop,
                        );
                      }
                      return _CircleSubmitButton(
                        background: canSend
                            ? c.accentPrimary
                            : c.surfaceElevated,
                        foreground: canSend
                            ? c.accentOnPrimary
                            : c.textTertiary,
                        icon: Icons.arrow_upward_rounded,
                        tooltip: 'Send message',
                        onTap: canSend ? onSend : null,
                      );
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

  void _showAttachSheet(BuildContext context) {
    final c = context.colors;
    showPlugSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _AttachOptionTile(
                      icon: Icons.photo_library_outlined,
                      label: 'Photos',
                      onTap: () {
                        Navigator.pop(ctx);
                        onPickGallery();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _AttachOptionTile(
                      icon: Icons.photo_camera_outlined,
                      label: 'Camera',
                      onTap: () {
                        Navigator.pop(ctx);
                        onPickCamera();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _AttachOptionTile(
                      icon: Icons.picture_as_pdf_outlined,
                      label: 'PDF',
                      onTap: () {
                        Navigator.pop(ctx);
                        onPickPdf();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _AttachOptionTile(
                      icon: Icons.code_rounded,
                      label: 'Code',
                      onTap: () {
                        Navigator.pop(ctx);
                        onPickFile();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Photos are compressed & PDFs/code files are extracted locally on-device.',
                textAlign: TextAlign.center,
                style: Theme.of(ctx)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: c.textTertiary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}

class _AttachOptionTile extends StatelessWidget {
  const _AttachOptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.surfaceElevated,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: c.textPrimary),
              const SizedBox(height: 7),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: c.textPrimary,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({
    required this.attachment,
    required this.onRemove,
  });

  final DraftAttachment attachment;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (attachment.type == 'image' && attachment.localPath != null) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(attachment.localPath!),
              width: 58,
              height: 58,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            top: -5,
            right: -5,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: c.accentPrimary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: c.accentOnPrimary,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final isPdf = attachment.mimeType == 'application/pdf' ||
        attachment.fileName.toLowerCase().endsWith('.pdf');
    final estTokens = TokenEstimator.estimateTokens(attachment.textContent ?? '');
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPdf ? Icons.picture_as_pdf_outlined : Icons.description_outlined,
            size: 15,
            color: isPdf ? c.accentWarm : c.textSecondary,
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Text(
                  attachment.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Text(
                '~${TokenEstimator.formatTokenCount(estTokens)} tok',
                style: TextStyle(fontSize: 10.5, color: c.textTertiary),
              ),
            ],
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(Icons.close_rounded, size: 15, color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _CapsuleActionIcon extends StatelessWidget {
  const _CapsuleActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? c.accentWarm.withValues(alpha: 0.18) : c.surfaceElevated,
        shape: CircleBorder(
          side: active ? BorderSide(color: c.accentWarm) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(
              icon,
              size: 19,
              color: active ? c.accentWarm : c.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.trailingClose = false,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool trailingClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: active ? c.surfaceElevated : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(
          color: active ? c.border : c.borderSubtle,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? c.accentWarm : c.textSecondary,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: active ? c.textPrimary : c.textSecondary,
                  ),
                ),
              ),
              if (trailingClose) ...[
                const SizedBox(width: 4),
                Icon(Icons.close_rounded, size: 13, color: c.textTertiary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleSubmitButton extends StatelessWidget {
  const _CircleSubmitButton({
    required this.background,
    required this.foreground,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final Color background;
  final Color foreground;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 19, color: foreground),
          ),
        ),
      ),
    );
  }
}
