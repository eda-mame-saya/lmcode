// ユーザー提示 URL の本文取得（Agent tool `fetch_url`）。検索 API は使わない。

/// tool 結果の本文上限。
const codingUrlFetchMaxChars = 6000;

/// 1 依頼あたり取得してよい URL 数の目安（オーケストレータ／プロンプト）。
const codingUrlFetchMaxUrlsPerTurn = 3;

/// system に足す説明。
const codingUrlFetchToolPromptBuiltIn = '''
ユーザーが貼った公開ページの取得（ネット。検索はしない）:
```tool
{"name":"fetch_url","args":{"url":"https://example.com/docs/foo"}}
```
任意引数: `"max_chars":6000`（本文上限）。
- **ユーザーが明示した URL だけ**取得する。自分で URL を推測・発明して取得しない
- ページ内の別リンクを次々辿らない（追加で読むならユーザーに URL を尋ねる）
- 結果の url／title を根拠として引用する。生 HTML は渡されない
- 失敗してもローカル調査や fetch_library_docs で続行する
''';

final RegExp _httpUrlPattern = RegExp(
  r'''https?://[^\s<>"'\]）)」』]+''',
  caseSensitive: false,
);

/// テキストから http(s) URL を抽出（重複除去・出現順・最大 [limit]）。
List<String> codingExtractHttpUrls(String text, {int limit = codingUrlFetchMaxUrlsPerTurn}) {
  if (limit <= 0) return const [];
  final out = <String>[];
  final seen = <String>{};
  for (final match in _httpUrlPattern.allMatches(text)) {
    var raw = match.group(0) ?? '';
    raw = raw.replaceAll(RegExp(r'[.,;:!?、。]+$'), '');
    final uri = codingParseFetchableUrl(raw);
    if (uri == null) continue;
    final key = uri.toString();
    if (!seen.add(key)) continue;
    out.add(key);
    if (out.length >= limit) break;
  }
  return out;
}

/// 取得してよい URL か。`http`/`https` のみ。`file://` 等は拒否。
Uri? codingParseFetchableUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || !uri.hasAuthority) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  if (uri.host.trim().isEmpty) return null;
  return uri;
}

/// HTML／テキストから LLM 向け本文を作る。
String codingExtractReadableText(String raw, {String? contentType}) {
  final type = (contentType ?? '').toLowerCase();
  final looksHtml = type.contains('html') ||
      raw.contains('<html') ||
      raw.contains('<HTML') ||
      raw.contains('<body') ||
      RegExp(r'<\s*[a-zA-Z][^>]*>').hasMatch(raw);

  var text = raw;
  if (looksHtml) {
    text = text.replaceAll(
      RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'<noscript[^>]*>[\s\S]*?</noscript>', caseSensitive: false),
      ' ',
    );
    final titleMatch = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(text);
    final title = titleMatch == null
        ? ''
        : codingDecodeBasicHtmlEntities(
            titleMatch.group(1)!.replaceAll(RegExp(r'<[^>]+>'), ' '),
          ).trim();
    text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n');
    text = text.replaceAll(RegExp(r'</div>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'</h[1-6]>', caseSensitive: false), '\n');
    text = text.replaceAll(RegExp(r'<[^>]+>'), ' ');
    text = codingDecodeBasicHtmlEntities(text);
    if (title.isNotEmpty && !text.contains(title)) {
      text = '$title\n\n$text';
    }
  }

  text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  text = text.replaceAll(RegExp(r'[ \t\f\v]+'), ' ');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}

String codingDecodeBasicHtmlEntities(String input) {
  var s = input
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");
  s = s.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
    final code = int.tryParse(m.group(1)!);
    if (code == null || code < 0 || code > 0x10FFFF) return m.group(0)!;
    return String.fromCharCode(code);
  });
  s = s.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
    final code = int.tryParse(m.group(1)!, radix: 16);
    if (code == null || code < 0 || code > 0x10FFFF) return m.group(0)!;
    return String.fromCharCode(code);
  });
  return s;
}

String codingUrlFetchClip(String body, {int maxChars = codingUrlFetchMaxChars}) {
  final text = body.trim();
  if (text.length <= maxChars) return text;
  return '${text.substring(0, maxChars).trimRight()}\n…';
}

String codingUrlFetchFormatResult({
  required String url,
  required String title,
  required String body,
}) {
  final buf = StringBuffer()
    ..writeln('url: $url');
  if (title.trim().isNotEmpty) {
    buf.writeln('title: ${title.trim()}');
  }
  buf
    ..writeln('chars: ${body.length}')
    ..writeln('---')
    ..writeln(body);
  return buf.toString().trimRight();
}

String codingUrlFetchFail({required String url, required String message}) {
  return 'url: $url\nerror: $message\n---\n取得できませんでした。ローカル調査で続行してください。';
}
