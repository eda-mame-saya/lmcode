/// カード差分プレビュー用（先頭 hunk の削除／追加行）。
final class CodingPatchDiffPreview {
  const CodingPatchDiffPreview({
    required this.deletedLines,
    required this.insertedLines,
  });

  final List<String> deletedLines;
  final List<String> insertedLines;

  bool get isEmpty => deletedLines.isEmpty && insertedLines.isEmpty;

  bool get isInsertOnly => deletedLines.isEmpty && insertedLines.isNotEmpty;
}

/// 提案中のパッチ（Apply 前／エディタ仮適用のレビュー中を含む）。
final class CodingProposedPatch {
  const CodingProposedPatch({
    required this.id,
    required this.relativePath,
    required this.rawDiff,
    this.oldSnippet,
    this.newSnippet,
    this.status = CodingPatchStatus.pending,
    this.errorMessage,
    this.isAddFile = false,
    this.suggestedInsertLine,
    this.suggestedReplaceStart,
    this.suggestedReplaceEnd,
    this.stagedBeforeContent,
    this.stagedAfterContent,
    this.stagedHighlightStart,
    this.stagedHighlightEnd,
    this.stagedKeptHunks = 0,
    this.omitCard = false,
  });

  final String id;
  final String relativePath;
  final String rawDiff;
  final String? oldSnippet;
  final String? newSnippet;
  final CodingPatchStatus status;
  final String? errorMessage;

  /// ヘッダが Add File（または同等）のとき true。
  final bool isAddFile;

  /// 新規挿入（+ のみ）の推奨挿入行（1-based）。その行の先頭に挿入する。
  final int? suggestedInsertLine;

  /// 任意の旧ヒント。自動実行の本文一致が失敗したときの最終フォールバック用（1-based、両端含む）。
  /// 新規提案では出させない。旧応答互換のため残す。
  final int? suggestedReplaceStart;

  /// [suggestedReplaceStart] の終了行（1-based、両端含む）。
  final int? suggestedReplaceEnd;

  /// [CodingPatchStatus.staged] のとき、Undo 用の適用前本文。
  final String? stagedBeforeContent;

  /// [CodingPatchStatus.staged] のとき、Keep 用の適用後本文（インライン差分の新側）。
  final String? stagedAfterContent;

  /// 仮適用後本文での変更開始行（1-based、両端含む）。エディタ選択用。
  final int? stagedHighlightStart;

  /// [stagedHighlightStart] の終了行（1-based、両端含む）。
  final int? stagedHighlightEnd;

  /// staged 中に hunk 単位で Keep 済みの数（全 Undo 後に applied へ戻すか判定）。
  final int stagedKeptHunks;

  /// 自動適用が書いた案。カード一覧には出さない（エディタの Keep／Undo は残す）。
  /// 人が押さないと先へ進めないときだけ false に戻す。
  final bool omitCard;

  bool get isStaged => status == CodingPatchStatus.staged;

