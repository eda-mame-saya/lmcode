import 'coding_completion_prompt.dart';
import 'coding_editor_file_link.dart';
import 'coding_fence_parser.dart';
import 'coding_generation_repeat.dart';

/// 1回のモデル応答で実行するツール呼び出しの上限（13 K08）。
///
/// 小さいモデルは 1 応答に調査ツールを並べ続けることがある。上限を超えた分は
/// 実行せず、生成中なら超えた時点で切る。
const codingToolCallsPerReply = 6;

/// 運用パターンの読取バッチに合わせた、1応答のツール上限（13 K08／パターン連動）。
///
/// 軽快（読取3）は 4、標準・深掘り（読取5）は [codingToolCallsPerReply] まで。
/// 読取バッチよりは小さくしない（1応答で読取をまとめられる余地を残す）。
int codingEffectiveToolCallLimit({
  required int readFilesPerBatch,
  int baseLimit = codingToolCallsPerReply,
}) {
  final batch = readFilesPerBatch < 1 ? 1 : readFilesPerBatch;
  final fromPattern = batch + 1;
  final capped = fromPattern < baseLimit ? fromPattern : baseLimit;
  return capped < batch ? batch : capped;
}

/// 実行する呼び出しがすべて検索系（grep／list_dir）か。
///
/// 小さいモデルは違うキーワードの grep を応答ごとに並べ、read_file や Patch に
/// 進まないことがある。連続したら進んでいないとみなす。
bool codingIsSearchOnlyBatch(List<CodingToolCall> execute) {
  if (execute.isEmpty) return false;
  for (final call in execute) {
    if (call.name != 'grep' && call.name != 'list_dir') return false;
  }
  return true;
}

/// 生成中、同じ1行がこの回数続いたら切る（13 K09）。
const codingRepeatedLineRuns = 6;

/// [codingRepeatedLineRuns] の対象にする1行の最小文字数。`}` や `+` だけの行は数えない。
const codingRepeatedLineMinChars = 8;

/// 生成中、同じ複数行のまとまりがこの回数続いたら切る（13 K10）。
const codingRepeatedBlockRuns = 3;

/// [codingRepeatedBlockRuns] の対象にするまとまりの最小文字数。
const codingRepeatedBlockMinChars = 40;

/// 繰り返しを調べるまとまりの最大行数。
const codingRepeatedBlockMaxLines = 12;

/// 生成中の検査を挟む間隔（文字数）。毎トークンでは調べない。
const codingStreamCheckStride = 16;

/// 【ツールの記録】に並べる件数。古いものは件数だけ残す。
const codingToolLedgerReportEntries = 12;

/// 調査が止まったとき、アプリが検索結果から開くファイル数（13 K11）。
const codingAppRetrievalFiles = 3;

/// 繰り返しを探す末尾の範囲（文字数）。
const _lineScanChars = 24000;

final RegExp _spaces = RegExp(r'\s+');

bool _truthy(dynamic value) {
  if (value == true) return true;
  if (value is num) return value != 0;
  final text = '$value'.trim().toLowerCase();
  return text == 'true' || text == '1' || text == 'yes';
}

String _normalizePath(String raw) {
  var path = raw.trim().replaceAll('\\', '/');
  while (path.startsWith('./')) {
    path = path.substring(2);
  }
  while (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path == '.' || path == '/') return '';
  return path;
}

String _clip(String raw, int maxChars) {
  final one = raw.replaceAll(_spaces, ' ').trim();
  if (one.length <= maxChars) return one;
  return '${one.substring(0, maxChars)}…';
}

String _firstLine(String raw, {int maxChars = 60}) {
  for (final line in raw.split('\n')) {
    if (line.trim().isNotEmpty) return _clip(line, maxChars);
  }
  return '（結果なし）';
}

