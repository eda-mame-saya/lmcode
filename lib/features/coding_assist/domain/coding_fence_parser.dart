import 'dart:convert';

import 'coding_patch.dart';

/// モデル応答から tool フェンスと Begin/End Patch を抽出する。
abstract final class CodingFenceParser {
  static final _toolFence = RegExp(
    r'```tool\s*\n([\s\S]*?)```',
    multiLine: true,
  );

  /// Begin の直後は改行。小さいモデルが改行を落として
  /// `*** Begin Patch *** Update File: パス` と同じ行に続けても読む（見出しは group(1) の先頭に残る）。
  static final _patchBlock = RegExp(
    r'\*\*\* Begin Patch(?:\s*\n|[ \t]+(?=\*\*\*[ \t]+(?:Update|Add)[ \t]+File))([\s\S]*?)\*\*\* End Patch',
    multiLine: true,
  );

  /// Update/Add。コロン欠落も許容。
  static final _fileHeader = RegExp(
    r'^\*\*\* (Update|Add)\s+File:?\s*(.+)\s*$',
    multiLine: true,
    caseSensitive: false,
  );

  /// Patch 直前の「挿入行: 42」（半角／全角コロン）。
  static final _insertLineHint = RegExp(r'挿入行\s*[:：]\s*(\d+)');

  /// 旧形式の任意ヒント「置換範囲: 10-18」（ハイフン・波ダッシュ）。新規提案では出させない。
  static final _replaceRangeHint = RegExp(
    r'置換範囲\s*[:：]\s*(\d+)\s*[-–—~〜]\s*(\d+)',
  );

  /// 開いたままの tool フェンスの先頭行。
  static final _toolFenceOpen = RegExp(r'```tool[ \t]*\r?\n');

  static const _proposePatchNames = {'propose_patch', 'apply_patch'};

  /// 閉じている tool フェンス。出現順。`group(1)` が中身。
  static Iterable<RegExpMatch> closedToolFences(String text) =>
      _toolFence.allMatches(text);

  /// 閉じている Begin/End Patch。出現順。`group(1)` が Begin と End のあいだ。
  static Iterable<RegExpMatch> closedPatchBlocks(String text) =>
      _patchBlock.allMatches(text);

  /// Update/Add File 見出しが無く、カードにならなかった閉じ Patch の数。
  ///
  /// 小さいモデルは Begin/End だけ書いてパス行を落とすことがある。
  static int headerlessClosedPatchCount(String text) {
    var count = 0;
    for (final match in _patchBlock.allMatches(text)) {
      final body = match.group(1) ?? '';
      if (body.trim().isEmpty) continue;
      if (_fileHeader.firstMatch(body) == null) count++;
    }
    return count;
  }

  /// 応答の末尾で閉じ忘れた tool フェンス。中身が呼び出しとして読めるときだけ返す。
  ///
  /// 小さいモデルは JSON を書いた直後に生成を終え、閉じの ``` を落とすことがある。
  /// 読めない中身（途中で切れた JSON）は呼び出しにしない。
  static ({int start, CodingToolCall call})? trailingOpenToolCall(String text) {
    var from = 0;
    for (final m in _toolFence.allMatches(text)) {
      from = m.end;
    }
    final open = _toolFenceOpen.firstMatch(text.substring(from));
    if (open == null) return null;
    final body = text.substring(from + open.end).trim();
    if (body.isEmpty || body.contains('```')) return null;
    final call = CodingToolCall.tryParseJson(body);
    if (call == null) return null;
    return (start: from + open.start, call: call);
  }

  /// 末尾の未閉じ Begin Patch。Update／Add 見出しと -/+ があればカード化できる。
  ///
  /// 小さいモデルは End Patch を書く前に生成を終えることが多い。閉じた塊のあとに
  /// さらに Begin だけ残っているときも救済する。
  static ({int start, String body})? trailingOpenPatch(String text) {
    final begins = '*** Begin Patch'.allMatches(text).toList();
    if (begins.isEmpty) return null;
    final last = begins.last;
    final after = text.substring(last.end);
    if (after.contains('*** End Patch')) return null;
    var body = after;
    if (body.startsWith('\r\n')) {
      body = body.substring(2);
    } else if (body.startsWith('\n')) {
      body = body.substring(1);
    } else {
      // `*** Begin Patch *** Update File: …` と同じ行に続いた見出しを行頭へ戻す。
      body = body.replaceFirst(RegExp(r'^[ \t]+(?=\*\*\*)'), '');
    }
    if (!_isSalvageablePatchBody(body)) return null;
    return (start: last.start, body: body);
  }

