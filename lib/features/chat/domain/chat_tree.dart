import 'package:plugai/database/app_database.dart' as db;

class ChatThreadItem {
  const ChatThreadItem({
    required this.message,
    required this.attachments,
    required this.siblingIds,
    required this.currentSiblingPosition,
  });

  final db.Message message;
  final List<db.Attachment> attachments;
  final List<String> siblingIds;
  final int currentSiblingPosition; // 0-based

  int get siblingCount => siblingIds.length;
  bool get hasBranches => siblingIds.length > 1;
  bool get canGoPrevious => currentSiblingPosition > 0;
  bool get canGoNext => currentSiblingPosition < siblingIds.length - 1;
}

/// Tree helper for parent-child message branching (`< 2 / 3 >` navigation).
class ChatTree {
  ChatTree._();

  /// Resolves the linear active conversation path from root to [currentLeafId].
  /// If [currentLeafId] is null or missing, falls back to the latest message.
  static List<ChatThreadItem> resolveActivePath({
    required List<db.Message> allMessages,
    required Map<String, List<db.Attachment>> attachmentsByMessage,
    String? currentLeafId,
  }) {
    if (allMessages.isEmpty) return const [];

    final byId = <String, db.Message>{};
    final childrenByParent = <String?, List<db.Message>>{};

    for (final m in allMessages) {
      byId[m.id] = m;
      childrenByParent.putIfAbsent(m.parentId, () => []).add(m);
    }

    for (final siblings in childrenByParent.values) {
      siblings.sort((a, b) {
        final idxCmp = a.siblingIndex.compareTo(b.siblingIndex);
        if (idxCmp != 0) return idxCmp;
        return a.createdAt.compareTo(b.createdAt);
      });
    }

    db.Message? leaf =
        currentLeafId != null ? byId[currentLeafId] : null;
    if (leaf == null) {
      final sorted = [...allMessages]
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      leaf = sorted.last;
    }

    // Walk up from leaf to root, guarding against accidental cycles
    final reversedPath = <db.Message>[];
    final visited = <String>{};
    db.Message? cursor = leaf;
    while (cursor != null && visited.add(cursor.id)) {
      reversedPath.add(cursor);
      cursor = cursor.parentId != null ? byId[cursor.parentId] : null;
    }

    final ordered = reversedPath.reversed.toList();
    return ordered.map((m) {
      final siblings = childrenByParent[m.parentId] ?? [m];
      final siblingIds = siblings.map((s) => s.id).toList();
      final pos = siblingIds.indexOf(m.id);
      return ChatThreadItem(
        message: m,
        attachments: attachmentsByMessage[m.id] ?? const [],
        siblingIds: siblingIds,
        currentSiblingPosition: pos < 0 ? 0 : pos,
      );
    }).toList();
  }

  /// Given a target sibling message ID, descends to the most recent leaf in
  /// that subtree so switching branches restores the full downstream thread.
  static String resolveLeafForBranch(
    List<db.Message> allMessages,
    String targetMessageId,
  ) {
    final childrenByParent = <String?, List<db.Message>>{};
    for (final m in allMessages) {
      childrenByParent.putIfAbsent(m.parentId, () => []).add(m);
    }
    for (final children in childrenByParent.values) {
      children.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    var currentId = targetMessageId;
    final visited = <String>{currentId};
    while (true) {
      final children = childrenByParent[currentId];
      if (children == null || children.isEmpty) break;
      final next = children.first.id;
      if (!visited.add(next)) break;
      currentId = next;
    }
    return currentId;
  }

  /// Computes next sibling index under [parentId].
  static int nextSiblingIndex(
    List<db.Message> allMessages,
    String? parentId,
  ) {
    var maxIdx = -1;
    for (final m in allMessages) {
      if (m.parentId == parentId && m.siblingIndex > maxIdx) {
        maxIdx = m.siblingIndex;
      }
    }
    return maxIdx + 1;
  }
}
