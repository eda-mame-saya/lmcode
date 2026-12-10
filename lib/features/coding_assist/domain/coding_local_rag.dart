import 'dart:convert';

/// ローカル RAG／上流メモ（11 R2／R3）。

const codingLocalRetrieveMaxChars = 8000;
const codingLocalRetrieveChunkChars = 1200;
const codingLocalRetrieveMaxHits = 8;

const codingLocalRetrieveToolPromptBuiltIn = '''
ワークスペース内のローカル参照（端末内。md／README 等）:
```tool
{"name":"retrieve_local","args":{"query":"認証フロー 制約"}}
```
- WS 内の設計 md・README・メモから関連抜粋を返す（ネットなし）
- 実装マップ（AGENTS.md / `.agent/map/`）があれば優先して参照する
- ソース全文のクラウド送信はしない
''';

const codingUpstreamMemoToolPromptBuiltIn = '''
上流メモ（要件・制約・用語・決定事項。端末内）:
```tool
{"name":"save_upstream_memo","args":{"title":"用語: テナント","body":"1顧客＝1テナント。共有DB禁止"}}
```
```tool
{"name":"retrieve_upstream_memo","args":{"query":"テナント"}}
```
- プロジェクト固有の決定はここに残し、Agent が参照する
- 外には送らない
''';

/// 索引用チャンク。
final class CodingLocalRagChunk {
  const CodingLocalRagChunk({
    required this.path,
    required this.body,
  });

  final String path;
  final String body;
}

/// 上流メモ1件。
final class CodingUpstreamMemo {
  const CodingUpstreamMemo({
    required this.id,
    required this.title,
    required this.body,
    required this.updatedAtMs,
  });

  final String id;
  final String title;
  final String body;
  final int updatedAtMs;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'updatedAtMs': updatedAtMs,
  };

  factory CodingUpstreamMemo.fromJson(Map<String, dynamic> json) {
    return CodingUpstreamMemo(
      id: '${json['id'] ?? ''}',
      title: '${json['title'] ?? ''}',
      body: '${json['body'] ?? ''}',
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// [query] に関連するチャンクをスコア順に返す。
String codingLocalRetrieve({
  required String query,
  required List<CodingLocalRagChunk> chunks,
  int maxChars = codingLocalRetrieveMaxChars,
  int maxHits = codingLocalRetrieveMaxHits,
}) {
  final q = query.trim();
  if (q.isEmpty) return 'query が空です';
  if (chunks.isEmpty) {
    return '索引が空です。README／設計 md が WS にあるか確認してください。';
  }

  final tokens = _tokens(q);
  final scored = <({int score, CodingLocalRagChunk chunk})>[
    for (final c in chunks)
      (score: _score(c, tokens, q), chunk: c),
  ]..sort((a, b) => b.score.compareTo(a.score));

  final buf = StringBuffer()
    ..writeln('query: $q')
    ..writeln('---');
  var used = buf.length;
  var hits = 0;
  for (final item in scored) {
    if (item.score <= 0 && hits > 0) break;
    if (hits >= maxHits) break;
    var body = item.chunk.body.trim();
    if (body.isEmpty) continue;
    if (body.length > codingLocalRetrieveChunkChars) {
      body = '${body.substring(0, codingLocalRetrieveChunkChars)}\n…';
    }
    final block = '## ${item.chunk.path}\n$body\n';
    if (used + block.length > maxChars) {
      if (hits == 0) {
        buf.write(block.substring(0, maxChars - used));
        hits = 1;
      }
      break;
    }
    buf.write(block);
    used += block.length;
    hits++;
  }
  if (hits == 0) {
    buf.writeln('該当なし。キーワードを変えるか、直近ファイルを read_file してください。');
  }
  return buf.toString().trimRight();
}

/// メモ一覧から [query] で抜粋。
String codingRetrieveUpstreamMemos({
  required String query,
  required List<CodingUpstreamMemo> memos,
  int maxChars = codingLocalRetrieveMaxChars,
  int maxHits = codingLocalRetrieveMaxHits,
}) {
  final q = query.trim();
  if (memos.isEmpty) {
    return '上流メモはまだありません。save_upstream_memo で保存できます。';
  }
  if (q.isEmpty) {
    final buf = StringBuffer()..writeln('memos: ${memos.length}')..writeln('---');
    var used = buf.length;
    for (final m in memos.take(maxHits)) {
      final block = '## ${m.title}\n${m.body.trim()}\n';
      if (used + block.length > maxChars) break;
      buf.write(block);
      used += block.length;
    }
    return buf.toString().trimRight();
  }

  final chunks = [
    for (final m in memos)
      CodingLocalRagChunk(path: m.title, body: '${m.title}\n${m.body}'),
  ];
  return codingLocalRetrieve(
    query: q,
    chunks: chunks,
    maxChars: maxChars,
    maxHits: maxHits,
  );
}

/// テキストを索引チャンクへ分割する。
List<CodingLocalRagChunk> codingSplitLocalRagText({
  required String path,
  required String text,
  int chunkChars = codingLocalRetrieveChunkChars,
}) {
  final body = text.trim();
  if (body.isEmpty) return const [];
  final parts = body.split(RegExp(r'\n{2,}'));
  final out = <CodingLocalRagChunk>[];
  final buf = StringBuffer();
  for (final part in parts) {
    final p = part.trim();
    if (p.isEmpty) continue;
    if (buf.isEmpty) {
      buf.write(p);
      continue;
    }
    if (buf.length + p.length + 2 <= chunkChars) {
      buf
        ..writeln()
        ..writeln()
        ..write(p);
    } else {
      out.add(CodingLocalRagChunk(path: path, body: buf.toString()));
      buf
        ..clear()
        ..write(p);
    }
  }
  if (buf.isNotEmpty) {
    out.add(CodingLocalRagChunk(path: path, body: buf.toString()));
  }
  return out;
}

String codingUpstreamMemosToJson(List<CodingUpstreamMemo> memos) {
  return const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'memos': [for (final m in memos) m.toJson()],
  });
}

List<CodingUpstreamMemo> codingUpstreamMemosFromJson(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return const [];
    final list = decoded['memos'];
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map<String, dynamic>)
          CodingUpstreamMemo.fromJson(item)
        else if (item is Map)
          CodingUpstreamMemo.fromJson(Map<String, dynamic>.from(item)),
    ];
  } catch (_) {
    return const [];
  }
}

List<String> _tokens(String query) {
  final raw = query.toLowerCase().split(RegExp(r'[^a-z0-9_\.\+\-ぁ-んァ-ン一-龥]+'));
  return [
    for (final t in raw)
      if (t.length >= 2) t,
  ];
}

int _score(CodingLocalRagChunk chunk, List<String> tokens, String query) {
  final lower = '${chunk.path}\n${chunk.body}'.toLowerCase();
  var score = 0;
  final q = query.toLowerCase();
  if (q.length >= 2 && lower.contains(q)) score += 5;
  for (final t in tokens) {
    if (lower.contains(t)) score += 2;
  }
  final pathLower = chunk.path.toLowerCase();
  if (pathLower.contains('readme')) score += 1;
  if (pathLower == 'agents.md' || pathLower.endsWith('/agents.md')) {
    score += 3;
  }
  if (pathLower.contains('.agent/map')) score += 4;
  return score;
}
