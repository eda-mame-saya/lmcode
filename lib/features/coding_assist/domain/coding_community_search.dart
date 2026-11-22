/// 許可リスト型コミュニティ検索（09／W1）。

/// tool 結果の本文上限。
const codingCommunitySearchMaxChars = 8000;

/// 1 ヒットの抜粋上限。
const codingCommunitySearchSnippetChars = 400;

/// 許可する検索チャネル。これ以外のホストへは出さない。
enum CodingCommunityChannel {
  stackOverflow('stack_overflow', 'Stack Overflow'),
  githubIssues('github_issues', 'GitHub Issues');

  const CodingCommunityChannel(this.id, this.label);

  final String id;
  final String label;

  static CodingCommunityChannel? tryParse(String? raw) {
    final id = raw?.trim().toLowerCase() ?? '';
    if (id.isEmpty || id == 'auto') return null;
    for (final c in values) {
      if (c.id == id || c.name.toLowerCase() == id) return c;
    }
    if (id == 'so' || id == 'stackoverflow') {
      return CodingCommunityChannel.stackOverflow;
    }
    if (id == 'github' || id == 'gh') {
      return CodingCommunityChannel.githubIssues;
    }
    return null;
  }
}

/// system に足す説明。
const codingCommunitySearchToolPromptBuiltIn = '''
許可リスト型コミュニティ検索（ネット。公式 docs で足りないとき）:
```tool
{"name":"search_community","args":{"query":"Flutter setState during build","channel":"auto"}}
```
任意引数: `"channel":"auto"|"stack_overflow"|"github_issues"`（既定 auto＝両方）。
- 送信してよいのは短い検索語のみ（ソース全文・絶対パス・秘密は送らない）
- エラーを載せるときは正規化済みの要約だけ（行番号・端末パスは除去済みであること）
- 採用回答・クローズ済み Issue を優先して読む。失敗してもローカル調査で続行する
''';

/// 検索クエリを外向き用に最小化する（パス・行番号・長文を落とす）。
String codingSanitizeCommunityQuery(String raw, {int maxChars = 160}) {
  var text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  text = text.replaceAll(RegExp(r'(?:file://)?/(?:Users|home)/[^\s]+'), '');
  text = text.replaceAll(RegExp(r':\d+(?::\d+)?\b'), '');
  text = text.replaceAll(RegExp(r'[A-Za-z]:\\[^\s]+'), '');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length > maxChars) {
    text = text.substring(0, maxChars).trimRight();
  }
  return text;
}

String codingCommunitySearchFormatResult({
  required String query,
  required String channel,
  required List<({String title, String url, String snippet})> hits,
}) {
  final buf = StringBuffer()
    ..writeln('query: $query')
    ..writeln('channel: $channel')
    ..writeln('hits: ${hits.length}')
    ..writeln('---');
  if (hits.isEmpty) {
    buf.writeln('該当なし。ローカル調査で続行してください。');
    return buf.toString().trimRight();
  }
  for (var i = 0; i < hits.length; i++) {
    final h = hits[i];
    var snip = h.snippet.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (snip.length > codingCommunitySearchSnippetChars) {
      snip = '${snip.substring(0, codingCommunitySearchSnippetChars)}…';
    }
    buf
      ..writeln('${i + 1}. ${h.title}')
      ..writeln('   url: ${h.url}')
      ..writeln('   $snip');
  }
  return buf.toString().trimRight();
}
