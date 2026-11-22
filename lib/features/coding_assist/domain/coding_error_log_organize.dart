import 'coding_failure_memory.dart';

/// エラーログ整理（11 R1）。端末内で正規化・要約の土台を作る。生ログは外に出さない。

const codingErrorLogOrganizeMaxChars = 6000;
const codingErrorLogOrganizeMaxErrors = 12;

/// system／tool 説明。
const codingErrorLogOrganizeToolPromptBuiltIn = '''
エラーログ整理（端末内のみ。外向き送信なし）:
```tool
{"name":"organize_error_log","args":{"log":"（貼ったログ全文または要約）"}}
```
- パスの機微部分・行番号を落とした正規化一覧と、調査の着眼点を返す
- この tool はネットに出さない。外向き検索が必要なら正規化後の短い語だけを別 tool に渡す
''';

/// [raw] を整理したテキストにする（LLM に渡す前処理／tool 結果）。
String codingOrganizeErrorLog(
  String raw, {
  int maxChars = codingErrorLogOrganizeMaxChars,
  int maxErrors = codingErrorLogOrganizeMaxErrors,
  bool deep = false,
}) {
  final text = raw.trim();
  if (text.isEmpty) {
    return 'log が空です。貼り付けたログを渡してください。';
  }

  final fingerprints = codingVerifyErrorFingerprints(text);
  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n')
      .map((l) => l.trimRight())
      .where((l) => l.trim().isNotEmpty)
      .toList();

  final normalizedLines = <String>[];
  final seen = <String>{};
  for (final line in lines) {
    final n = codingNormalizeErrorLine(line);
    if (n.isEmpty || n.length < 8) continue;
    if (!seen.add(n)) continue;
    normalizedLines.add(n);
    if (normalizedLines.length >= maxErrors * 2) break;
  }

  final buf = StringBuffer()
    ..writeln('【エラーログ整理・ローカルのみ】')
    ..writeln('元行数: ${lines.length}')
    ..writeln('正規化エラー: ${fingerprints.isEmpty ? normalizedLines.length : fingerprints.length}')
    ..writeln('---')
    ..writeln('## 正規化一覧（パス／行番号除去）');

  final errors = fingerprints.isNotEmpty ? fingerprints : normalizedLines;
  final take = errors.take(maxErrors).toList();
  if (take.isEmpty) {
    buf.writeln('（エラー行を抽出できませんでした。先頭抜粋のみ）');
  } else {
    for (var i = 0; i < take.length; i++) {
      buf.writeln('${i + 1}. ${take[i]}');
    }
    if (errors.length > take.length) {
      buf.writeln('…他 ${errors.length - take.length} 件');
    }
  }

  buf
    ..writeln()
    ..writeln('## 着眼点（仮説のたたき台）');
  final hints = _hypothesisHints(take);
  for (final h in hints) {
    buf.writeln('- $h');
  }

  if (deep) {
    buf
      ..writeln()
      ..writeln('## 次アクション案')
      ..writeln('1. 正規化一覧の先頭エラーに関係するファイルを read_file／hover で確認')
      ..writeln('2. 依存 API が怪しければ fetch_library_docs（版付き）')
      ..writeln('3. 公開事例が必要なら、正規化語だけで search_community（送信許可時のみ）')
      ..writeln('4. Begin/End Patch で修正し、analyze／test で確認');
  } else {
    buf
      ..writeln()
      ..writeln('## 次アクション案')
      ..writeln('1. 先頭の正規化エラーに関係する箇所をローカルで確認')
      ..writeln('2. 修正 Patch を出し、検証する');
  }

  buf
    ..writeln()
    ..writeln('## 外向きについて')
    ..writeln('この整理結果は端末内用。生ログ全文は外に送らない。');

  var out = buf.toString().trimRight();
  if (out.length > maxChars) {
    out = '${out.substring(0, maxChars)}\n…';
  }
  return out;
}

List<String> _hypothesisHints(List<String> errors) {
  if (errors.isEmpty) {
    return ['ログ形式が特殊な可能性がある。先頭行からファイル名とシンボルを拾う'];
  }
  final joined = errors.join('\n').toLowerCase();
  final hints = <String>[];
  if (joined.contains('undefined') ||
      joined.contains('isn\'t defined') ||
      joined.contains('not found') ||
      joined.contains('no such')) {
    hints.add('未定義／未 import／パス違いの可能性');
  }
  if (joined.contains('type') ||
      joined.contains('cast') ||
      joined.contains('null')) {
    hints.add('型・null 安全性の不一致の可能性');
  }
  if (joined.contains('setstate') || joined.contains('build')) {
    hints.add('ビルド中の状態更新などライフサイクル違反の可能性');
  }
  if (joined.contains('dependency') ||
      joined.contains('version') ||
      joined.contains('pubspec')) {
    hints.add('依存版・解決の問題の可能性');
  }
  if (joined.contains('test') || joined.contains('expect(')) {
    hints.add('テスト期待値かセットアップのずれの可能性');
  }
  if (hints.isEmpty) {
    hints.add('メッセージ中のシンボル名から定義元を辿る');
  }
  return hints;
}