/// 引数の並びや空白、`./lib` と `lib/` の違いを吸収した、呼び出しの同一性。
///
/// 同じ署名の呼び出しは、同じ結果を返す呼び出しとして扱う。
String codingToolCallSignature(String name, Map<String, dynamic> args) {
  final parts = <String, String>{};
  for (final entry in args.entries) {
    var key = entry.key.trim();
    final raw = entry.value;
    if (raw == null) continue;
    if (key == 'is_regex') key = 'regex';
    if (key == 'regex') {
      if (_truthy(raw)) parts['regex'] = 'true';
      continue;
    }
    var value = '$raw'.trim();
    if (key == 'path') value = _normalizePath(value);
    if (value.isEmpty) continue;
    parts[key] = value;
  }
  final keys = parts.keys.toList()..sort();
  return '${name.trim()}(${keys.map((key) => '$key=${parts[key]}').join(',')})';
}

/// 記録や案内に出す、呼び出しの短い表記。
String codingToolCallLabel(CodingToolCall call) {
  String arg(String key) => '${call.args[key] ?? ''}'.trim();
  final path = _normalizePath(arg('path'));
  switch (call.name) {
    case 'grep':
      final regex =
          _truthy(call.args['regex']) || _truthy(call.args['is_regex']);
      return 'grep "${_clip(arg('pattern'), 40)}"'
          '${path.isEmpty ? '' : ' ($path)'}'
          '${regex ? ' regex' : ''}';
    case 'list_dir':
      return 'list_dir ${path.isEmpty ? '.' : path}';
    case 'read_file':
      return 'read_file ${path.isEmpty ? '(path 空)' : path}';
    default:
      final words = <String>[];
      final library = arg('library').isNotEmpty
          ? arg('library')
          : arg('package');
      if (library.isNotEmpty) words.add(library);
      if (path.isNotEmpty) {
        final line = arg('line');
        words.add(line.isEmpty ? path : '$path:$line');
      }
      for (final key in const ['symbol', 'query', 'pattern']) {
        final word = arg(key);
        if (word.isEmpty) continue;
        words.add('"${_clip(word, 40)}"');
        break;
      }
      return words.isEmpty ? call.name : '${call.name} ${words.join(' ')}';
  }
}

/// 生成を途中で切った理由。
enum CodingStreamCutKind {
  /// 同じツール呼び出しが同じ応答に2回出た。
  duplicateToolCall,

  /// 1回の応答のツール呼び出しが上限を超えた。
  tooManyToolCalls,

  /// 同じ行、または同じ複数行のまとまりが続いた。
  repeatedLines,

  /// 同じ段落（または文）が3回出た。
  repeatedParagraph,
}

/// 生成を切る位置と、その手前に残った本文。
final class CodingStreamCut {
  const CodingStreamCut({
    required this.kind,
    required this.kept,
    required this.actionable,
  });

  final CodingStreamCutKind kind;

  /// 繰り返しの手前までの本文。閉じていない Patch は含まない。
  final String kept;

  /// [kept] に、実行できるツール呼び出しか、閉じた Patch がある。
  ///
  /// 偽のときは採用できる成果が無いので、呼び出し側は応答ごと破棄する。
  final bool actionable;

  String get reason => switch (kind) {
    CodingStreamCutKind.duplicateToolCall => '同じツール呼び出しが繰り返された',
    CodingStreamCutKind.tooManyToolCalls => '1回の応答のツール呼び出しが上限を超えた',
    CodingStreamCutKind.repeatedLines => '同じ行が繰り返された',
    CodingStreamCutKind.repeatedParagraph => '同じ段落が繰り返された',
  };

  /// 生成ログに残す1行。
  String get traceNote => '（$reasonため生成を切り、その手前までを採用します）';
}

