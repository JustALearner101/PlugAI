import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:plugai/features/backup/data/backup_service.dart';
import 'package:plugai/features/chat/data/chat_repository.dart';
import 'package:plugai/features/chat/presentation/chat_controller.dart';
import 'package:share_plus/share_plus.dart';

class ChatDrawer extends ConsumerStatefulWidget {
  const ChatDrawer({super.key});

  @override
  ConsumerState<ChatDrawer> createState() => _ChatDrawerState();
}

class _ChatDrawerState extends ConsumerState<ChatDrawer> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<db.SearchHit>? _searchHits;
  bool _searching = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _searchHits = null;
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 180), () async {
      final hits =
          await ref.read(appDatabaseProvider).searchConversations(q);
      if (!mounted) return;
      setState(() {
        _searchHits = hits;
        _searching = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final activeId = ref.watch(activeConversationIdProvider);
    final conversations =
        ref.watch(conversationsStreamProvider).value ?? const [];

    return Drawer(
      width: (MediaQuery.sizeOf(context).width * 0.84).clamp(280.0, 340.0),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: _onSearchChanged,
                      style: Theme.of(context).textTheme.bodyMedium,
                      decoration: InputDecoration(
                        hintText: 'Search chats…',
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: c.textTertiary,
                        ),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: c.textTertiary,
                                ),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                        isDense: true,
                        filled: true,
                        fillColor: c.surface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(color: c.borderSubtle),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(color: c.borderSubtle),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(color: c.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PlugCircleIconButton(
                    icon: Icons.edit_square,
                    tooltip: 'New chat',
                    size: 38,
                    iconSize: 18,
                    onTap: () {
                      Navigator.pop(context);
                      ref.read(chatControllerProvider).startNewChat();
                    },
                  ),
                ],
              ),
            ),

            Expanded(
              child: _searchHits != null
                  ? _buildSearchResults(context)
                  : _buildHistoryList(context, conversations, activeId),
            ),

            Divider(height: 1, color: c.borderSubtle),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _DrawerNavItem(
                    icon: Icons.hub_outlined,
                    label: 'Providers & Models',
                    onTap: () {
                      Navigator.pop(context);
                      context.push('/providers');
                    },
                  ),
                  _DrawerNavItem(
                    icon: Icons.auto_awesome_outlined,
                    label: 'Personas',
                    onTap: () {
                      Navigator.pop(context);
                      context.push('/personas');
                    },
                  ),
                  _DrawerNavItem(
                    icon: Icons.psychology_outlined,
                    label: 'Memory',
                    onTap: () {
                      Navigator.pop(context);
                      context.push('/memory');
                    },
                  ),
                  _DrawerNavItem(
                    icon: Icons.bar_chart_rounded,
                    label: 'Usage & Cost',
                    onTap: () {
                      Navigator.pop(context);
                      context.push('/usage');
                    },
                  ),
                  _DrawerNavItem(
                    icon: Icons.settings_outlined,
                    label: 'Settings & Backup',
                    onTap: () {
                      Navigator.pop(context);
                      context.push('/settings');
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults(BuildContext context) {
    final c = context.colors;
    if (_searching) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final hits = _searchHits ?? const [];
    if (hits.isEmpty) {
      return Center(
        child: Text(
          'No matches found',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      itemCount: hits.length,
      itemBuilder: (ctx, i) {
        final hit = hits[i];
        return Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Navigator.pop(context);
              ref.read(chatControllerProvider).stopGeneration();
              ref.read(temporaryChatModeProvider.notifier).set(false);
              ref
                  .read(activeConversationIdProvider.notifier)
                  .select(hit.conversationId);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hit.conversationTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hit.snippet.replaceAll('«', '').replaceAll('»', ''),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHistoryList(
    BuildContext context,
    List<db.Conversation> conversations,
    String? activeId,
  ) {
    final c = context.colors;
    if (conversations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Your conversations live locally on this device.',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: c.textTertiary),
          ),
        ),
      );
    }

    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfYesterday = startOfToday.subtract(const Duration(days: 1));
    final startOfWeek = startOfToday.subtract(const Duration(days: 7));

    final pinned = <db.Conversation>[];
    final today = <db.Conversation>[];
    final yesterday = <db.Conversation>[];
    final week = <db.Conversation>[];
    final older = <db.Conversation>[];

    for (final conv in conversations) {
      if (conv.isPinned) {
        pinned.add(conv);
        continue;
      }
      final dt = DateTime.fromMillisecondsSinceEpoch(conv.updatedAt);
      if (!dt.isBefore(startOfToday)) {
        today.add(conv);
      } else if (!dt.isBefore(startOfYesterday)) {
        yesterday.add(conv);
      } else if (!dt.isBefore(startOfWeek)) {
        week.add(conv);
      } else {
        older.add(conv);
      }
    }

    final sections = <(String, List<db.Conversation>)>[
      if (pinned.isNotEmpty) ('Pinned', pinned),
      if (today.isNotEmpty) ('Today', today),
      if (yesterday.isNotEmpty) ('Yesterday', yesterday),
      if (week.isNotEmpty) ('Previous 7 Days', week),
      if (older.isNotEmpty) ('Older', older),
    ];

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      children: [
        for (final (label, items) in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 5),
            child: Text(
              label.toUpperCase(),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w600,
                    color: c.textTertiary,
                  ),
            ),
          ),
          for (final conv in items)
            _ConversationRow(
              conversation: conv,
              selected: conv.id == activeId,
              onTap: () {
                Navigator.pop(context);
                ref.read(chatControllerProvider).stopGeneration();
                ref.read(temporaryChatModeProvider.notifier).set(false);
                ref
                    .read(activeConversationIdProvider.notifier)
                    .select(conv.id);
              },
              onLongPress: () => _showConvMenu(context, conv),
            ),
        ],
      ],
    );
  }

  void _showConvMenu(BuildContext context, db.Conversation conv) {
    showPlugActionSheet(
      context,
      title: conv.title,
      actions: [
        PlugSheetAction(
          icon: conv.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
          label: conv.isPinned ? 'Unpin' : 'Pin to top',
          onTap: () => ref.read(chatRepositoryProvider).updateConversation(
                conv.id,
                isPinned: !conv.isPinned,
              ),
        ),
        PlugSheetAction(
          icon: Icons.edit_outlined,
          label: 'Rename',
          onTap: () => _renameConversation(context, conv),
        ),
        PlugSheetAction(
          icon: Icons.ios_share_rounded,
          label: 'Export as Markdown (.md)',
          onTap: () async {
            final md = await ref
                .read(backupServiceProvider)
                .exportConversationToMarkdown(conv.id);
            final dir = await getTemporaryDirectory();
            final file =
                File(p.join(dir.path, 'chat_${conv.id.substring(0, 6)}.md'));
            await file.writeAsString(md);
            await SharePlus.instance.share(
              ShareParams(files: [XFile(file.path)], subject: conv.title),
            );
          },
        ),
        PlugSheetAction(
          icon: Icons.archive_outlined,
          label: 'Archive',
          onTap: () {
            if (ref.read(activeConversationIdProvider) == conv.id) {
              ref.read(activeConversationIdProvider.notifier).select(null);
            }
            ref.read(chatRepositoryProvider).updateConversation(
                  conv.id,
                  isArchived: true,
                );
            PlugToast.show(context, 'Conversation archived');
          },
        ),
        PlugSheetAction(
          icon: Icons.delete_outline_rounded,
          label: 'Delete',
          destructive: true,
          onTap: () {
            if (ref.read(activeConversationIdProvider) == conv.id) {
              ref.read(activeConversationIdProvider.notifier).select(null);
            }
            ref.read(chatRepositoryProvider).deleteConversation(conv.id);
            PlugToast.show(context, 'Conversation deleted');
          },
        ),
      ],
    );
  }

  Future<void> _renameConversation(
    BuildContext context,
    db.Conversation conv,
  ) async {
    final next = await showPlugPromptSheet(
      context,
      title: 'Rename Conversation',
      initialValue: conv.title,
      hint: 'Conversation title',
      confirmLabel: 'Save',
    );
    if (next != null && next.isNotEmpty) {
      await ref.read(chatRepositoryProvider).updateConversation(
            conv.id,
            title: next,
          );
    }
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.conversation,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final db.Conversation conversation;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.surfaceElevated : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              if (conversation.isPinned) ...[
                Icon(Icons.push_pin_rounded, size: 13, color: c.textTertiary),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  conversation.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerNavItem extends StatelessWidget {
  const _DrawerNavItem({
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
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 19, color: c.textSecondary),
              const SizedBox(width: 12),
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
