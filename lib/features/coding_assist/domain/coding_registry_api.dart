import 'coding_read_prompt.dart';

/// レジストリ／公開 API 面の事実確認（09 手法 C／A3）。

const codingRegistryApiMaxChars = 6000;

/// system に足す説明。
const codingRegistryApiToolPromptBuiltIn = '''
レジストリ／版付き API 確認（ローカル依存優先。幻覚防止）:
```tool
{"name":"check_package_api","args":{"library":"http","symbol":"Client.get"}}
```
任意引数: `"version":"1.2.2"`、`"ecosystem":"dart"|"npm"|"pypi"|"auto"`（既定 auto）。
- symbol は `Class`／`Class.method`／トップレベル関数名
- **この版にその API があるか**を先に確認してから Patch する（学習データで推測しない）
- シグネチャ詳細は hover / go_to_definition を正とする。本 tool は存在・版の事実確認
- 送信してよいのはライブラリ名・版・symbol のみ
''';

enum CodingRegistryApiVerdict { found, notFound, unknown }

final class CodingRegistryApiResult {
  const CodingRegistryApiResult({
    required this.library,
    required this.symbol,
    required this.version,
    required this.ecosystem,
    required this.verdict,
    required this.source,
    required this.detail,
    this.sourceUrl = '',
  });

  final String library;
  final String symbol;
  final String version;
  final String ecosystem;
  final CodingRegistryApiVerdict verdict;
  final String source;
  final String detail;
  final String sourceUrl;

  bool get isNotFound => verdict == CodingRegistryApiVerdict.notFound;
}

/// Patch 本文から「パッケージ API を呼んでいそうな候補」を拾う。
final class CodingRegistryApiSuspect {
  const CodingRegistryApiSuspect({
    required this.library,
    required this.symbol,
    required this.evidence,
  });

  final String library;

  /// `Class` または `Class.method`。
  final String symbol;
  final String evidence;
}

final RegExp _packageImport = RegExp(
  r"""import\s+['"]package:([^/'"]+)(?:/[^'"]*)?['"]""",
);

final RegExp _memberCall = RegExp(
  r'\b([A-Z][A-Za-z0-9_]*)\.([A-Za-z_][A-Za-z0-9_]*)\s*\(',
);

/// [patchText]（rawDiff／newSnippet／応答断片）から候補を最大 [max] 件。
List<CodingRegistryApiSuspect> codingExtractRegistryApiSuspects(
  String patchText, {
  int max = 6,
}) {
  final text = patchText.trim();
  if (text.isEmpty) return const [];

  final packages = <String>{};
  for (final m in _packageImport.allMatches(text)) {
    final name = (m.group(1) ?? '').trim();
    if (name.isEmpty) continue;
    // 自パッケージっぽい相対は対象外（ガードは外部依存向け）。
    if (name == 'flutter' || name == 'flutter_test' || name == 'dart') continue;
    packages.add(name);
  }
  if (packages.isEmpty) return const [];

  // + 行があればそこだけ見る。無ければ全文。
  final focus = StringBuffer();
  var hasAdded = false;
  for (final line in text.split('\n')) {
    if (line.startsWith('+') && !line.startsWith('+++')) {
      hasAdded = true;
      focus.writeln(line.substring(1));
    }
  }
  final body = hasAdded ? focus.toString() : text;

  final out = <CodingRegistryApiSuspect>[];
  final seen = <String>{};
  for (final m in _memberCall.allMatches(body)) {
    final type = m.group(1)!;
    final method = m.group(2)!;
    // コンストラクタ呼び出し Type( は別。Type.method のみ。
    if (method == type) continue;
    final symbol = '$type.$method';
    for (final lib in packages) {
      final key = '$lib::$symbol';
      if (!seen.add(key)) continue;
      out.add(
        CodingRegistryApiSuspect(
          library: lib,
          symbol: symbol,
          evidence: m.group(0)!,
        ),
      );
      if (out.length >= max) return out;
    }
  }
  return out;
}