/// 生成中の本文 [text] が暴走しているか。暴走なら切る位置を返す。
///
/// 見るのは次の4つ。いちばん手前で切る。
/// - 同じツール呼び出しが同じ応答に2回出た
/// - ツール呼び出しが [toolCallLimit] 件を超えた
/// - 同じ行、または同じ複数行のまとまりが続いた
/// - 同じ段落が3回出た（[codingGenerationRepeats]）
CodingStreamCut? codingStreamCut(
  String text, {
  int toolCallLimit = codingToolCallsPerReply,
}) {
  int? offset;
  CodingStreamCutKind? kind;
  void consider(int? at, CodingStreamCutKind candidate) {
    if (at == null) return;
    if (offset != null && at >= offset!) return;
    offset = at;
    kind = candidate;
  }

  final tool = _toolRunawayOffset(text, toolCallLimit);
  if (tool != null) consider(tool.offset, tool.kind);
  consider(_repeatedLinesOffset(text), CodingStreamCutKind.repeatedLines);
  if (codingGenerationRepeats(text)) {
    consider(
      codingGenerationRepeatOffset(text) ?? 0,
      CodingStreamCutKind.repeatedParagraph,
    );
  }
  final at = offset;
  final cutKind = kind;
  if (at == null || cutKind == null) return null;

  final kept = _dropUnclosedPatchTail(text.substring(0, at).trimRight());
  final parsed = CodingFenceParser.parse(kept);
  return CodingStreamCut(
    kind: cutKind,
    kept: kept,
    actionable: parsed.toolCalls.isNotEmpty || parsed.patches.isNotEmpty,
  );
}

({int offset, CodingStreamCutKind kind})? _toolRunawayOffset(
  String text,
  int limit,
) {
  final seen = <String>{};
  for (final match in CodingFenceParser.closedToolFences(text)) {
    final body = match.group(1)?.trim() ?? '';
    if (body.isEmpty) continue;
    final call = CodingToolCall.tryParseJson(body);
    final signature = call == null
        ? 'raw:${body.replaceAll(_spaces, ' ')}'
        : codingToolCallSignature(call.name, call.args);
    if (seen.contains(signature)) {
      return (
        offset: match.start,
        kind: CodingStreamCutKind.duplicateToolCall,
      );
    }
    if (limit > 0 && seen.length >= limit) {
      return (offset: match.start, kind: CodingStreamCutKind.tooManyToolCalls);
    }
    seen.add(signature);
  }
  return null;
}

/// 末尾で同じ行（または同じ複数行）が続いているとき、2回目が始まる位置。
///
/// 空行は数えない。書きかけの最終行も数えない。
int? _repeatedLinesOffset(String text) {
  final end = text.lastIndexOf('\n');
  if (end <= 0) return null;
  var from = end > _lineScanChars ? end - _lineScanChars : 0;
  if (from > 0) {
    final next = text.indexOf('\n', from);
    if (next < 0 || next >= end) return null;
    from = next + 1;
  }
  final lines = <String>[];
  final starts = <int>[];
  var pos = from;
  while (pos <= end) {
    final newline = text.indexOf('\n', pos);
    if (newline < 0) break;
    final line = text.substring(pos, newline).trimRight();
    if (line.trim().isNotEmpty) {
      lines.add(line);
      starts.add(pos);
    }
    pos = newline + 1;
  }
  final count = lines.length;

  bool sameAsLast(int blockStart, int size) {
    final last = count - size;
    for (var i = 0; i < size; i++) {
      if (lines[blockStart + i] != lines[last + i]) return false;
    }
    return true;
  }

  int? best;
  for (
    var size = 1;
    size <= codingRepeatedBlockMaxLines && size * 2 <= count;
    size++
  ) {
    var runs = 1;
    while (count - (runs + 1) * size >= 0 &&
        sameAsLast(count - (runs + 1) * size, size)) {
      runs++;
    }
    if (runs < 2) continue;
    final bool runaway;
    if (size == 1) {
      runaway =
          runs >= codingRepeatedLineRuns &&
          lines[count - 1].trim().length >= codingRepeatedLineMinChars;
    } else {
      var chars = 0;
      for (var i = count - size; i < count; i++) {
        chars += lines[i].trim().length;
      }
      runaway =
          runs >= codingRepeatedBlockRuns &&
          chars >= codingRepeatedBlockMinChars;
    }
    if (!runaway) continue;
    final second = starts[count - (runs - 1) * size];
    if (best == null || second < best) best = second;
  }
  return best;
}

