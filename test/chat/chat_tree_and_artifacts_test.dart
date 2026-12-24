import 'package:flutter_test/flutter_test.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/artifacts/domain/artifact_detector.dart';
import 'package:plugai/features/chat/domain/chat_tree.dart';

db.Message _msg({
  required String id,
  String? parentId,
  int siblingIndex = 0,
  String role = 'user',
  String content = '',
  int createdAt = 0,
}) {
  return db.Message(
    id: id,
    conversationId: 'c1',
    parentId: parentId,
    siblingIndex: siblingIndex,
    role: role,
    content: content,
    isEstimatedUsage: false,
    status: 'completed',
    createdAt: createdAt,
  );
}

void main() {
  group('ChatTree Branching', () {
    test('resolves active branch path and switches between sibling subtrees', () {
      // Tree:
      // u1 -> a1 (sibling 0) -> u2 -> a2
      //    -> a1_alt (sibling 1)
      final all = [
        _msg(id: 'u1', parentId: null, siblingIndex: 0, role: 'user', content: 'Hi', createdAt: 1),
        _msg(id: 'a1', parentId: 'u1', siblingIndex: 0, role: 'assistant', content: 'Reply A', createdAt: 2),
        _msg(id: 'u2', parentId: 'a1', siblingIndex: 0, role: 'user', content: 'Follow up', createdAt: 3),
        _msg(id: 'a2', parentId: 'u2', siblingIndex: 0, role: 'assistant', content: 'Reply A2', createdAt: 4),
        _msg(id: 'a1_alt', parentId: 'u1', siblingIndex: 1, role: 'assistant', content: 'Reply B (Claude)', createdAt: 5),
      ];

      // Active leaf = a1_alt (branch 2/2)
      final pathB = ChatTree.resolveActivePath(
        allMessages: all,
        attachmentsByMessage: const {},
        currentLeafId: 'a1_alt',
      );
      expect(pathB.map((e) => e.message.id), ['u1', 'a1_alt']);
      expect(pathB[1].siblingCount, 2);
      expect(pathB[1].currentSiblingPosition, 1);
      expect(pathB[1].canGoPrevious, isTrue);
      expect(pathB[1].canGoNext, isFalse);

      // Switch back to branch 1 ('a1') -> should descend to deepest leaf 'a2'
      final restoredLeaf = ChatTree.resolveLeafForBranch(all, 'a1');
      expect(restoredLeaf, 'a2');

      final pathA = ChatTree.resolveActivePath(
        allMessages: all,
        attachmentsByMessage: const {},
        currentLeafId: restoredLeaf,
      );
      expect(pathA.map((e) => e.message.id), ['u1', 'a1', 'u2', 'a2']);
      expect(pathA[1].currentSiblingPosition, 0);
      expect(pathA[1].siblingCount, 2);
    });
  });

  group('ArtifactDetector', () {
    test('detects HTML, SVG, and Mermaid code blocks and ignores Dart', () {
      const markdown = '''
Here is a helper:
```dart
void main() => print('hi');
```

And an interactive widget:
```html
<!DOCTYPE html>
<html><head><title>Pomodoro Timer</title></head><body><h1>25:00</h1></body></html>
```

And a diagram:
```mermaid
sequenceDiagram
  User->>PlugAI: Prompt
  PlugAI->>OpenRouter: Stream SSE
```

And an icon:
```svg
<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/></svg>
```
''';

      final artifacts = ArtifactDetector.extractFromMarkdown(markdown);
      expect(artifacts.length, 3);
      expect(artifacts[0].kind, ArtifactKind.html);
      expect(artifacts[0].title, 'Pomodoro Timer');
      expect(artifacts[1].kind, ArtifactKind.mermaid);
      expect(artifacts[1].title, 'Sequence Diagram');
      expect(artifacts[2].kind, ArtifactKind.svg);

      final sandboxed = ArtifactDetector.buildSandboxedHtml(
        artifacts[0],
        isDark: true,
      );
      expect(sandboxed, contains('Content-Security-Policy'));
      expect(sandboxed, contains("default-src 'none'"));
    });
  });
}