String codingFormatRegistryApiResult(CodingRegistryApiResult r) {
  final buf = StringBuffer()
    ..writeln('library: ${r.library}')
    ..writeln('symbol: ${r.symbol}')
    ..writeln('version: ${r.version.isEmpty ? '(unknown)' : r.version}')
    ..writeln('ecosystem: ${r.ecosystem}')
    ..writeln('verdict: ${r.verdict.name}')
    ..writeln('source: ${r.source}')
    ..writeln('url: ${r.sourceUrl.isEmpty ? '(local)' : r.sourceUrl}')
    ..writeln('---')
    ..write(r.detail.trim());
  var out = buf.toString().trimRight();
  if (out.length > codingRegistryApiMaxChars) {
    out = '${out.substring(0, codingRegistryApiMaxChars)}\n…';
  }
  return out;
}

/// ガードで弾いたときの書き直し依頼。
String codingRegistryApiGuardRepairMessage({
  required List<CodingRegistryApiResult> misses,
  String requestText = '',
  List<String> promptLabels = const [],
}) {
  final buf = StringBuffer()
    ..writeln('【アプリ・レジストリ／API ガード】')
    ..writeln(
      '提案 Patch が、依存パッケージのこの版に無い（または見つからない）API を使っています。'
      'カードにはせず、正しい API で書き直してください。',
    )
    ..writeln('${CodingReadPrompt.forbidAll}必要なら check_package_api で確認してよい。')
    ..writeln('---');
  for (final m in misses) {
    buf.writeln(
      '- ${m.library}@${m.version.isEmpty ? '?' : m.version} '
      '`${m.symbol}` → ${m.verdict.name}（${m.source}）',
    );
    final d = m.detail.trim();
    if (d.isNotEmpty) {
      final line = d.split('\n').first;
      buf.writeln('  $line');
    }
  }
  buf
    ..writeln('---')
    ..writeln('*** Begin Patch 〜 *** End Patch で正しい呼び出しに直す。');
  if (promptLabels.isNotEmpty) {
    buf.writeln('完了の形: ${promptLabels.join(' / ')}');
  }
  final req = requestText.trim();
  if (req.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('依頼:')
      ..writeln(req.length > 400 ? '${req.substring(0, 400)}…' : req);
  }
  return buf.toString().trimRight();
}

/// ローカル索引テキストに [symbol] があるか（単純包含＋クラス.メソッド）。
CodingRegistryApiVerdict codingMatchSymbolInApiIndex({
  required String indexText,
  required String symbol,
}) {
  final raw = symbol.trim();
  if (raw.isEmpty || indexText.trim().isEmpty) {
    return CodingRegistryApiVerdict.unknown;
  }
  final lower = indexText.toLowerCase();
  final parts = raw.split('.');
  if (parts.length == 1) {
    final name = parts[0];
    if (RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(indexText)) {
      return CodingRegistryApiVerdict.found;
    }
    return CodingRegistryApiVerdict.notFound;
  }
  if (parts.length >= 2) {
    final type = parts[0];
    final member = parts.sublist(1).join('.');
    // クラス名があり、メンバー名も別途ある。
    final hasType = RegExp('\\b${RegExp.escape(type)}\\b').hasMatch(indexText);
    final hasMember = RegExp(
      '\\b${RegExp.escape(member)}\\b',
    ).hasMatch(indexText);
    if (hasType && hasMember) return CodingRegistryApiVerdict.found;
    if (hasType && !hasMember) return CodingRegistryApiVerdict.notFound;
    // クラスすら無い → 別名の可能性もあるので unknown 寄りにしない（外部依存なら notFound）。
    if (!hasType && !hasMember) return CodingRegistryApiVerdict.notFound;
    if (lower.contains(raw.toLowerCase())) {
      return CodingRegistryApiVerdict.found;
    }
  }
  return CodingRegistryApiVerdict.notFound;
}