/// 末尾に閉じていない Patch が残っていたら、救済できないときだけ Begin の手前まで戻す。
///
/// Update／Add と -/+ がある未閉じはカード化できるので残す（End 忘れ救済と整合）。
String _dropUnclosedPatchTail(String kept) {
  const begin = '*** Begin Patch';
  final begins = begin.allMatches(kept).length;
  final ends = '*** End Patch'.allMatches(kept).length;
  if (begins <= ends) return kept;
  if (CodingFenceParser.canSalvageTrailingOpenPatch(kept)) return kept;
  final last = kept.lastIndexOf(begin);
  if (last < 0) return kept;
  return kept.substring(0, last).trimRight();
}

/// 閉じた tool フェンスのうち、呼び出しとして読めなかった数。
int codingMalformedToolFenceCount(String reply) {
  var count = 0;
  for (final match in CodingFenceParser.closedToolFences(reply)) {
    final body = match.group(1)?.trim() ?? '';
    if (body.isEmpty) {
      count++;
      continue;
    }
    if (CodingToolCall.tryParseJson(body) == null) count++;
  }
  return count;
}

/// tool フェンスを1件も読めなかったとき、書き直しを1回だけ頼む文。
String codingToolFormatRepairMessage() {
  return '''
【アプリ】
tool フェンスの中身を呼び出しとして読めなかったため、ツールは実行していません。
1つの呼び出しを1つのフェンスに、1行の JSON で書く。"name" と "args" は必須。例:
```tool
{"name":"read_file","args":{"path":"相対/パス"}}
```
説明文で言い直さない。${CodingCompletionPrompt.sufficient}'''
      .trim();
}

/// 実行しなかった理由。
enum CodingToolSkipReason {
  /// 同じ応答に同じ呼び出しがもう一つある。
  duplicateInReply,

  /// このターンで実行済み。
  alreadyRun,

  /// 1回の応答の上限を超えた。
  overLimit,
}

final class CodingToolSkip {
  const CodingToolSkip({required this.call, required this.reason});

  final CodingToolCall call;
  final CodingToolSkipReason reason;
}

/// 1回の応答のツール呼び出しを、実行するものと実行しないものに分けた結果。
final class CodingToolBatchPlan {
  const CodingToolBatchPlan({
    required this.execute,
    required this.skipped,
    required this.noProgress,
  });

  /// 実行する呼び出し。応答に出た順。
  final List<CodingToolCall> execute;

  final List<CodingToolSkip> skipped;

  /// 呼び出しはあったが、新しく分かることが1件も無い。
  ///
  /// 既に実行した呼び出しと、既に読んだファイルの `read_file` しか無いとき。
  final bool noProgress;
}