  CodingProposedPatch copyWith({
    String? relativePath,
    CodingPatchStatus? status,
    String? errorMessage,
    bool clearError = false,
    bool? isAddFile,
    int? suggestedInsertLine,
    bool clearSuggestedInsertLine = false,
    int? suggestedReplaceStart,
    int? suggestedReplaceEnd,
    bool clearSuggestedReplaceRange = false,
    String? stagedBeforeContent,
    String? stagedAfterContent,
    int? stagedHighlightStart,
    int? stagedHighlightEnd,
    int? stagedKeptHunks,
    bool? omitCard,
    bool clearStagedHighlight = false,
    bool clearStaged = false,
  }) {
    return CodingProposedPatch(
      id: id,
      relativePath: relativePath ?? this.relativePath,
      rawDiff: rawDiff,
      oldSnippet: oldSnippet,
      newSnippet: newSnippet,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isAddFile: isAddFile ?? this.isAddFile,
      suggestedInsertLine: clearSuggestedInsertLine
          ? null
          : (suggestedInsertLine ?? this.suggestedInsertLine),
      suggestedReplaceStart: clearSuggestedReplaceRange
          ? null
          : (suggestedReplaceStart ?? this.suggestedReplaceStart),
      suggestedReplaceEnd: clearSuggestedReplaceRange
          ? null
          : (suggestedReplaceEnd ?? this.suggestedReplaceEnd),
      stagedBeforeContent: clearStaged
          ? null
          : (stagedBeforeContent ?? this.stagedBeforeContent),
      stagedAfterContent: clearStaged
          ? null
          : (stagedAfterContent ?? this.stagedAfterContent),
      stagedHighlightStart: (clearStaged || clearStagedHighlight)
          ? null
          : (stagedHighlightStart ?? this.stagedHighlightStart),
      stagedHighlightEnd: (clearStaged || clearStagedHighlight)
          ? null
          : (stagedHighlightEnd ?? this.stagedHighlightEnd),
      stagedKeptHunks: clearStaged
          ? 0
          : (stagedKeptHunks ?? this.stagedKeptHunks),
      omitCard: omitCard ?? this.omitCard,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': relativePath,
    'diff': rawDiff,
    'oldSnippet': oldSnippet,
    'newSnippet': newSnippet,
    'status': status.name,
    'isAddFile': isAddFile,
    if (suggestedInsertLine != null) 'suggestedInsertLine': suggestedInsertLine,
    if (suggestedReplaceStart != null)
      'suggestedReplaceStart': suggestedReplaceStart,
    if (suggestedReplaceEnd != null) 'suggestedReplaceEnd': suggestedReplaceEnd,
    if (stagedBeforeContent != null) 'stagedBeforeContent': stagedBeforeContent,
    if (stagedAfterContent != null) 'stagedAfterContent': stagedAfterContent,
    if (stagedHighlightStart != null)
      'stagedHighlightStart': stagedHighlightStart,
    if (stagedHighlightEnd != null) 'stagedHighlightEnd': stagedHighlightEnd,
    if (stagedKeptHunks > 0) 'stagedKeptHunks': stagedKeptHunks,
    if (errorMessage != null) 'errorMessage': errorMessage,
    if (omitCard) 'omitCard': true,
  };

  factory CodingProposedPatch.fromJson(Map<String, dynamic> json) {
    final statusName = '${json['status'] ?? 'pending'}';
    final status = CodingPatchStatus.values.firstWhere(
      (e) => e.name == statusName,
      orElse: () => CodingPatchStatus.pending,
    );
    final insertRaw = json['suggestedInsertLine'];
    final insertLine = insertRaw is int
        ? insertRaw
        : int.tryParse('${insertRaw ?? ''}');
    int? positiveInt(dynamic raw) {
      final n = raw is int ? raw : int.tryParse('${raw ?? ''}');
      if (n == null || n < 1) return null;
      return n;
    }

    final replaceStart = positiveInt(json['suggestedReplaceStart']);
    final replaceEnd = positiveInt(json['suggestedReplaceEnd']);
    final rangeOk =
        replaceStart != null &&
        replaceEnd != null &&
        replaceEnd >= replaceStart;
    final highlightStart = positiveInt(json['stagedHighlightStart']);
    final highlightEnd = positiveInt(json['stagedHighlightEnd']);
    final highlightOk =
        highlightStart != null &&
        highlightEnd != null &&
        highlightEnd >= highlightStart;
    final before = json['stagedBeforeContent'];
    final after = json['stagedAfterContent'];
    return CodingProposedPatch(
      id: '${json['id'] ?? ''}',
      relativePath: '${json['path'] ?? json['relativePath'] ?? ''}',
      rawDiff: '${json['diff'] ?? json['rawDiff'] ?? ''}',
      oldSnippet: json['oldSnippet'] as String?,
      newSnippet: json['newSnippet'] as String?,
      status: status,
      errorMessage: json['errorMessage'] as String?,
      isAddFile: json['isAddFile'] == true,
      suggestedInsertLine: (insertLine != null && insertLine > 0)
          ? insertLine
          : null,
      suggestedReplaceStart: rangeOk ? replaceStart : null,
      suggestedReplaceEnd: rangeOk ? replaceEnd : null,
      stagedBeforeContent: before is String ? before : null,
      stagedAfterContent: after is String ? after : null,
      stagedHighlightStart: highlightOk ? highlightStart : null,
      stagedHighlightEnd: highlightOk ? highlightEnd : null,
      stagedKeptHunks: positiveInt(json['stagedKeptHunks']) ?? 0,
      omitCard: json['omitCard'] == true,
    );
  }
}

/// pending → カード待ち／staged → エディタ仮適用レビュー／applied → Keep 済み／rejected → 却下。
enum CodingPatchStatus { pending, staged, applied, rejected }

/// ファイル作成案の作成先に、空でないファイルが既にある。
const codingAddFileExistsMessage =
    'このパスは既に内容があるため作成できません。既存の修正か、別パスでの作成を選んでください。';

/// 自動実行中、作成先が既存のときに Agent へ渡す再提案の冒頭。
/// 二択は書かない。対象ごとの指示は codingPlanAddFileConflict。
const codingAddFileExistsAutoReproposeLead =
    '作成先にファイルが既にあります。指示された1種類の Patch だけを出す。'
    '説明だけで終わらない。別案は書かない。';

/// 既存ファイルへの作成案で、人が選ぶ次の手段。
enum CodingAddFileConflictChoice { reviseExisting, chooseNewPath }

/// Apply の詳細結果（新規 Add の既存衝突を区別する）。
enum CodingPatchApplyStatus {
  applied,
  failed,

  /// Add／挿入のみだが、ベースに既に内容がある（上書きしない）。
  addExistsConflict,
}

final class CodingPatchApplyResult {
  const CodingPatchApplyResult._({required this.status, this.content});

  const CodingPatchApplyResult.applied(String content)
    : this._(status: CodingPatchApplyStatus.applied, content: content);

  const CodingPatchApplyResult.failed()
    : this._(status: CodingPatchApplyStatus.failed);

  const CodingPatchApplyResult.addExistsConflict()
    : this._(status: CodingPatchApplyStatus.addExistsConflict);

  final CodingPatchApplyStatus status;
  final String? content;
}

final class _PatchHunk {
  const _PatchHunk({
    required this.oldLines,
    required this.newLines,
    required this.deletedLines,
    required this.insertedLines,
    required this.ops,
  });

  final List<String> oldLines;
  final List<String> newLines;
  final List<String> deletedLines;
  final List<String> insertedLines;

  /// 行の並びのまま。`kind` は ' '（文脈）／'-'（削除）／'+'（追加）。
  final List<({String kind, String text})> ops;
}

/// 適用に失敗した理由の種類。
enum CodingPatchFailureKind {
  /// `-` も `+` も1行も無い（本文を写しただけ）。
  noChanges,

  /// `-` 行や文脈行が、現状のファイルに無い。
  linesMissing,

  /// 文脈行が複数箇所に一致して、位置が決まらない。
  ambiguous,

  /// 各行は現状にあるが、連続した並びになっていない。
  notContiguous,

  /// `+` だけで、位置を決める文脈行が無い。
  noContext,
}

/// 適用に失敗した理由。[summary] はカード向けの1行、[detail] は再提案の指示に載せる文。
final class CodingPatchFailure {
  const CodingPatchFailure({
    required this.kind,
    required this.summary,
    required this.detail,
  });

