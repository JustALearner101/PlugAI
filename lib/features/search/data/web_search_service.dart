import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/security/secure_storage_service.dart';

enum WebSearchProviderType {
  duckDuckGo('duckduckgo', 'DuckDuckGo (Zero-Key)'),
  tavily('tavily', 'Tavily API (BYOK)'),
  brave('brave', 'Brave Search API (BYOK)');

  const WebSearchProviderType(this.id, this.label);

  final String id;
  final String label;

  bool get requiresApiKey => this != WebSearchProviderType.duckDuckGo;

  String get vaultKeyRef => 'search_$id';

  static WebSearchProviderType fromId(String? id) {
    return WebSearchProviderType.values.firstWhere(
      (e) => e.id == id,
      orElse: () => WebSearchProviderType.duckDuckGo,
    );
  }
}

class WebSearchResult {
  const WebSearchResult({
    required this.title,
    required this.url,
    required this.snippet,
    required this.domain,
  });

  final String title;
  final String url;
  final String snippet;
  final String domain;

  Map<String, dynamic> toJson() => {
        'title': title,
        'url': url,
        'snippet': snippet,
        'domain': domain,
      };

  factory WebSearchResult.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] as String?) ?? '';
    return WebSearchResult(
      title: (json['title'] as String?) ?? url,
      url: url,
      snippet: (json['snippet'] as String?) ?? '',
      domain: (json['domain'] as String?) ?? extractDomain(url),
    );
  }

  static String extractDomain(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.host.isEmpty) return rawUrl;
    return uri.host.replaceFirst(RegExp(r'^www\.'), '');
  }

  static List<WebSearchResult> decodeList(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const [];
    try {
      final list = jsonDecode(rawJson);
      if (list is List) {
        return list
            .whereType<Map<String, dynamic>>()
            .map(WebSearchResult.fromJson)
            .where((r) => r.url.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static String encodeList(List<WebSearchResult> results) {
    return jsonEncode(results.map((r) => r.toJson()).toList());
  }
}

class WebSearchService {
  WebSearchService({
    required this.vault,
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                validateStatus: (_) => true,
              ),
            );

  final ApiKeyVault vault;
  final Dio _dio;

  Future<List<WebSearchResult>> search(
    String query, {
    required WebSearchProviderType provider,
    int maxResults = 5,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return const [];

    return switch (provider) {
      WebSearchProviderType.duckDuckGo =>
        _searchDuckDuckGo(cleanQuery, maxResults: maxResults),
      WebSearchProviderType.tavily =>
        _searchTavily(cleanQuery, maxResults: maxResults),
      WebSearchProviderType.brave =>
        _searchBrave(cleanQuery, maxResults: maxResults),
    };
  }

  Future<List<WebSearchResult>> _searchDuckDuckGo(
    String query, {
    required int maxResults,
  }) async {
    final response = await _dio.get<String>(
      'https://html.duckduckgo.com/html/',
      queryParameters: {'q': query},
      options: Options(
        headers: const {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36',
          'Accept-Language': 'en-US,en;q=0.9,id;q=0.8',
        },
        responseType: ResponseType.plain,
      ),
    );
    if (response.statusCode != 200 || response.data == null) {
      return const [];
    }
    return parseDuckDuckGoHtml(response.data!, maxResults: maxResults);
  }

  Future<List<WebSearchResult>> _searchTavily(
    String query, {
    required int maxResults,
  }) async {
    final apiKey = await vault.readKey(WebSearchProviderType.tavily.vaultKeyRef);
    if (apiKey == null || apiKey.trim().isEmpty) {
      // Fall back gracefully to zero-key DuckDuckGo if user forgot Tavily key
      return _searchDuckDuckGo(query, maxResults: maxResults);
    }

    final response = await _dio.post<dynamic>(
      'https://api.tavily.com/search',
      data: jsonEncode({
        'api_key': apiKey.trim(),
        'query': query,
        'max_results': maxResults,
        'search_depth': 'basic',
      }),
      options: Options(
        headers: const {'Content-Type': 'application/json'},
      ),
    );
    if (response.statusCode != 200) return const [];
    final data = response.data is String
        ? jsonDecode(response.data as String)
        : response.data;
    if (data is! Map<String, dynamic>) return const [];

    final rawList = (data['results'] as List?) ?? const [];
    return rawList.whereType<Map<String, dynamic>>().take(maxResults).map((m) {
      final url = (m['url'] as String?) ?? '';
      return WebSearchResult(
        title: (m['title'] as String?)?.trim() ?? url,
        url: url,
        snippet: (m['content'] as String?)?.trim() ?? '',
        domain: WebSearchResult.extractDomain(url),
      );
    }).where((r) => r.url.isNotEmpty).toList();
  }

  Future<List<WebSearchResult>> _searchBrave(
    String query, {
    required int maxResults,
  }) async {
    final apiKey = await vault.readKey(WebSearchProviderType.brave.vaultKeyRef);
    if (apiKey == null || apiKey.trim().isEmpty) {
      return _searchDuckDuckGo(query, maxResults: maxResults);
    }

    final response = await _dio.get<dynamic>(
      'https://api.search.brave.com/res/v1/web/search',
      queryParameters: {'q': query, 'count': maxResults},
      options: Options(
        headers: {
          'Accept': 'application/json',
          'X-Subscription-Token': apiKey.trim(),
        },
      ),
    );
    if (response.statusCode != 200) return const [];
    final data = response.data is String
        ? jsonDecode(response.data as String)
        : response.data;
    if (data is! Map<String, dynamic>) return const [];

    final web = data['web'];
    final rawList =
        web is Map<String, dynamic> ? (web['results'] as List?) ?? const [] : const [];
    return rawList.whereType<Map<String, dynamic>>().take(maxResults).map((m) {
      final url = (m['url'] as String?) ?? '';
      return WebSearchResult(
        title: (m['title'] as String?)?.trim() ?? url,
        url: url,
        snippet: (m['description'] as String?)?.trim() ?? '',
        domain: WebSearchResult.extractDomain(url),
      );
    }).where((r) => r.url.isNotEmpty).toList();
  }

  /// Parses DuckDuckGo lightweight HTML search result blocks cleanly.
  static List<WebSearchResult> parseDuckDuckGoHtml(
    String html, {
    int maxResults = 5,
  }) {
    final linkRegex = RegExp(
      r'<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final snippetRegex = RegExp(
      r'class="result__snippet"[^>]*>([\s\S]*?)</(?:a|div|span)>',
      caseSensitive: false,
    );

    final linkMatches = linkRegex.allMatches(html).toList();
    final snippetMatches = snippetRegex.allMatches(html).toList();
    final results = <WebSearchResult>[];

    for (var i = 0; i < linkMatches.length && results.length < maxResults; i++) {
      final rawHref = _unescapeHtml(linkMatches[i].group(1) ?? '');
      final resolvedUrl = _resolveDuckDuckGoRedirect(rawHref);
      if (!resolvedUrl.startsWith('http://') &&
          !resolvedUrl.startsWith('https://')) {
        continue;
      }

      final title = _stripHtmlTags(_unescapeHtml(linkMatches[i].group(2) ?? ''));
      final snippet = i < snippetMatches.length
          ? _stripHtmlTags(_unescapeHtml(snippetMatches[i].group(1) ?? ''))
          : '';

      if (title.isEmpty) continue;
      results.add(
        WebSearchResult(
          title: title,
          url: resolvedUrl,
          snippet: snippet,
          domain: WebSearchResult.extractDomain(resolvedUrl),
        ),
      );
    }
    return results;
  }

  static String _resolveDuckDuckGoRedirect(String href) {
    final normalized = href.startsWith('//') ? 'https:$href' : href;
    final uri = Uri.tryParse(normalized);
    if (uri != null && uri.queryParameters.containsKey('uddg')) {
      return uri.queryParameters['uddg'] ?? normalized;
    }
    return normalized;
  }

  static String _stripHtmlTags(String input) {
    return input
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _unescapeHtml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#x27;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ');
  }

  static String formatGroundingBlock(List<WebSearchResult> results) {
    if (results.isEmpty) return '';
    final buf = StringBuffer();
    buf.writeln('<web_search_results>');
    buf.writeln(
      'Current date: ${DateTime.now().toUtc().toIso8601String().split('T').first}. '
      'Use these live web results to answer accurately and cite sources inline like [1], [2].',
    );
    for (var i = 0; i < results.length; i++) {
      final r = results[i];
      buf.writeln('[${i + 1}] ${r.title} (${r.domain})');
      buf.writeln('URL: ${r.url}');
      if (r.snippet.isNotEmpty) buf.writeln('Snippet: ${r.snippet}');
      buf.writeln();
    }
    buf.writeln('</web_search_results>');
    return buf.toString();
  }
}

final webSearchServiceProvider = Provider<WebSearchService>((ref) {
  return WebSearchService(vault: ref.watch(apiKeyVaultProvider));
});
