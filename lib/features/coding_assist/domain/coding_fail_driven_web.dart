import 'coding_community_search.dart';
import 'coding_failure_memory.dart';

/// 失敗駆動 Web（09 手法 B／A2）。検証失敗時だけ正規化クエリで事例を取る。

/// 1 回の失敗で投げる検索の上限。
const codingFailDrivenMaxQueries = 2;

/// 1 クエリの最大文字数。
const codingFailDrivenQueryChars = 120;

/// プロンプトに載せる根拠の上限。
const codingFailDrivenEvidenceMaxChars = 6000;

/// 検証ログから、外向き用の短い検索語を最大 [maxQueries] 件作る。
List<String> codingFailDrivenSearchQueries(
  String log, {
  int maxQueries = codingFailDrivenMaxQueries,
  int maxChars = codingFailDrivenQueryChars,
}) {
  final fingerprints = codingVerifyErrorFingerprints(log);
  final out = <String>[];
  final seen = <String>{};
  for (final raw in fingerprints) {
    final q = codingSanitizeCommunityQuery(raw, maxChars: maxChars);
    if (q.length < 8) continue;
    if (!seen.add(q.toLowerCase())) continue;
    out.add(q);
    if (out.length >= maxQueries) break;
  }
  if (out.isNotEmpty) return out;

  // fingerprint が取れないときだけ、正規化行から拾う。
  for (final line in log.replaceAll('\r', '\n').split('\n')) {
    final n = codingNormalizeErrorLine(line);
    final q = codingSanitizeCommunityQuery(n, maxChars: maxChars);
    if (q.length < 12) continue;
    if (!seen.add(q.toLowerCase())) continue;
    out.add(q);
    if (out.length >= maxQueries) break;
  }
  return out;
}

/// 検索結果を再修正プロンプト用の根拠ブロックに整形する。
String codingFailDrivenEvidenceBlock({
  required List<({String query, String result})> hits,
  int maxChars = codingFailDrivenEvidenceMaxChars,
}) {
  if (hits.isEmpty) return '';
  final buf = StringBuffer()
    ..writeln('【失敗駆動の事例検索・参考】')
    ..writeln('検証失敗の正規化語で許可リスト検索した結果。引用 URL を根拠に修正 Patch を出す。')
    ..writeln('検索失敗やノイズがあってもローカル調査で続行する。ソース全文は送っていない。')
    ..writeln('---');
  for (final hit in hits) {
    buf
      ..writeln('### query: ${hit.query}')
      ..writeln(hit.result.trim())
      ..writeln();
  }
  var out = buf.toString().trimRight();
  if (out.length > maxChars) {
    out = '${out.substring(0, maxChars)}\n…';
  }
  return out;
}

/// 事例が取れなかったときの短い注記（プロンプト用）。
String codingFailDrivenSkippedNote(String reason) {
  final r = reason.trim();
  if (r.isEmpty) return '';
  return '【失敗駆動の事例検索】$r。ローカル調査だけで修正を続ける。';
}