  /// 末尾未閉じがカード化できるか（書き直し不要かの判定用）。
  static bool canSalvageTrailingOpenPatch(String text) =>
      trailingOpenPatch(text) != null;

  static bool _isSalvageablePatchBody(String body) {
    if (body.trim().isEmpty) return false;
    if (_fileHeader.firstMatch(body) == null) return false;
    // 少なくとも1行の削除または追加があること（見出しだけは救済しない）
    for (final line in body.split('\n')) {
      if (line.startsWith('+') || line.startsWith('-')) return true;
    }
    return false;
  }

  static CodingFenceParseResult parse(String assistantText) {
    final rawTools = <CodingToolCall>[];
    for (final m in _toolFence.allMatches(assistantText)) {
      final body = m.group(1)?.trim() ?? '';
      if (body.isEmpty) continue;
      final call = CodingToolCall.tryParseJson(body);
      if (call != null) rawTools.add(call);
    }
    final trailingTool = trailingOpenToolCall(assistantText);
    if (trailingTool != null) rawTools.add(trailingTool.call);

    final found = <CodingProposedPatch>[];
    final proposePatchTools = <CodingToolCall>[];
    final executableTools = <CodingToolCall>[];
    for (final call in rawTools) {
      if (_proposePatchNames.contains(call.name)) {
        proposePatchTools.add(call);
        found.addAll(
          patchesFromProposePatchArgs(call.args, idOffset: found.length),
        );
      } else {
        executableTools.add(call);
      }
    }

    found.addAll(
      patchesFromFreeformText(
        assistantText,
        idOffset: found.length,
        includeTrailingOpen: true,
      ),
    );
    // 同一応答内の重複（モデルが同じ Add File を2回書く）を1枚に畳む。
    final patches = mergePatches(const [], found);

    var displaySource = assistantText;
    if (trailingTool != null) {
      displaySource = displaySource.substring(0, trailingTool.start);
    }
    final trailingPatch = trailingOpenPatch(assistantText);
    if (trailingPatch != null) {
      displaySource = displaySource.substring(0, trailingPatch.start);
    }
    var display = displaySource
        .replaceAll(_toolFence, '')
        .replaceAll(_patchBlock, '')
        .trim();

    // パッチ／tool のみの応答では全文をチャットに戻さない（差分カード側で見せる）
    // tool 呼び出し要約は次ターンの API 履歴でも「何をしたか」が分かるように残す
    final summaryTools = [...executableTools, ...proposePatchTools];
    final toolSummary = summaryTools.isEmpty
        ? null
        : _formatToolCallsSummary(summaryTools);
    final String baseDisplay;
    if (display.isNotEmpty) {
      baseDisplay = display;
    } else if (patches.isNotEmpty && executableTools.isEmpty) {
      final onlyAdd = patches.every((p) => p.isAddFile);
      final onlyUpdate = patches.every((p) => !p.isAddFile);
      if (onlyAdd) {
        baseDisplay = 'ファイル作成案を提案しました（下のカードから作成／却下できます）';
      } else if (onlyUpdate) {
        baseDisplay = '変更案を提案しました（下のカードから適用／却下できます）';
      } else {
        baseDisplay = '変更案とファイル作成案を提案しました（下のカードから操作できます）';
      }
    } else if (executableTools.isNotEmpty && patches.isEmpty) {
      baseDisplay = 'ツールを実行します…';
    } else if (patches.isNotEmpty && executableTools.isNotEmpty) {
      baseDisplay = 'ツール実行と変更案を準備しました';
    } else {
      baseDisplay = assistantText.trim();
    }
    final displayText = toolSummary == null
        ? baseDisplay
        : '$baseDisplay\n（実行: $toolSummary）';

    return CodingFenceParseResult(
      // propose_patch はカード化済みなので調査ループに回さない
      toolCalls: executableTools,
      patches: patches,
      displayText: displayText,
    );
  }

