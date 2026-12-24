import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugai/core/security/secure_storage_service.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/utils/pdf_extractor.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/backup/data/backup_service.dart';
import 'package:plugai/features/memory/data/memory_repository.dart';
import 'package:plugai/features/search/data/web_search_service.dart';
import 'package:plugai/features/voice/data/voice_service.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

class _MockDioAdapter implements HttpClientAdapter {
  _MockDioAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('WebSearchService', () {
    test('parses DuckDuckGo HTML results and unwraps uddg redirect URLs', () {
      const html = '''
        <div class="result">
          <a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fflutter.dev%2Fdocs&rut=abc">Flutter <b>Docs</b></a>
          <a class="result__snippet">Build apps for any screen with Flutter.</a>
        </div>
        <div class="result">
          <a class="result__a" href="https://dart.dev/guides">Dart Language</a>
          <div class="result__snippet">Client-optimized language for fast apps.</div>
        </div>
      ''';

      final results = WebSearchService.parseDuckDuckGoHtml(html, maxResults: 5);
      expect(results.length, 2);
      expect(results[0].url, 'https://flutter.dev/docs');
      expect(results[0].domain, 'flutter.dev');
      expect(results[0].title, 'Flutter Docs');
      expect(results[0].snippet, 'Build apps for any screen with Flutter.');
      expect(results[1].url, 'https://dart.dev/guides');

      final block = WebSearchService.formatGroundingBlock(results);
      expect(block, contains('<web_search_results>'));
      expect(block, contains('[1] Flutter Docs (flutter.dev)'));
      expect(block, contains('[2] Dart Language (dart.dev)'));
    });

    test('queries Tavily and Brave APIs using keys from ApiKeyVault', () async {
      final vault = InMemoryApiKeyVault();
      await vault.writeKey('search_tavily', 'tvly-test-123');
      await vault.writeKey('search_brave', 'BSA-test-456');

      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _MockDioAdapter((opts) async {
        if (opts.path.contains('api.tavily.com')) {
          final body = jsonDecode(opts.data as String) as Map<String, dynamic>;
          expect(body['api_key'], 'tvly-test-123');
          return ResponseBody.fromString(
            jsonEncode({
              'results': [
                {
                  'title': 'Tavily Hit',
                  'url': 'https://example.com/news',
                  'content': 'Latest update',
                },
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        if (opts.path.contains('api.search.brave.com')) {
          expect(opts.headers['X-Subscription-Token'], 'BSA-test-456');
          return ResponseBody.fromString(
            jsonEncode({
              'web': {
                'results': [
                  {
                    'title': 'Brave Hit',
                    'url': 'https://www.brave.com/search',
                    'description': 'Private search result',
                  },
                ],
              },
            }),
            200,
            headers: {Headers.contentTypeHeader: ['application/json']},
          );
        }
        return ResponseBody.fromString('not found', 404);
      });

      final service = WebSearchService(vault: vault, dio: dio);
      final tavilyRes = await service.search(
        'flutter 3.50',
        provider: WebSearchProviderType.tavily,
      );
      expect(tavilyRes.single.title, 'Tavily Hit');
      expect(tavilyRes.single.domain, 'example.com');

      final braveRes = await service.search(
        'plugai',
        provider: WebSearchProviderType.brave,
      );
      expect(braveRes.single.title, 'Brave Hit');
      expect(braveRes.single.domain, 'brave.com');
    });
  });

  group('MemoryRepository & Backup v2', () {
    test('stores, toggles, formats system prompt block, and round-trips in JSON backup', () async {
      final database = db.AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repo = MemoryRepository(database);

      final m1 = await repo.addMemory(content: 'User is a Flutter developer in Indonesia');
      final m2 = await repo.addMemory(content: 'Prefers concise Indonesian answers');
      await repo.updateMemory(m2.id, isEnabled: false);

      final enabled = await repo.getEnabledMemories();
      expect(enabled.length, 1);
      expect(enabled.single.id, m1.id);

      final promptBlock = MemoryRepository.formatMemoriesForSystemPrompt(enabled);
      expect(promptBlock, contains('<user_memory>'));
      expect(promptBlock, contains('Flutter developer in Indonesia'));
      expect(promptBlock, isNot(contains('Prefers concise')));

      // JSON backup round-trip includes memories
      final backup = BackupService(database);
      final jsonStr = await backup.exportFullJson(const AppSettings());
      expect(jsonStr, contains('Flutter developer in Indonesia'));

      final freshDb = db.AppDatabase(NativeDatabase.memory());
      addTearDown(freshDb.close);
      await BackupService(freshDb).importFullJson(jsonStr, mode: ImportMode.replace);
      final restored = await freshDb.select(freshDb.memories).get();
      expect(restored.length, 2);
    });

    test('parses auto-extracted facts JSON safely even inside markdown fences', () {
      const raw = '```json\n["Uses Riverpod and Drift", "Building PlugAI mobile app"]\n```';
      final parsed = MemoryRepository.parseExtractedFacts(raw);
      expect(parsed, ['Uses Riverpod and Drift', 'Building PlugAI mobile app']);
    });
  });

  group('PdfExtractor', () {
    test('extracts multi-page text from PDF bytes inside Isolate', () async {
      final doc = PdfDocument();
      final font = PdfStandardFont(PdfFontFamily.helvetica, 12);
      doc.pages.add().graphics.drawString('Hello PlugAI Page One', font);
      doc.pages.add().graphics.drawString('Second Page Summary', font);
      final bytes = Uint8List.fromList(await doc.save());
      doc.dispose();

      final result = await PdfExtractor.extractFromBytes(bytes);
      expect(result.pageCount, 2);
      expect(result.truncated, isFalse);
      expect(result.text, contains('--- Page 1 ---'));
      expect(result.text, contains('Hello PlugAI Page One'));
      expect(result.text, contains('--- Page 2 ---'));
      expect(result.text, contains('Second Page Summary'));
    });
  });

  group('MarkdownSpeechCleaner', () {
    test('strips code blocks, citations, markdown symbols, and URLs cleanly', () {
      const md = '''
## Summary
Here is **important** info [1] from [Flutter Docs](https://flutter.dev).

```dart
void main() => print('code');
```

Formula: \$E = mc^2\$
''';
      final spoken = MarkdownSpeechCleaner.clean(md);
      expect(spoken, contains('Summary'));
      expect(spoken, contains('important'));
      expect(spoken, contains('Flutter Docs'));
      expect(spoken, contains('Code block omitted.'));
      expect(spoken, isNot(contains('https://flutter.dev')));
      expect(spoken, isNot(contains('[1]')));
      expect(spoken, isNot(contains('**')));
    });
  });
}