  final CodingPatchFailureKind kind;
  final String summary;
  final String detail;
}

/// Begin/End Patch 内の -/+ 行から置換を行う。
abstract final class CodingPatchApplier {
  /// 適用前後本文から、仮適用後側の変更行範囲（1-based・両端含む）を求める。
  /// 純削除で新側に行が無いときは、削除位置の直前行（無ければ 1）を返す。
  static ({int start, int end})? highlightRangeAfterApply({
    required String beforeContent,
    required String afterContent,
  }) {
    final before = _splitKeepStructure(beforeContent.replaceAll('\r\n', '\n'));
    final after = _splitKeepStructure(afterContent.replaceAll('\r\n', '\n'));
    // 末尾の空要素は「末尾改行」由来なので、比較用に揃える
    List<String> trimTrailingEmpty(List<String> lines) {
      if (lines.isEmpty) return lines;
      if (lines.length == 1 && lines.first.isEmpty) return lines;
      var end = lines.length;
      while (end > 1 && lines[end - 1].isEmpty) {
        end--;
      }
      return end == lines.length ? lines : lines.sublist(0, end);
    }

    final a = trimTrailingEmpty(before);
    final b = trimTrailingEmpty(after);
    if (a.length == b.length) {
      var same = true;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) {
          same = false;
          break;
        }
      }
      if (same) return null;
    }