  /// 自動適用中の吹き出し。確認カードを出さないので、カード操作の案内にしない。
  static String displayWithoutApplyCards(String display) {
    return display
        .replaceAll('ファイル作成案を提案しました（下のカードから作成／却下できます）', 'ファイルを自動作成します')
        .replaceAll('変更案を提案しました（下のカードから適用／却下できます）', '変更を自動適用します')
        .replaceAll('変更案とファイル作成案を提案しました（下のカードから操作できます）', '変更とファイル作成を自動適用します');
  }

  /// 自由文中の閉じ Patch と、任意で末尾未閉じをカード候補にする。
  static List<CodingProposedPatch> patchesFromFreeformText(
    String text, {
    int idOffset = 0,
    bool includeTrailingOpen = true,
  }) {
    final found = <CodingProposedPatch>[];
    for (final m in _patchBlock.allMatches(text)) {
      final patch = _patchFromBody(
        body: m.group(1) ?? '',
        hintText: text,
        hintStart: m.start,
        idIndex: idOffset + found.length,
      );
      if (patch != null) found.add(patch);
    }
    if (includeTrailingOpen) {
      final open = trailingOpenPatch(text);
      if (open != null) {
        final patch = _patchFromBody(
          body: open.body,
          hintText: text,
          hintStart: open.start,
          idIndex: idOffset + found.length,
        );
        if (patch != null) found.add(patch);
      }
    }
    return found;
  }

  /// `propose_patch` / `apply_patch` の args からカードを作る。
  static List<CodingProposedPatch> patchesFromProposePatchArgs(
    Map<String, dynamic> args, {
    int idOffset = 0,
  }) {
    final input = '${args['input'] ?? args['patch'] ?? args['diff'] ?? ''}'
        .trim();
    if (input.isEmpty) return const [];
    final wrapped = input.contains('*** Begin Patch')
        ? input
        : '*** Begin Patch\n$input\n*** End Patch';
    return patchesFromFreeformText(
      wrapped,
      idOffset: idOffset,
      includeTrailingOpen: true,
    );
  }

  static CodingProposedPatch? _patchFromBody({
    required String body,
    required String hintText,
    required int hintStart,
    required int idIndex,
  }) {
    final fileMatch = _fileHeader.firstMatch(body);
    if (fileMatch == null) return null;
    final kind = (fileMatch.group(1) ?? '').toLowerCase();
    final isAdd = kind == 'add';
    var path = fileMatch.group(2)?.trim() ?? '';
    path = _normalizePatchPath(path);
    if (path.isEmpty) return null;
    final afterHeader = body.substring(fileMatch.end);
    final snippet = CodingPatchApplier.extractSnippets(afterHeader);
    final suggestedInsert = isAdd
        ? null
        : suggestedInsertLineBefore(hintText, hintStart);
    final suggestedReplace = isAdd
        ? null
        : suggestedReplaceRangeBefore(hintText, hintStart);
    return CodingProposedPatch(
      id: 'p_${idIndex}_${path.hashCode.abs()}',
      relativePath: path,
      rawDiff: body,
      oldSnippet: snippet.oldSnippet,
      newSnippet: snippet.newSnippet,
      isAddFile: isAdd,
      suggestedInsertLine: suggestedInsert,
      suggestedReplaceStart: suggestedReplace?.start,
      suggestedReplaceEnd: suggestedReplace?.end,
    );
  }

  static String _formatToolCallsSummary(List<CodingToolCall> tools) {
    return tools
        .map((c) {
          if (_proposePatchNames.contains(c.name)) {
            return c.name;
          }
          final path = '${c.args['path'] ?? ''}'.trim();
          final pattern = '${c.args['pattern'] ?? ''}'.trim();
          final query = '${c.args['query'] ?? c.args['symbol'] ?? ''}'.trim();
          if (path.isNotEmpty && query.isNotEmpty) {
            return '${c.name}($path $query)';
          }
          if (path.isNotEmpty) return '${c.name}($path)';
          if (query.isNotEmpty) {
            final clipped = query.length > 40
                ? '${query.substring(0, 40)}…'
                : query;
            return '${c.name}($clipped)';
          }
          if (pattern.isNotEmpty) {
            final clipped = pattern.length > 40
                ? '${pattern.substring(0, 40)}…'
                : pattern;
            return '${c.name}($clipped)';
          }
          return c.name;
        })
        .join(', ');
  }