/// 応答のツール呼び出し [calls] を仕分ける。
///
/// - 同じ応答の中の重複は1件にする
/// - このターンで実行済みの呼び出し（[ledger]）は実行しない
/// - [limit] 件を超えた分は実行しない
///
/// `read_file` は既読でも実行側へ渡す（既読である旨の返事はツール側が出す）。
/// ただし既読だけの応答は [CodingToolBatchPlan.noProgress] になる。
CodingToolBatchPlan codingPlanToolBatch(
  List<CodingToolCall> calls, {
  required CodingToolLedger ledger,
  required bool Function(String path) alreadyRead,
  int limit = codingToolCallsPerReply,
}) {
  final execute = <CodingToolCall>[];
  final skipped = <CodingToolSkip>[];
  final seen = <String>{};
  var fresh = 0;
  for (final call in calls) {
    final signature = codingToolCallSignature(call.name, call.args);
    final isRead = call.name == 'read_file';
    // 実行済みの呼び出しは、同じ応答に何回書かれても「実行済み」として返す。
    if (!isRead && ledger.hasRun(signature)) {
      skipped.add(
        CodingToolSkip(call: call, reason: CodingToolSkipReason.alreadyRun),
      );
      continue;
    }
    if (!seen.add(signature)) {
      skipped.add(
        CodingToolSkip(
          call: call,
          reason: CodingToolSkipReason.duplicateInReply,
        ),
      );
      continue;
    }
    if (limit > 0 && execute.length >= limit) {
      skipped.add(
        CodingToolSkip(call: call, reason: CodingToolSkipReason.overLimit),
      );
      continue;
    }
    execute.add(call);
    if (isRead) {
      final path = '${call.args['path'] ?? ''}'.trim();
      if (path.isNotEmpty && !alreadyRead(path)) fresh++;
    } else {
      fresh++;
    }
  }
  return CodingToolBatchPlan(
    execute: List.unmodifiable(execute),
    skipped: List.unmodifiable(skipped),
    noProgress: calls.isNotEmpty && fresh == 0,
  );
}

final class CodingToolLedgerEntry {
  const CodingToolLedgerEntry({
    required this.signature,
    required this.name,
    required this.label,
    required this.outcome,
    this.runs = 1,
    this.hitFiles = const {},
  });

  final String signature;

  /// ツール名。
  final String name;
  final String label;

  /// 結果の要約（件数と主なファイル、または失敗の1行）。
  final String outcome;

  /// 実行した回数。
  final int runs;

  /// `grep` がヒットした相対パスと件数。
  final Map<String, int> hitFiles;
}

final RegExp _grepHitLine = RegExp(r'^([^\s:][^:\n]*):\d+:', multiLine: true);

/// ワークスペースのファイルだけを見るツール。ターンの中では結果が変わらない。
const _stableTools = {'grep', 'list_dir'};

/// 言語サーバや外部取得を使うツールを、同じ引数で実行してよい回数。
///
/// 起動待ちや通信の失敗で1回目が空振りすることがあるので、1回だけやり直せる。
const _unstableToolRuns = 2;

/// 1ターンのあいだに実行したツール呼び出しの記録。
///
/// `read_file` は入れない（既読の管理はツール側）。ファイルを書くのはターンの
/// 終わりなので、ターンの中では `grep` と `list_dir` の結果は変わらない。
final class CodingToolLedger {
  final Map<String, CodingToolLedgerEntry> _entries = {};

  bool get isEmpty => _entries.isEmpty;

  List<CodingToolLedgerEntry> get entries =>
      List.unmodifiable(_entries.values);

  /// 同じ呼び出しを、もう実行しなくてよいか。
  ///
  /// `grep` と `list_dir` は1回で済み。それ以外は [_unstableToolRuns] 回まで。
  bool hasRun(String signature) {
    final entry = _entries[signature];
    if (entry == null) return false;
    if (_stableTools.contains(entry.name)) return true;
    return entry.runs >= _unstableToolRuns;
  }

  /// 実行した [call] と、切り詰める前の結果 [result] を記録する。
  void record(CodingToolCall call, String result) {
    if (call.name == 'read_file') return;
    final signature = codingToolCallSignature(call.name, call.args);
    final summary = _summarize(call, result);
    final runs = (_entries[signature]?.runs ?? 0) + 1;
    _entries[signature] = CodingToolLedgerEntry(
      signature: signature,
      name: call.name,
      label: codingToolCallLabel(call),
      outcome: summary.outcome,
      runs: runs,
      hitFiles: summary.hitFiles,
    );
  }

