import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/web_http_client.dart';
import '../domain/coding_community_search.dart';

/// 許可リスト上の公開検索のみ行う（Stack Overflow／GitHub Issues）。
final class CodingCommunitySearchFetcher {
  CodingCommunitySearchFetcher({http.Client? httpClient})
    : _http = httpClient ?? createWebHttpClient();

  final http.Client _http;
  static const _timeout = Duration(seconds: 20);
  static const _userAgent = 'LMCode-coding-assist/1.0 (local; allowlist-search)';

  Future<String> search({
    required String query,
    String channel = 'auto',
  }) async {
    final q = codingSanitizeCommunityQuery(query);
    if (q.isEmpty) {
      return 'query が空、または機微パス除去後に残りませんでした。';
    }
    final selected = CodingCommunityChannel.tryParse(channel);
    final channels = selected == null
        ? CodingCommunityChannel.values
        : [selected];

    final hits = <({String title, String url, String snippet})>[];
    final errors = <String>[];
    for (final ch in channels) {
      try {
        final part = switch (ch) {
          CodingCommunityChannel.stackOverflow => await _searchStackOverflow(q),
          CodingCommunityChannel.githubIssues => await _searchGithubIssues(q),
        };
        hits.addAll(part);
      } catch (e) {
        errors.add('${ch.label}: $e');
      }
    }

    if (hits.isEmpty && errors.isNotEmpty) {
      return codingCommunitySearchFormatResult(
        query: q,
        channel: selected?.id ?? 'auto',
        hits: const [],
      ).replaceFirst(
        '該当なし。ローカル調査で続行してください。',
        '取得失敗（${errors.join(' / ')}）。ローカル調査で続行してください。',
      );
    }

    // 重複 URL を落とす。
    final seen = <String>{};
    final unique = <({String title, String url, String snippet})>[];
    for (final h in hits) {
      if (!seen.add(h.url)) continue;
      unique.add(h);
      if (unique.length >= 8) break;
    }

    var body = codingCommunitySearchFormatResult(
      query: q,
      channel: selected?.id ?? 'auto',
      hits: unique,
    );
    if (body.length > codingCommunitySearchMaxChars) {
      body = '${body.substring(0, codingCommunitySearchMaxChars)}\n…';
    }
    return body;
  }

  Future<List<({String title, String url, String snippet})>>
  _searchStackOverflow(String query) async {
    final uri = Uri.https('api.stackexchange.com', '/2.3/search/advanced', {
      'order': 'desc',
      'sort': 'relevance',
      'q': query,
      'accepted': 'True',
      'site': 'stackoverflow',
      'filter': 'default',
      'pagesize': '5',
    });
    final res = await _http
        .get(uri, headers: {'User-Agent': _userAgent, 'Accept': 'application/json'})
        .timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map) return const [];
    final items = decoded['items'];
    if (items is! List) return const [];
    final out = <({String title, String url, String snippet})>[];
    for (final item in items) {
      if (item is! Map) continue;
      final title = '${item['title'] ?? ''}'.trim();
      final link = '${item['link'] ?? ''}'.trim();
      if (title.isEmpty || link.isEmpty) continue;
      if (!_isAllowedUrl(link, hostSuffix: 'stackoverflow.com')) continue;
      final tags = item['tags'];
      final tagText = tags is List ? tags.map((e) => '$e').join(', ') : '';
      out.add((
        title: _unescape(title),
        url: link,
        snippet: tagText.isEmpty ? 'accepted answer' : 'tags: $tagText',
      ));
    }
    return out;
  }

  Future<List<({String title, String url, String snippet})>>
  _searchGithubIssues(String query) async {
    // 公開 Issue／PR のみ。closed を優先しやすくする。
    final q = '$query is:issue is:closed';
    final uri = Uri.https('api.github.com', '/search/issues', {
      'q': q,
      'per_page': '5',
      'sort': 'relevance',
    });
    final res = await _http
        .get(
          uri,
          headers: {
            'User-Agent': _userAgent,
            'Accept': 'application/vnd.github+json',
          },
        )
        .timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map) return const [];
    final items = decoded['items'];
    if (items is! List) return const [];
    final out = <({String title, String url, String snippet})>[];
    for (final item in items) {
      if (item is! Map) continue;
      final title = '${item['title'] ?? ''}'.trim();
      final htmlUrl = '${item['html_url'] ?? ''}'.trim();
      if (title.isEmpty || htmlUrl.isEmpty) continue;
      if (!_isAllowedUrl(htmlUrl, hostSuffix: 'github.com')) continue;
      final state = '${item['state'] ?? ''}';
      final body = '${item['body'] ?? ''}'.trim().replaceAll(RegExp(r'\s+'), ' ');
      final snip = body.isEmpty
          ? 'state: $state'
          : 'state: $state / ${body.length > 180 ? '${body.substring(0, 180)}…' : body}';
      out.add((title: title, url: htmlUrl, snippet: snip));
    }
    return out;
  }

  bool _isAllowedUrl(String url, {required String hostSuffix}) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == hostSuffix || host.endsWith('.$hostSuffix');
  }

  String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
}