  /// 既存の提案へ新しい提案を足す。
  ///
  /// 本文が同じ提案は捨てる。Add File は同一相対パスにつき pending を1枚にし、
  /// 後から来た案で置き換える（ツール調査の前後で同じ作成カードが2枚出るのを防ぐ）。
  /// 別パス、および同一ファイルへの別 Update は残す。
  static List<CodingProposedPatch> mergePatches(
    List<CodingProposedPatch> existing,
    List<CodingProposedPatch> incoming,
  ) {
    final merged = [...existing];
    for (final patch in incoming) {
      if (merged.any((current) => sameProposal(current, patch))) continue;
      if (patch.isAddFile && patch.status == CodingPatchStatus.pending) {
        final idx = merged.lastIndexWhere(
          (current) =>
              current.isAddFile &&
              current.status == CodingPatchStatus.pending &&
              current.relativePath == patch.relativePath,
        );
        if (idx >= 0) {
          merged[idx] = patch;
          continue;
        }
      }
      merged.add(patch);
    }
    return merged;
  }

  static bool sameProposal(CodingProposedPatch a, CodingProposedPatch b) {
    if (a.isAddFile != b.isAddFile) return false;
    if (a.relativePath != b.relativePath) return false;
    return proposalBody(a) == proposalBody(b);
  }

  static String proposalBody(CodingProposedPatch patch) {
    final snippet = (patch.newSnippet ?? '').replaceAll('\r\n', '\n').trim();
    if (snippet.isNotEmpty) return snippet;
    return patch.rawDiff.replaceAll('\r\n', '\n').trim();
  }

  /// パーサ時点の軽い正規化（WS ルートは Bloc 適用時に再正規化）。
  static String _normalizePatchPath(String raw) {
    var path = raw.replaceAll('`', '').replaceAll('"', '').replaceAll("'", '');
    path = path.replaceAll('\\', '/').trim();
    while (path.startsWith('./')) {
      path = path.substring(2);
    }
    if (path.endsWith('/') && path.length > 1) {
      path = path.substring(0, path.length - 1);
    }
    return path;
  }

  /// [patchStart] 直前のテキストから推奨挿入行（1-based）を取る。
  static int? suggestedInsertLineBefore(String fullText, int patchStart) {
    if (patchStart <= 0 || fullText.isEmpty) return null;
    final from = (patchStart - 240).clamp(0, patchStart);
    final window = fullText.substring(from, patchStart);
    final matches = _insertLineHint.allMatches(window);
    if (matches.isEmpty) return null;
    final n = int.tryParse(matches.last.group(1) ?? '');
    if (n == null || n < 1) return null;
    return n;
  }

  /// [patchStart] 直前の旧形式置換範囲（1-based、両端含む）。無ければ null。
  static ({int start, int end})? suggestedReplaceRangeBefore(
    String fullText,
    int patchStart,
  ) {
    if (patchStart <= 0 || fullText.isEmpty) return null;
    final from = (patchStart - 240).clamp(0, patchStart);
    final window = fullText.substring(from, patchStart);
    final matches = _replaceRangeHint.allMatches(window);
    if (matches.isEmpty) return null;
    final start = int.tryParse(matches.last.group(1) ?? '');
    final end = int.tryParse(matches.last.group(2) ?? '');
    if (start == null || end == null || start < 1 || end < start) return null;
    return (start: start, end: end);
  }
}

final class CodingFenceParseResult {
  const CodingFenceParseResult({
    required this.toolCalls,
    required this.patches,
    required this.displayText,
  });

  final List<CodingToolCall> toolCalls;
  final List<CodingProposedPatch> patches;
  final String displayText;
}

final class CodingToolCall {
  const CodingToolCall({required this.name, required this.args});

  final String name;
  final Map<String, dynamic> args;

  static CodingToolCall? tryParseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final name = '${map['name'] ?? ''}'.trim();
      if (name.isEmpty) return null;
      final argsRaw = map['args'] ?? map['arguments'] ?? const {};
      final args = argsRaw is Map
          ? Map<String, dynamic>.from(argsRaw)
          : <String, dynamic>{};
      return CodingToolCall(name: name, args: args);
    } catch (_) {
      return null;
    }
  }
}
