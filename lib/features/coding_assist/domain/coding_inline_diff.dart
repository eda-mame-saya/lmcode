/// エディタ仮適用レビュー用の行単位差分（共通接頭／接尾で分割）。
enum CodingInlineDiffOp { equal, delete, insert }

final class CodingInlineDiffLine {
  const CodingInlineDiffLine({
    required this.op,
    required this.text,
    this.beforeLine,
    this.afterLine,
  });

  final CodingInlineDiffOp op;
  final String text;

  /// 適用前ファイル上の行番号（1-based）。delete／equal のみ。
  final int? beforeLine;

  /// 適用後ファイル上の行番号（1-based）。insert／equal のみ。
  final int? afterLine;
}

abstract final class CodingInlineDiff {
  /// [beforeContent] と [afterContent] から赤／緑表示用の行列を作る。
  /// Agent パッチは1ブロック置換が多いため、共通接頭・接尾の分割で足りる。
  static List<CodingInlineDiffLine> linesFromBeforeAfter({
    required String beforeContent,
    required String afterContent,
  }) {
    final before = _logicalLines(beforeContent);
    final after = _logicalLines(afterContent);

    if (before.isEmpty && after.isEmpty) {
      return const [];
    }
    if (_sameLines(before, after)) {
      return [
        for (var i = 0; i < after.length; i++)
          CodingInlineDiffLine(
            op: CodingInlineDiffOp.equal,
            text: after[i],
            beforeLine: i + 1,
            afterLine: i + 1,
          ),
      ];
    }

    var prefix = 0;
    final minLen = before.length < after.length ? before.length : after.length;
    while (prefix < minLen && before[prefix] == after[prefix]) {
      prefix++;
    }

    var suffix = 0;
    while (suffix < before.length - prefix &&
        suffix < after.length - prefix &&
        before[before.length - 1 - suffix] == after[after.length - 1 - suffix]) {
      suffix++;
    }

    final out = <CodingInlineDiffLine>[];
    for (var i = 0; i < prefix; i++) {
      out.add(
        CodingInlineDiffLine(
          op: CodingInlineDiffOp.equal,
          text: before[i],
          beforeLine: i + 1,
          afterLine: i + 1,
        ),
      );
    }
    for (var i = prefix; i < before.length - suffix; i++) {
      out.add(
        CodingInlineDiffLine(
          op: CodingInlineDiffOp.delete,
          text: before[i],
          beforeLine: i + 1,
        ),
      );
    }
    for (var i = prefix; i < after.length - suffix; i++) {
      out.add(
        CodingInlineDiffLine(
          op: CodingInlineDiffOp.insert,
          text: after[i],
          afterLine: i + 1,
        ),
      );
    }
    final beforeSuffixStart = before.length - suffix;
    final afterSuffixStart = after.length - suffix;
    for (var i = 0; i < suffix; i++) {
      out.add(
        CodingInlineDiffLine(
          op: CodingInlineDiffOp.equal,
          text: after[afterSuffixStart + i],
          beforeLine: beforeSuffixStart + i + 1,
          afterLine: afterSuffixStart + i + 1,
        ),
      );
    }
    return out;
  }

  /// 最初の変更行インデックス（0-based）。無ければ null。
  static int? firstChangeIndex(List<CodingInlineDiffLine> lines) {
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].op != CodingInlineDiffOp.equal) return i;
    }
    return null;
  }

  /// 変更行の前後 [contextLines] 行だけ残し、遠い一致行は畳む。
  /// 削除行が長いファイルの先頭・末尾に埋もれないようにする。
  static List<CodingInlineDiffLine> collapseUnchanged(
    List<CodingInlineDiffLine> lines, {
    int contextLines = 3,
  }) {
    if (lines.isEmpty) return lines;
    final changed = <int>[];
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].op != CodingInlineDiffOp.equal) changed.add(i);
    }
    if (changed.isEmpty) return lines;

    final keep = List<bool>.filled(lines.length, false);
    for (final i in changed) {
      final from = i - contextLines < 0 ? 0 : i - contextLines;
      final to = i + contextLines >= lines.length
          ? lines.length - 1
          : i + contextLines;
      for (var j = from; j <= to; j++) {
        keep[j] = true;
      }
    }

    final out = <CodingInlineDiffLine>[];
    var i = 0;
    while (i < lines.length) {
      if (keep[i]) {
        out.add(lines[i]);
        i++;
        continue;
      }
      final start = i;
      while (i < lines.length && !keep[i]) {
        i++;
      }
      final skipped = i - start;
      out.add(
        CodingInlineDiffLine(
          op: CodingInlineDiffOp.equal,
          text: '… $skipped 行（変更なし・省略）',
        ),
      );
    }
    return out;
  }

  /// カード用。削除行・追加行だけを取り出す（一致行は捨てる）。
  static CodingInlineDiffChangePreview changePreview(
    List<CodingInlineDiffLine> lines,
  ) {
    final deleted = <String>[];
    final inserted = <String>[];
    for (final line in lines) {
      switch (line.op) {
        case CodingInlineDiffOp.delete:
          deleted.add(line.text);
        case CodingInlineDiffOp.insert:
          inserted.add(line.text);
        case CodingInlineDiffOp.equal:
          break;
      }
    }
    return CodingInlineDiffChangePreview(
      deletedLines: deleted,
      insertedLines: inserted,
    );
  }

  static List<String> _logicalLines(String content) {
    final normalized = content.replaceAll('\r\n', '\n');
    if (normalized.isEmpty) return const [];
    final lines = normalized.split('\n');
    if (lines.length > 1 && lines.last.isEmpty) {
      return lines.sublist(0, lines.length - 1);
    }
    return lines;
  }

  static bool _sameLines(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// [CodingInlineDiff.changePreview] の結果。
final class CodingInlineDiffChangePreview {
  const CodingInlineDiffChangePreview({
    required this.deletedLines,
    required this.insertedLines,
  });

  final List<String> deletedLines;
  final List<String> insertedLines;

  bool get isEmpty => deletedLines.isEmpty && insertedLines.isEmpty;
}