    var start = 0;
    final minLen = a.length < b.length ? a.length : b.length;
    while (start < minLen && a[start] == b[start]) {
      start++;
    }
    var endA = a.length - 1;
    var endB = b.length - 1;
    while (endA >= start && endB >= start && a[endA] == b[endB]) {
      endA--;
      endB--;
    }
    if (endB < start) {
      // 純削除: 削除位置に残った行（無ければ末尾）をハイライト
      if (b.isEmpty) return (start: 1, end: 1);
      final line = start < b.length ? start + 1 : b.length;
      return (start: line, end: line);
    }
    return (start: start + 1, end: endB + 1);
  }

  /// 表示・互換用。複数 hunk は連結されるため Apply は [apply] 側で rawDiff を優先する。
  static ({String? oldSnippet, String? newSnippet}) extractSnippets(
    String patchBody,
  ) {
    final hunks = _parseHunks(patchBody);
    if (hunks.isEmpty) {
      return (oldSnippet: null, newSnippet: null);
    }
    final oldBuf = StringBuffer();
    final newBuf = StringBuffer();
    for (var i = 0; i < hunks.length; i++) {
      if (i > 0) {
        oldBuf.writeln();
        newBuf.writeln();
      }
      for (final line in hunks[i].oldLines) {
        oldBuf.writeln(line);
      }
      for (final line in hunks[i].newLines) {
        newBuf.writeln(line);
      }
    }
    final oldTrimmed = _trimTrailingNl(oldBuf.toString());
    final newTrimmed = _trimTrailingNl(newBuf.toString());
    if (oldTrimmed.isEmpty && newTrimmed.isEmpty) {
      return (oldSnippet: null, newSnippet: null);
    }
    return (
      oldSnippet: oldTrimmed.isEmpty ? null : oldTrimmed,
      newSnippet: newTrimmed.isEmpty ? '' : newTrimmed,
    );
  }

  static String? apply({
    required String baseContent,
    required CodingProposedPatch patch,
  }) {
    final result = applyDetailed(baseContent: baseContent, patch: patch);
    return result.status == CodingPatchApplyStatus.applied
        ? result.content
        : null;
  }

  /// Add 救済・既存衝突を含む詳細適用。
  static CodingPatchApplyResult applyDetailed({
    required String baseContent,
    required CodingProposedPatch patch,
  }) {
    final base = baseContent.replaceAll('\r\n', '\n');
    final insertOnly = patch.isAddFile || isInsertOnlyPatch(patch);

    // 1) rawDiff を hunk 単位で適用（複数箇所変更に対応）
    if (patch.rawDiff.trim().isNotEmpty) {
      final fromRaw = _applyRawDiff(
        base,
        patch.rawDiff,
        addFileBody: patch.isAddFile,
      );
      if (fromRaw != null) {
        return CodingPatchApplyResult.applied(fromRaw);
      }
    }

    // 2) 保存済み old/new スニペット
    final oldRaw = patch.oldSnippet?.replaceAll('\r\n', '\n');
    final newS = patch.newSnippet?.replaceAll('\r\n', '\n');
    if (oldRaw == null || oldRaw.isEmpty) {
      if (newS == null) {
        // fall through to insert-only recovery
      } else if (base.trim().isEmpty) {
        return CodingPatchApplyResult.applied(newS);
      } else if (insertOnly) {
        return const CodingPatchApplyResult.addExistsConflict();
      } else {
        return const CodingPatchApplyResult.failed();
      }
    } else {
      final replacement = newS ?? '';
      final byLines = _applyByLines(
        base,
        oldRaw,
        replacement,
        ignoreTrailingWs: false,
      );
      if (byLines != null) {
        return CodingPatchApplyResult.applied(byLines);
      }
      final soft = _applyByLines(
        base,
        oldRaw,
        replacement,
        ignoreTrailingWs: true,
      );
      if (soft != null) {
        return CodingPatchApplyResult.applied(soft);
      }
    }

    // 3) Add／挿入のみ: 文脈行を捨てて + 行だけ採用
    //    Add File は途中の + 省略にも耐える addFileContent を使う
    if (insertOnly) {
      final content = patch.isAddFile
          ? addFileContent(patch)
          : insertOnlyContent(patch);
      if (content == null) {
        return const CodingPatchApplyResult.failed();
      }
      if (base.trim().isEmpty) {
        return CodingPatchApplyResult.applied(content);
      }
      return const CodingPatchApplyResult.addExistsConflict();
    }

    return const CodingPatchApplyResult.failed();
  }

  /// 自動実行の最終フォールバック。旧応答の `置換範囲` があるときだけ + 側で行置換する。
  /// 通常は hunk の本文一致（[applyDetailed]）を使う。範囲がファイル外、挿入専用、置換本文が空のときは null。
  static String? applyReplaceRange({
    required String baseContent,
    required CodingProposedPatch patch,
    int maxLines = 400,
  }) {
    final start = patch.suggestedReplaceStart;
    final end = patch.suggestedReplaceEnd;
    if (start == null || end == null || start < 1 || end < start) return null;
    if (end - start + 1 > maxLines) return null;
    if (patch.isAddFile || isInsertOnlyPatch(patch)) return null;
    final replacement =
        firstHunkInsertedContent(patch.rawDiff) ??
        patch.newSnippet?.replaceAll('\r\n', '\n');
    if (replacement == null || replacement.trim().isEmpty) return null;

    final base = baseContent.replaceAll('\r\n', '\n');
    final hadTrailingNl = base.endsWith('\n');
    var lines = base.split('\n');
    if (hadTrailingNl && lines.isNotEmpty && lines.last.isEmpty) {
      lines = lines.sublist(0, lines.length - 1);
    }
    if (lines.isEmpty || start > lines.length || end > lines.length) {
      return null;
    }
    var newLines = replacement.replaceAll('\r\n', '\n').split('\n');
    if (newLines.isNotEmpty && newLines.last.isEmpty) {
      newLines = newLines.sublist(0, newLines.length - 1);
    }
    final merged = [
      ...lines.sublist(0, start - 1),
      ...newLines,
      ...lines.sublist(end),
    ];
    final text = merged.join('\n');
    if (hadTrailingNl && text.isNotEmpty && !text.endsWith('\n')) {
      return '$text\n';
    }
    return text;
  }

  /// 自動実行用。`+` だけの Update を、`挿入行` の先頭へ入れる。
  /// Add File、挿入行が無い、本文が空のときは null。行がファイルより先なら末尾へ足す。
  static String? applyInsertAtLine({
    required String baseContent,
    required CodingProposedPatch patch,
  }) {
    if (patch.isAddFile) return null;
    final at = patch.suggestedInsertLine;
    if (at == null || at < 1) return null;
    if (!isInsertOnlyPatch(patch)) return null;
    final body = insertOnlyContent(patch);
    if (body == null || body.trim().isEmpty) return null;

    final base = baseContent.replaceAll('\r\n', '\n');
    final hadTrailingNl = base.endsWith('\n');
    var lines = base.split('\n');
    if (hadTrailingNl && lines.isNotEmpty && lines.last.isEmpty) {
      lines = lines.sublist(0, lines.length - 1);
    }
    var insertLines = body.replaceAll('\r\n', '\n').split('\n');
    if (insertLines.isNotEmpty && insertLines.last.isEmpty) {
      insertLines = insertLines.sublist(0, insertLines.length - 1);
    }
    if (insertLines.isEmpty) return null;

    final List<String> merged;
    if (lines.isEmpty) {
      merged = insertLines;
    } else if (at > lines.length) {
      merged = [...lines, ...insertLines];
    } else {
      merged = [
        ...lines.sublist(0, at - 1),
        ...insertLines,
        ...lines.sublist(at - 1),
      ];
    }
    final text = merged.join('\n');
    if (text.isEmpty) return text;
    return text.endsWith('\n') ? text : '$text\n';
  }

  /// 削除行がなく、追加行があるパッチ（Add や Update 誤用の + のみ）。
  static bool isInsertOnlyPatch(CodingProposedPatch patch) {
    if (patch.rawDiff.trim().isNotEmpty) {
      final hunks = _parseHunks(patch.rawDiff);
      if (hunks.isNotEmpty) {
        return hunks.every(
          (h) => h.deletedLines.isEmpty && h.insertedLines.isNotEmpty,
        );
      }
    }
    final oldRaw = patch.oldSnippet ?? '';
    final newS = patch.newSnippet;
    return oldRaw.trim().isEmpty && newS != null;
  }

  /// 新規挿入の位置を本文一致で特定できるか（前後の文脈行がある）。
  /// `+` だけの裸提案は false。カーソル位置フォールバックは使わない。
  static bool hasLocatingContext(CodingProposedPatch patch) {
    if (patch.isAddFile) return false;
    if (patch.rawDiff.trim().isNotEmpty) {
      final hunks = _parseHunks(patch.rawDiff);
      if (hunks.isNotEmpty) {
        return hunks.any(
          (h) => h.oldLines.any((line) => line.trim().isNotEmpty),
        );
      }
    }
    final oldRaw = patch.oldSnippet?.replaceAll('\r\n', '\n');
    return oldRaw != null && oldRaw.trim().isNotEmpty;
  }

  /// 新規挿入を適用できる位置情報があるか（文脈または `挿入行`）。
  static bool hasInsertLocation(CodingProposedPatch patch) {
    if (patch.isAddFile) return true;
    if (!isInsertOnlyPatch(patch)) return true;
    final line = patch.suggestedInsertLine;
    if (line != null && line > 0) return true;
    return hasLocatingContext(patch);
  }

  /// 挿入行だけを連結（文脈行は捨てる）。Add 救済用。
  static String? insertOnlyContent(CodingProposedPatch patch) {
    if (patch.rawDiff.trim().isNotEmpty) {
      final hunks = _parseHunks(patch.rawDiff);
      final inserts = <String>[];
      var sawInsert = false;
      var sawDelete = false;
      for (final h in hunks) {
        if (h.deletedLines.isNotEmpty) sawDelete = true;
        if (h.insertedLines.isNotEmpty) {
          sawInsert = true;
          inserts.addAll(h.insertedLines);
        }
      }
      if (sawInsert && !sawDelete) {
        return inserts.join('\n');
      }
    }
    final newS = patch.newSnippet?.replaceAll('\r\n', '\n');
    if (newS != null) return newS;
    return null;
  }

  /// Add File の本文。LLM が先頭以外の `+` を省略してもヘッダ以降を本文として拾う。
  ///
  /// [insertOnlyContent] は `+` 行だけを返すため、長文 Markdown で途中から
  /// `+` が落ちると1行しか作れない。こちらは未プレフィックス行も本文に含める。
  /// 文書内の ``` フェンスはパッチ囲みではなく本文なので落とさない。
  static String? addFileContent(CodingProposedPatch patch) {
    if (patch.rawDiff.trim().isNotEmpty) {
      final fromRaw = _addFileBodyFromRaw(patch.rawDiff);
      if (fromRaw != null) return fromRaw;
    }
    final newS = patch.newSnippet?.replaceAll('\r\n', '\n');
    if (newS != null && newS.isNotEmpty) return newS;
    return insertOnlyContent(patch);
  }

  static final _addFileHeader = RegExp(
    r'^\*\*\*\s*Add\s+File\b',
    caseSensitive: false,
  );

  /// Add File ヘッダ以降〜次の `***` までを本文化。`+` / 先頭スペースは1文字だけ剥がす。
  static String? _addFileBodyFromRaw(String rawDiff) {
    final lines = rawDiff.replaceAll('\r\n', '\n').split('\n');
    final out = <String>[];
    var inBody = false;
    for (final line in lines) {
      if (!inBody) {
        if (_addFileHeader.hasMatch(line)) inBody = true;
        continue;
      }
      if (line.startsWith('***')) break;
      if (line.startsWith('@@')) continue;
      if (line.startsWith('+++ ') || line.startsWith('--- ')) continue;
      if (line.startsWith('diff ') || line.startsWith('index ')) continue;
      if (line.startsWith('+')) {
        out.add(line.substring(1));
      } else if (line.startsWith(' ')) {
        out.add(line.substring(1));
      } else {
        // 未プレフィックス、または Markdown 箇条書きの `-` 行（diff 削除ではない）
        out.add(line);
      }
    }
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    if (out.isEmpty) return null;
    return out.join('\n');
  }

  /// 選択範囲置換用。先頭 hunk の新側（文脈＋追加）のみ。複数 @@ があっても連結しない。
  static String? firstHunkNewContent(String patchBody) {
    final hunks = _parseHunks(patchBody);
    if (hunks.isEmpty) return null;
    final lines = hunks.first.newLines;
    if (lines.isEmpty) return null;
    return _trimTrailingNl(lines.join('\n'));
  }

  /// 先頭 hunk の + 行のみ（修正後の項目。文脈行は含めない）。
  static String? firstHunkInsertedContent(String patchBody) {
    final hunks = _parseHunks(patchBody);
    if (hunks.isEmpty) return null;
    final lines = hunks.first.insertedLines;
    if (lines.isEmpty) return null;
    return _trimTrailingNl(lines.join('\n'));
  }

  /// 先頭 hunk の -/+ プレビュー（カード差分表示用）。
  static String? firstHunkChangedLinesPreview(String patchBody) {
    final preview = firstHunkDiffPreview(patchBody);
    if (preview == null || preview.isEmpty) return null;
    final buf = StringBuffer();
    for (final line in preview.deletedLines) {
      buf.writeln('-$line');
    }
    for (final line in preview.insertedLines) {
      buf.writeln('+$line');
    }
    return _trimTrailingNl(buf.toString());
  }

  /// 先頭 hunk の削除／追加行（カード差分プレビュー用。プレフィックスなし）。
  static CodingPatchDiffPreview? firstHunkDiffPreview(String patchBody) {
    final hunks = _parseHunks(patchBody);
    if (hunks.isEmpty) return null;
    final h = hunks.first;
    if (h.deletedLines.isEmpty && h.insertedLines.isEmpty) return null;
    return CodingPatchDiffPreview(
      deletedLines: List<String>.of(h.deletedLines),
      insertedLines: List<String>.of(h.insertedLines),
    );
  }

  static String? _applyRawDiff(
    String base,
    String rawDiff, {
    bool addFileBody = false,
  }) {
    final hunks = _parseHunks(rawDiff);
    if (hunks.isEmpty) return null;

    final onlyInserts = hunks.every(
      (h) => h.deletedLines.isEmpty && h.insertedLines.isNotEmpty,
    );
    // 追加のみ・ベース空 → 新規ファイル。
    // Add File は新側全体（+ 省略行含む）。Update の挿入のみは + 行だけ。
    if (onlyInserts && base.trim().isEmpty) {
      if (addFileBody) {
        return hunks.expand((h) => h.newLines).join('\n');
      }
      return hunks.expand((h) => h.insertedLines).join('\n');
    }

    var current = base;
    for (final hunk in hunks) {
      final next = _applyHunk(current, hunk);
      if (next == null) return null;
      current = next;
    }
    return current;
  }

  static String? _applyHunk(String base, _PatchHunk hunk) {
    if (hunk.oldLines.isEmpty) {
      if (hunk.newLines.isEmpty) return base;
      if (base.trim().isEmpty) return hunk.newLines.join('\n');
      return null;
    }

    // +/- が完全一致の hunk は no-op（適用成功扱い）
    if (hunk.deletedLines.isNotEmpty &&
        hunk.deletedLines.length == hunk.insertedLines.length &&
        _sameLines(hunk.deletedLines, hunk.insertedLines)) {
      return base;
    }

    final oldText = hunk.oldLines.join('\n');
    final newText = hunk.newLines.join('\n');

    final exact = _applyByLines(
      base,
      oldText,
      newText,
      ignoreTrailingWs: false,
    );
    if (exact != null) return exact;

    final soft = _applyByLines(base, oldText, newText, ignoreTrailingWs: true);
    if (soft != null) return soft;

    // コンテキスト無し: 削除行だけをキーに置換
    if (hunk.deletedLines.isNotEmpty) {
      final del = hunk.deletedLines.join('\n');
      final ins = hunk.insertedLines.join('\n');
      final d1 = _applyByLines(base, del, ins, ignoreTrailingWs: false);
      if (d1 != null) return d1;
      final d2 = _applyByLines(base, del, ins, ignoreTrailingWs: true);
      if (d2 != null) return d2;

      // インデント差を無視（先頭空白）
      final d3 = _applyByLines(
        base,
        del,
        ins,
        ignoreTrailingWs: true,
        ignoreLeadingWs: true,
      );
      if (d3 != null) return d3;

      // コメント等で行が連続していないとき。
      // 同じ文言が手前にもある場合は、最初の出現ではなく、
      // 同じ hunk の他の変更行に最も近いまとまりへ当てる。
      final anchored = _applyChangedLinesAnchored(base, hunk);
      if (anchored != null) return anchored;
    }

    // 全体をコンテキスト込みでインデント無視
    final loose = _applyByLines(
      base,
      oldText,
      newText,
      ignoreTrailingWs: true,
      ignoreLeadingWs: true,
    );
    if (loose != null) return loose;

    // 最後の手段: 行の中の連続空白も1つにそろえて探す。
    // Markdown の `*   項目` を `* 項目` に詰めて書くモデルへの対策。
    return _applyHunkCollapsedWs(base, hunk);
  }

  static final _wsRun = RegExp(r'\s+');

  /// 行頭・行末の空白を落とし、行の中の連続空白を1つにする。
  static String _collapse(String s) => s.trim().replaceAll(_wsRun, ' ');

  /// [oldLines] が空白をそろえて連続して一致する開始位置（0始まり）。
  static List<int> _collapsedMatchStarts(
    List<String> baseLines,
    List<String> oldLines,
  ) {
    final starts = <int>[];
    if (oldLines.isEmpty || baseLines.length < oldLines.length) return starts;
    final needle = [for (final line in oldLines) _collapse(line)];
    final hay = [for (final line in baseLines) _collapse(line)];
    for (var i = 0; i <= hay.length - needle.length; i++) {
      var match = true;
      for (var j = 0; j < needle.length; j++) {
        if (hay[i + j] != needle[j]) {
          match = false;
          break;
        }
      }
      if (match) starts.add(i);
    }
    return starts;
  }

  /// 空白をそろえて一意に当たるときだけ適用する。
  ///
  /// 文脈行はファイル側の原文を残し、`-` 行だけを `+` 行に置き換える。
  /// `+` 行が削除した行の並べ替えだけのときは、その行の原文（元の空白）を使う。
  static String? _applyHunkCollapsedWs(String base, _PatchHunk hunk) {
    final oldOps = [
      for (final op in hunk.ops)
        if (op.kind != '+') op,
    ];
    if (oldOps.isEmpty) return null;
    if (!oldOps.any((op) => _collapse(op.text).isNotEmpty)) return null;

    final baseLines = base.split('\n');
    final starts = _collapsedMatchStarts(baseLines, [
      for (final op in oldOps) op.text,
    ]);
    if (starts.length != 1) return null;
    final at = starts.single;

    final deletedOriginal = <String, String>{};
    var pos = at;
    for (final op in hunk.ops) {
      if (op.kind == '+') continue;
      if (op.kind == '-') {
        deletedOriginal.putIfAbsent(_collapse(op.text), () => baseLines[pos]);
      }
      pos++;
    }

    final replaced = <String>[];
    pos = at;
    for (final op in hunk.ops) {
      if (op.kind == '+') {
        replaced.add(deletedOriginal[_collapse(op.text)] ?? op.text);
      } else {
        if (op.kind == ' ') replaced.add(baseLines[pos]);
        pos++;
      }
    }
    return [
      ...baseLines.sublist(0, at),
      ...replaced,
      ...baseLines.sublist(at + oldOps.length),
    ].join('\n');
  }

  /// 適用に失敗した提案が、すでに現状へ反映されているか。
  ///
  /// どの hunk も、文脈行＋`+` 行の並びが、空白をそろえて現状に連続してある。
  /// 純粋な削除だけの hunk は判定できないので false。
  static bool isAlreadyApplied({
    required String baseContent,
    required CodingProposedPatch patch,
  }) {
    if (patch.isAddFile) return false;
    final hunks = _parseHunks(patch.rawDiff);
    if (hunks.isEmpty) return false;
    final baseLines = baseContent.replaceAll('\r\n', '\n').split('\n');
    for (final hunk in hunks) {
      if (!hunk.insertedLines.any((line) => _collapse(line).isNotEmpty)) {
        return false;
      }
      if (_collapsedMatchStarts(baseLines, hunk.newLines).isEmpty) {
        return false;
      }
    }
    return true;
  }

  /// [applyDetailed] が失敗したときの理由。Add File と、理由を特定できないときは null。
  static CodingPatchFailure? diagnoseFailure({
    required String baseContent,
    required CodingProposedPatch patch,
  }) {
    if (patch.isAddFile || patch.rawDiff.trim().isEmpty) return null;
    final hunks = _parseHunks(patch.rawDiff);
    if (hunks.isEmpty) {
      return const CodingPatchFailure(
        kind: CodingPatchFailureKind.noChanges,
        summary: '変更行（- と +）が1行も無い',
        detail:
            '提案に - 行も + 行もありません。本文をそのまま写しても変更になりません。'
            '変更しない行は先頭スペース、消す行は -、足す行は + にして、'
            '変更したい行だけを - と + の対で書く。',
      );
    }

    var current = baseContent.replaceAll('\r\n', '\n');
    for (var index = 0; index < hunks.length; index++) {
      final hunk = hunks[index];
      final next = _applyHunk(current, hunk);
      if (next != null) {
        current = next;
        continue;
      }
      final label = hunks.length > 1 ? 'Patch の ${index + 1} か所目' : 'この Patch';
      final oldLines = [
        for (final op in hunk.ops)
          if (op.kind != '+') op.text,
      ];
      if (oldLines.every((line) => _collapse(line).isEmpty)) {
        return CodingPatchFailure(
          kind: CodingPatchFailureKind.noContext,
          summary: '+ だけで、位置を決める文脈行が無い',
          detail:
              '$label は + だけで、位置を決める文脈行がありません。'
              '入れる場所の前後の現状の行を、先頭スペースの文脈行として付ける。',
        );
      }
      final baseLines = current.split('\n');
      final known = {for (final line in baseLines) _collapse(line)};
      final missing = [
        for (final line in oldLines)
          if (_collapse(line).isNotEmpty && !known.contains(_collapse(line)))
            line,
      ];
      if (missing.isNotEmpty) {
        final shown = missing
            .take(3)
            .map((line) => '  「${line.trim()}」')
            .join('\n');
        final more = missing.length > 3 ? '\n  ほか ${missing.length - 3} 行' : '';
        return CodingPatchFailure(
          kind: CodingPatchFailureKind.linesMissing,
          summary: '- 行や文脈行が現状に無い（${missing.length} 行）',
          detail:
              '$label の次の行が、現状に存在しません:\n$shown$more\n'
              '現状の行をそのままコピーして - 行と文脈行に使う。言い換えや要約をしない。',
        );
      }
      final starts = _collapsedMatchStarts(baseLines, oldLines);
      if (starts.length > 1) {
        return CodingPatchFailure(
          kind: CodingPatchFailureKind.ambiguous,
          summary: '文脈行が ${starts.length} か所に一致して、位置が決まらない',
          detail:
              '$label の文脈行は、現状の ${starts.length} か所に一致します。'
              'その箇所にしか無い行（見出し、固有の名前を含む行）を、前後の文脈行に加える。',
        );
      }
      return CodingPatchFailure(
        kind: CodingPatchFailureKind.notContiguous,
        summary: '各行は現状にあるが、連続した並びになっていない',
        detail:
            '$label の行は、現状にはあるものの、連続した並びになっていません。'
            '途中の行を省略せず、現状の連続した行を、順番どおりに写す。',
      );
    }
    return null;
  }

  static bool _sameLines(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// 削除／追加の行数が同じとき、異なる行を同じまとまりとして置換する。
  ///
  /// 行ごとにファイル先頭から置換すると、88行目と同じ文言が60行目にもあるとき
  /// 60行目と89行目のように離れた行を一緒に直してしまう。
  /// 候補が複数あるときは、変更行どうしの間隔が最小の組だけを採用する。
  /// 組が離れている、または同じ間隔の組が複数あるときは null。
  static String? _applyChangedLinesAnchored(String base, _PatchHunk hunk) {
    final del = hunk.deletedLines;
    final ins = hunk.insertedLines;
    if (del.isEmpty || del.length != ins.length) return null;

    final jobs = <int>[];
    for (var i = 0; i < del.length; i++) {
      if (del[i] != ins[i]) jobs.add(i);
    }
    if (jobs.isEmpty) return base;

    final baseLines = base.split('\n');
    final hits = <List<({int index, int penalty})>>[];
    for (final job in jobs) {
      final found = _lineHits(baseLines, del[job]);
      if (found.isEmpty) return null;
      hits.add(found);
    }

    // 変更行のあいだにコメントが数行あっても同一箇所とみなす上限。
    const maxStep = 8;
    final picked =
        _pickAnchoredLines(hits, maxStep: maxStep) ?? _pickSoleHits(hits);
    if (picked == null) return null;

    final lines = List<String>.of(baseLines);
    for (var n = 0; n < picked.length; n++) {
      lines[picked[n]] = ins[jobs[n]];
    }
    return lines.join('\n');
  }

  /// 間隔が最小の組。同じ間隔が複数あるときは null。
  /// 隣の変更行から [maxStep] 行より離れた組は、近い組があるときの候補にしない。
  static List<int>? _pickAnchoredLines(
    List<List<({int index, int penalty})>> hits, {
    required int maxStep,
  }) {
    List<int>? best;
    var bestSpan = 1 << 30;
    var bestPenalty = 1 << 30;
    var ties = 0;
    var visits = 0;

    void consider(List<int> chosen, int penalty) {
      final span = chosen.last - chosen.first;
      if (span > bestSpan || (span == bestSpan && penalty > bestPenalty)) {
        return;
      }
      if (span == bestSpan && penalty == bestPenalty) {
        ties++;
        return;
      }
      best = List<int>.of(chosen);
      bestSpan = span;
      bestPenalty = penalty;
      ties = 1;
    }

    bool walk(int jobPos, List<int> chosen, int prev, int penalty) {
      if (++visits > 20000) return false;
      if (jobPos == hits.length) {
        consider(chosen, penalty);
        return true;
      }
      for (final hit in hits[jobPos]) {
        if (prev >= 0) {
          if (hit.index <= prev) continue;
          if (hit.index - prev > maxStep) continue;
        }
        chosen.add(hit.index);
        final ok = walk(jobPos + 1, chosen, hit.index, penalty + hit.penalty);
        chosen.removeLast();
        if (!ok) return false;
      }
      return true;
    }

    if (!walk(0, <int>[], -1, 0)) return null;
    if (best == null || ties != 1) return null;
    return best;
  }

  /// 各行の一致が1箇所だけのとき、その組をファイル順のまま使う。
  static List<int>? _pickSoleHits(List<List<({int index, int penalty})>> hits) {
    if (hits.any((h) => h.length != 1)) return null;
    final only = [for (final h in hits) h.single.index];
    for (var i = 1; i < only.length; i++) {
      if (only[i] <= only[i - 1]) return null;
    }
    return only;
  }

  /// [needle] に一致する行。完全一致を優先し、行末・行頭の空白差は罰則つきで残す。
  static List<({int index, int penalty})> _lineHits(
    List<String> baseLines,
    String needle,
  ) {
    final trimRight = needle.trimRight();
    final trim = needle.trim();
    final hits = <({int index, int penalty})>[];
    for (var i = 0; i < baseLines.length; i++) {
      final line = baseLines[i];
      if (line == needle) {
        hits.add((index: i, penalty: 0));
      } else if (line.trimRight() == trimRight) {
        hits.add((index: i, penalty: 1));
      } else if (trim.isNotEmpty && line.trim() == trim) {
        hits.add((index: i, penalty: 2));
      }
    }
    return hits;
  }

  static List<_PatchHunk> _parseHunks(String patchBody) {
    final normalized = patchBody.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final hunkLineGroups = <List<String>>[];
    var current = <String>[];

    void pushCurrent() {
      if (current.isNotEmpty) {
        hunkLineGroups.add(current);
        current = <String>[];
      }
    }

    for (final line in lines) {
      if (line.startsWith('***')) continue;
      if (line.startsWith('--- ') || line.startsWith('+++ ')) continue;
      if (line.startsWith('diff ')) continue;
      if (line.startsWith('index ')) continue;
      if (line.trimRight() == '```' || line.startsWith('```')) {
        continue;
      }
      if (line.startsWith('@@')) {
        pushCurrent();
        continue;
      }
      current.add(line);
    }
    pushCurrent();

    final hunks = <_PatchHunk>[];
    for (final group in hunkLineGroups) {
      final trimmed = _trimTrailingEmptyLines(group);
      if (trimmed.isEmpty) continue;
      final hunk = _hunkFromLines(trimmed);
      if (hunk != null) hunks.add(hunk);
    }
    return hunks;
  }

  static List<String> _trimTrailingEmptyLines(List<String> lines) {
    var end = lines.length;
    while (end > 0 && lines[end - 1].isEmpty) {
      end--;
    }
    return end == lines.length ? lines : lines.sublist(0, end);
  }

  static _PatchHunk? _hunkFromLines(List<String> lines) {
    final oldLines = <String>[];
    final newLines = <String>[];
    final deletedLines = <String>[];
    final insertedLines = <String>[];
    final ops = <({String kind, String text})>[];
    var sawChange = false;

    for (final line in lines) {
      if (line.startsWith('-')) {
        final body = line.substring(1);
        oldLines.add(body);
        deletedLines.add(body);
        ops.add((kind: '-', text: body));
        sawChange = true;
      } else if (line.startsWith('+')) {
        final body = line.substring(1);
        newLines.add(body);
        insertedLines.add(body);
        ops.add((kind: '+', text: body));
        sawChange = true;
      } else if (line.startsWith(' ')) {
        final body = line.substring(1);
        oldLines.add(body);
        newLines.add(body);
        ops.add((kind: ' ', text: body));
      } else if (line.isEmpty) {
        // 空行は文脈
        oldLines.add('');
        newLines.add('');
        ops.add((kind: ' ', text: ''));
      } else {
        // LLM が文脈行の先頭スペースを省略したケース
        oldLines.add(line);
        newLines.add(line);
        ops.add((kind: ' ', text: line));
      }
    }

    if (!sawChange && oldLines.isEmpty && newLines.isEmpty) return null;
    if (!sawChange) return null;
    return _PatchHunk(
      oldLines: oldLines,
      newLines: newLines,
      deletedLines: deletedLines,
      insertedLines: insertedLines,
      ops: ops,
    );
  }

  /// 連続行一致で old を探し、該当行ブロックを new で置換する。
  static String? _applyByLines(
    String base,
    String oldS,
    String newS, {
    required bool ignoreTrailingWs,
    bool ignoreLeadingWs = false,
  }) {
    final oldLines = _splitKeepStructure(oldS);
    if (oldLines.isEmpty) return null;
    final baseLines = base.split('\n');
    if (baseLines.length < oldLines.length) return null;

    String norm(String line) {
      var s = line;
      if (ignoreTrailingWs) s = s.trimRight();
      if (ignoreLeadingWs) s = s.trimLeft();
      return s;
    }

    int? matchAt;
    for (var i = 0; i <= baseLines.length - oldLines.length; i++) {
      var match = true;
      for (var j = 0; j < oldLines.length; j++) {
        if (norm(baseLines[i + j]) != norm(oldLines[j])) {
          match = false;
          break;
        }
      }
      if (!match) continue;
      if (matchAt != null) {
        // 複数箇所ヒットは危険なので失敗扱い
        return null;
      }
      matchAt = i;
    }
    if (matchAt == null) return null;

    final i = matchAt;
    final before = baseLines.sublist(0, i);
    final after = baseLines.sublist(i + oldLines.length);
    final newLines = _splitKeepStructure(newS);
    return [...before, ...newLines, ...after].join('\n');
  }

  /// `split('\n')` と同じ。空文字は空リストではなく `['']`。
  static List<String> _splitKeepStructure(String s) {
    if (s.isEmpty) return const [''];
    return s.split('\n');
  }

  static String _trimTrailingNl(String s) {
    if (s.endsWith('\n')) return s.substring(0, s.length - 1);
    return s;
  }
}
