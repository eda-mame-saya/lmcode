import '../data/log_investigate_store.dart';
import 'log_investigate_models.dart';

const logInvestigateRetrieveMaxHits = 8;
const logInvestigateExcerptChars = 400;

const logInvestigateSystemPromptBuiltIn = '''
あなたは CloudWatch 等の運用ログ調査アシスタントです。回答は日本語。

ルール:
1. 事実を述べる前に retrieve_log で Pack を検索する
2. 回答には根拠（チャンク id・時刻・stream・抜粋）を付ける
3. ヒットが無ければ「パック内では見つからない」と述べ、推測で埋めない
4. 仮説は「仮説:」と明示し、根拠と分ける
5. ソースコードの変更案・Begin/End Patch・ファイル作成は出さない
6. 絵文字は使わない

使える tool のみ:
```tool
{"name":"retrieve_log","args":{"query":"ERROR timeout requestId"}}
```
```tool
{"name":"open_log_chunk","args":{"id":"export_json_12","context":2}}
```
''';

const logInvestigateToolPromptBuiltIn = '''
ログ調査（端末内 Pack。外向き送信なし）:
```tool
{"name":"retrieve_log","args":{"query":"5xx status 500","level":"ERROR"}}
```
```tool
{"name":"open_log_chunk","args":{"id":"チャンクID","context":2}}
```
- retrieve_log: 現在の Pack を FTS 検索。任意で level / logStream / from / to（ISO8601）
- open_log_chunk: ヒット id の本文と前後文脈
- 生ログは外に送らない
''';

typedef LogRetrieveFetch =
    Future<String> Function({
      required String query,
      String? level,
      String? logStream,
      String? from,
      String? to,
      int? limit,
    });

typedef LogOpenChunkFetch =
    Future<String> Function({required String id, int? context});

String formatLogSearchHits(List<LogSearchHit> hits, {int excerptChars = logInvestigateExcerptChars}) {
  if (hits.isEmpty) {
    return 'ヒットなし。パック内では該当ログが見つかりませんでした。';
  }
  final buf = StringBuffer()
    ..writeln('【retrieve_log 結果】')
    ..writeln('件数: ${hits.length}');
  for (var i = 0; i < hits.length; i++) {
    final h = hits[i];
    final ts = h.timestamp?.toUtc().toIso8601String() ?? '';
    final body = h.snippet.trim().isNotEmpty ? h.snippet : h.message;
    final excerpt = body.length <= excerptChars
        ? body
        : '${body.substring(0, excerptChars)}…';
    buf
      ..writeln('---')
      ..writeln('${i + 1}. id=${h.id} score=${h.score.toStringAsFixed(3)}')
      ..writeln('timestamp: $ts')
      ..writeln('stream: ${h.logStream}')
      ..writeln('level: ${h.level}')
      ..writeln(excerpt);
  }
  return buf.toString();
}

/// Store への薄い実行ヘルパ（Agent tool から呼ぶ）。
Future<String> logInvestigateRetrieve({
  required LogInvestigateStore store,
  required String packId,
  required String query,
  String? level,
  String? logStream,
  String? from,
  String? to,
  int limit = logInvestigateRetrieveMaxHits,
}) async {
  final q = query.trim();
  if (q.isEmpty) return 'query が空です';
  if (packId.trim().isEmpty) {
    return 'Pack が選択されていません。ログ調査ヘッダから取り込み／選択してください。';
  }
  DateTime? fromDt = DateTime.tryParse(from?.trim() ?? '')?.toUtc();
  DateTime? toDt = DateTime.tryParse(to?.trim() ?? '')?.toUtc();
  final hits = await store.search(
    packId: packId,
    query: q,
    limit: limit,
    from: fromDt,
    to: toDt,
    logStream: logStream,
    level: level,
  );
  return formatLogSearchHits(hits);
}

Future<String> logInvestigateOpenChunk({
  required LogInvestigateStore store,
  required String packId,
  required String id,
  int context = 2,
}) async {
  if (packId.trim().isEmpty) {
    return 'Pack が選択されていません。';
  }
  final cid = id.trim();
  if (cid.isEmpty) return 'id が空です';
  return store.openChunk(packId: packId, chunkId: cid, context: context);
}