  static ({String outcome, Map<String, int> hitFiles}) _summarize(
    CodingToolCall call,
    String result,
  ) {
    const none = <String, int>{};
    final text = result.trim();
    if (text.isEmpty) return (outcome: '（結果なし）', hitFiles: none);
    if (call.name == 'grep') {
      if (text.startsWith('ヒットなし')) return (outcome: 'ヒットなし', hitFiles: none);
      final files = <String, int>{};
      var total = 0;
      for (final match in _grepHitLine.allMatches(text)) {
        final path = match.group(1)!.trim();
        files[path] = (files[path] ?? 0) + 1;
        total++;
      }
      if (total == 0) return (outcome: _firstLine(text), hitFiles: none);
      final ranked = files.keys.toList()
        ..sort((a, b) => files[b]!.compareTo(files[a]!));
      final shown = ranked
          .take(3)
          .map((path) => '$path(${files[path]})')
          .join(', ');
      final rest = ranked.length > 3 ? ' ほか${ranked.length - 3}ファイル' : '';
      final more = text.contains('…（上限 ') ? '以上' : '';
      return (outcome: '$total件$more: $shown$rest', hitFiles: files);
    }
    if (call.name == 'list_dir') {
      if (text == '(空)') return (outcome: '空', hitFiles: none);
      final lines = [
        for (final line in text.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ];
      final listing = lines.every(
        (line) => !line.contains(' ') && !line.contains('：'),
      );
      if (listing) return (outcome: '${lines.length}件', hitFiles: none);
    }
    return (outcome: _firstLine(text), hitFiles: none);
  }

  /// 検索でヒットの多かったファイル。多い順、同数は先に見つかった順。
  ///
  /// [accept] が偽を返すパス（索引に無い等）は除く。
  List<String> topHitFiles({
    int limit = codingAppRetrievalFiles,
    bool Function(String path)? accept,
  }) {
    final totals = <String, int>{};
    for (final entry in _entries.values) {
      for (final hit in entry.hitFiles.entries) {
        totals[hit.key] = (totals[hit.key] ?? 0) + hit.value;
      }
    }
    final order = totals.keys.toList();
    final ranked = [...order]
      ..sort((a, b) {
        final byCount = totals[b]!.compareTo(totals[a]!);
        if (byCount != 0) return byCount;
        return order.indexOf(a).compareTo(order.indexOf(b));
      });
    final out = <String>[];
    for (final path in ranked) {
      if (out.length >= limit) break;
      if (accept != null && !accept(path)) continue;
      out.add(path);
    }
    return out;
  }

  /// 実行済みの一覧。古いものは件数だけ。
  List<String> summaryLines({int maxEntries = codingToolLedgerReportEntries}) {
    final all = _entries.values.toList();
    final from = all.length > maxEntries ? all.length - maxEntries : 0;
    return [
      if (from > 0) '- （これより前の $from 件は省略）',
      for (final entry in all.skip(from)) '- ${entry.label} → ${entry.outcome}',
    ];
  }

  /// ツールを実行したあと、モデルへ返す記録。
  ///
  /// 自動実行の作業記憶は直前のツール結果しか残さないので、ここで
  /// このターンの呼び出しと結果の要約を毎回まとめて渡す。
  String report({
    List<CodingToolSkip> skipped = const [],
    bool noProgress = false,
    int limit = codingToolCallsPerReply,
    String nextHint = '',
  }) {
    final buf = StringBuffer()
      ..writeln('【ツールの記録】')
      ..writeln('このターンで実行済みの呼び出しと結果。同じ呼び出しはアプリが実行しない。');
    final lines = summaryLines();
    if (lines.isEmpty) {
      buf.writeln('（なし）');
    } else {
      buf.writeln(lines.join('\n'));
    }
    final skipLines = _skipLines(skipped, limit);
    if (skipLines.isNotEmpty) {
      buf
        ..writeln('【実行しなかった呼び出し】')
        ..writeln(skipLines.join('\n'));
    }
    if (noProgress) {
      buf.writeln('この応答で新しく実行した呼び出しは無い。同じ呼び出しを続けると、アプリは調査を打ち切る。');
    }
    final hint = nextHint.trim();
    if (hint.isNotEmpty) buf.writeln(hint);
    return buf.toString().trimRight();
  }

  static List<String> _skipLines(List<CodingToolSkip> skipped, int limit) {
    final counts = <String, int>{};
    final texts = <String, String>{};
    for (final skip in skipped) {
      final label = codingToolCallLabel(skip.call);
      final key = '${skip.reason.name}|$label';
      counts[key] = (counts[key] ?? 0) + 1;
      texts[key] = switch (skip.reason) {
        CodingToolSkipReason.duplicateInReply => '$label（同じ応答に同じ呼び出しがある）',
        CodingToolSkipReason.alreadyRun => '$label（実行済み。結果は上の記録）',
        CodingToolSkipReason.overLimit =>
          '$label（1回の応答は $limit 件まで。必要なら次の応答で呼ぶ）',
      };
    }
    return [
      for (final key in counts.keys)
        counts[key]! > 1 ? '- ${texts[key]} ×${counts[key]}' : '- ${texts[key]}',
    ];
  }
}

/// 【ツールの記録】の末尾に足す、次の動きの案内。
///
/// [omitReadFile] は自動実行 ON かつ read_file 禁止。本文は `不足:` で頼ませる。
String codingToolLedgerNextHint({required bool omitReadFile}) {
  return omitReadFile
      ? 'ファイルの本文が要るなら、ツールにせず「不足:」の次の行に相対パスだけを書く。'
            '${CodingCompletionPrompt.sufficient}'
      : 'ヒットしたファイルの中身が要るなら read_file で開く。'
            '${CodingCompletionPrompt.sufficient}';
}

/// 調査が進まないまま止めたとき、会話に残す案内（自動実行 OFF）。
///
/// [stepLimit] は、ツール呼び出しがステップ上限まで続いて止めたとき。
/// [searchOnly] は、grep／list_dir だけの応答が続いて止めたとき。
/// どちらでもなければ、同じ呼び出し（または既読だけの read_file）が続いたとき。
String codingNoProgressStopText({
  required CodingToolLedger ledger,
  List<String> candidates = const [],
  bool stepLimit = false,
  bool searchOnly = false,
}) {
  final buf = StringBuffer()
    ..writeln(
      stepLimit
          ? 'ツール呼び出しがステップ上限まで続いたため、調査をここで止めました。ファイルは変更していません。'
          : searchOnly
          ? 'grep／list_dir だけの調査が続いたため、ここで止めました。ファイルは変更していません。'
          : '同じツール呼び出しが続いたため、調査をここで止めました。ファイルは変更していません。',
    );
  final lines = ledger.summaryLines();
  if (lines.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('【ここまでの調査】')
      ..writeln(lines.join('\n'));
  }
  buf
    ..writeln()
    ..writeln('【次にやること】');
  final steps = <String>[
    if (candidates.isNotEmpty)
      '関係しそうなファイルを開いて取り込み、もう一度送る（候補: ${candidates.map(_fileLink).join('、')}）'
    else
      '関係するファイルを開いて取り込み、もう一度送る',
    '対象のファイルと、変えたい内容を具体的に書く',
    '同じ結果が続くときは、「新規」で会話を作り直すか、モデルを切り替える',
  ];
  for (var i = 0; i < steps.length; i++) {
    buf.writeln('${i + 1}. ${steps[i]}');
  }
  return buf.toString().trimRight();
}

String _fileLink(String path) => '[$path]($codingFileLinkPrefix$path)';

/// 調査が止まったとき、アプリが検索結果から開いたファイルを知らせる文（自動実行 ON）。
String codingAppRetrievalNote(Iterable<String> opened) {
  final buf = StringBuffer()
    ..writeln('【アプリ】')
    ..writeln('調査が進まないため、検索でヒットの多かったファイルをアプリが開きました。')
    ..writeln('本文はチャットには出さず、次の送信に載せます。');
  for (final path in opened) {
    buf.writeln('- $path');
  }
  return buf.toString().trimRight();
}
