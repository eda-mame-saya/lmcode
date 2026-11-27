import 'package:http/http.dart' as http;

import '../../../core/network/web_http_client.dart';
import '../domain/coding_url_fetch.dart';

/// ユーザー提示 URL を HTTPS で取得し、本文を clip して返す。
final class CodingUrlFetcher {
  CodingUrlFetcher({
    http.Client? httpClient,
    this.maxChars = codingUrlFetchMaxChars,
  }) : _http = httpClient ?? createWebHttpClient();

  final http.Client _http;
  final int maxChars;

  static const _timeout = Duration(seconds: 20);

  Future<String> fetch({
    required String url,
    int? maxChars,
  }) async {
    final uri = codingParseFetchableUrl(url);
    if (uri == null) {
      return codingUrlFetchFail(
        url: url.trim(),
        message: 'http/https の URL のみ取得できます（file:// 等は不可）',
      );
    }

    final limit = maxChars ?? this.maxChars;
    try {
      final response = await _http
          .get(
            uri,
            headers: const {
              'User-Agent': 'LMCode-UrlFetch/1.0',
              'Accept':
                  'text/html,text/plain,application/xhtml+xml;q=0.9,*/*;q=0.1',
            },
          )
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return codingUrlFetchFail(
          url: uri.toString(),
          message: 'HTTP ${response.statusCode}',
        );
      }

      final contentType = response.headers['content-type'] ?? '';
      final lowerType = contentType.toLowerCase();
      if (lowerType.contains('image/') ||
          lowerType.contains('audio/') ||
          lowerType.contains('video/') ||
          lowerType.contains('octet-stream') ||
          lowerType.contains('zip') ||
          lowerType.contains('pdf')) {
        return codingUrlFetchFail(
          url: uri.toString(),
          message: '非テキスト Content-Type（$contentType）のため取得しません',
        );
      }

      final raw = response.body;
      if (raw.trim().isEmpty) {
        return codingUrlFetchFail(
          url: uri.toString(),
          message: '本文が空です',
        );
      }

      final readable = codingExtractReadableText(raw, contentType: contentType);
      if (readable.isEmpty) {
        return codingUrlFetchFail(
          url: uri.toString(),
          message: '本文を抽出できませんでした',
        );
      }

      final title = _guessTitle(readable, raw);
      final body = codingUrlFetchClip(readable, maxChars: limit);
      return codingUrlFetchFormatResult(
        url: uri.toString(),
        title: title,
        body: body,
      );
    } catch (e) {
      return codingUrlFetchFail(
        url: uri.toString(),
        message: '取得失敗: $e',
      );
    }
  }

  String _guessTitle(String readable, String rawHtml) {
    final titleMatch = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(rawHtml);
    if (titleMatch != null) {
      final t = codingDecodeBasicHtmlEntities(
        titleMatch.group(1)!.replaceAll(RegExp(r'<[^>]+>'), ' '),
      ).trim();
      if (t.isNotEmpty) return codingUrlFetchClip(t, maxChars: 200);
    }
    final firstLine = readable.split('\n').firstWhere(
          (l) => l.trim().isNotEmpty,
          orElse: () => '',
        );
    return codingUrlFetchClip(firstLine.trim(), maxChars: 200);
  }
}
