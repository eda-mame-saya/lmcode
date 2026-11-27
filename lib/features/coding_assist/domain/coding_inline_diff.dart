import 'dart:typed_data';

/// エディタ仮適用レビュー用の行単位差分（Myers 差分＋変更塊＝hunk 単位）。
enum CodingInlineDiffOp { equal, delete, insert }

final class CodingInlineDiffLine {
  const CodingInlineDiffLine({
    required this.op,
    required this.text,
    this.beforeLine,
    this.afterLine,
    this.hunkIndex,
  });

  final CodingInlineDiffOp op;
  final String text;

  /// 適用前ファイル上の行番号（1-based）。delete／equal のみ。
  final int? beforeLine;

  /// 適用後ファイル上の行番号（1-based）。insert／equal のみ。
  final int? afterLine;

  /// 変更行（delete／insert）が属する hunk の番号（0-based）。equal は null。
  final int? hunkIndex;
}

/// 連続した変更行のまとまり。Keep／Undo の単位。
final class CodingInlineDiffHunk {
  const CodingInlineDiffHunk({
    required this.index,
    required this.beforeStart,
    required this.afterStart,
    required this.deletedLines,
    required this.insertedLines,
  });

  /// 0-based。
  final int index;

  /// 適用前ファイルでの開始行（1-based）。削除行が無い純挿入では挿入位置の行。
  final int beforeStart;

  /// 適用後ファイルでの開始行（1-based）。追加行が無い純削除では削除位置の行。
  final int afterStart;

  final List<String> deletedLines;
  final List<String> insertedLines;

  int get afterEnd => insertedLines.isEmpty
      ? afterStart
      : afterStart + insertedLines.length - 1;

  int get beforeEnd => deletedLines.isEmpty
      ? beforeStart
      : beforeStart + deletedLines.length - 1;
}

/// hunk を Keep／Undo したあとの適用前・適用後本文。
final class CodingInlineDiffResolved {
  const CodingInlineDiffResolved({
    required this.beforeContent,
    required this.afterContent,
    required this.remainingHunks,
  });

  final String beforeContent;
  final String afterContent;
  final int remainingHunks;
}

abstract final class CodingInlineDiff {
  /// Myers 差分の編集距離上限。超えたら共通接頭・接尾だけで1塊にする。
  static const int _maxEditDistance = 2000;

  /// [beforeContent] と [afterContent] から赤／緑表示用の行列を作る。
  /// 上と下だけ変わっていれば、中間は一致行として残り hunk も別になる。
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

    final ops = _diffOps(before, after);
    final out = <CodingInlineDiffLine>[];
    var bi = 0;
    var ai = 0;
    var hunk = -1;
    var inChange = false;
    for (final op in ops) {
      switch (op) {
        case CodingInlineDiffOp.equal:
          out.add(
            CodingInlineDiffLine(
              op: op,
              text: after[ai],
              beforeLine: bi + 1,
              afterLine: ai + 1,
            ),
          );
          bi++;
          ai++;
          inChange = false;
        case CodingInlineDiffOp.delete:
          if (!inChange) {
            hunk++;
            inChange = true;
          }
          out.add(
            CodingInlineDiffLine(
              op: op,
              text: before[bi],
              beforeLine: bi + 1,
              hunkIndex: hunk,
            ),
          );
          bi++;
        case CodingInlineDiffOp.insert:
          if (!inChange) {
            hunk++;
            inChange = true;
          }
          out.add(
            CodingInlineDiffLine(
              op: op,
              text: after[ai],
              afterLine: ai + 1,
              hunkIndex: hunk,
            ),
          );
          ai++;
      }
    }
    return out;
  }

  /// 行列から hunk 一覧を作る。
  static List<CodingInlineDiffHunk> hunksFromLines(
    List<CodingInlineDiffLine> lines,
  ) {
    final hunks = <CodingInlineDiffHunk>[];
    var bi = 0;
    var ai = 0;
    int? current;
    var deleted = <String>[];
    var inserted = <String>[];
    var startBefore = 1;
    var startAfter = 1;

    void flush() {
      if (current == null) return;
      hunks.add(
        CodingInlineDiffHunk(
          index: current!,
          beforeStart: startBefore,
          afterStart: startAfter,
          deletedLines: deleted,
          insertedLines: inserted,
        ),
      );
      current = null;
      deleted = <String>[];
      inserted = <String>[];
    }

    for (final line in lines) {
      if (line.op == CodingInlineDiffOp.equal) {
        flush();
        // collapseUnchanged の省略行（行番号なし）は数えない
        if (line.beforeLine != null || line.afterLine != null) {
          bi = line.beforeLine ?? bi + 1;
          ai = line.afterLine ?? ai + 1;
        }
        continue;
      }
      final h = line.hunkIndex;
      if (h == null) continue;
      if (current != h) {
        flush();
        current = h;
        startBefore = line.op == CodingInlineDiffOp.delete
            ? (line.beforeLine ?? bi + 1)
            : bi + 1;
        startAfter = line.op == CodingInlineDiffOp.insert
            ? (line.afterLine ?? ai + 1)
            : ai + 1;
      }
      if (line.op == CodingInlineDiffOp.delete) {
        deleted.add(line.text);
        bi = line.beforeLine ?? bi + 1;
      } else {
        inserted.add(line.text);
        ai = line.afterLine ?? ai + 1;
      }
    }
    flush();
    return hunks;
  }

  /// 本文どうしから hunk 一覧を作る。
  static List<CodingInlineDiffHunk> hunks({
    required String beforeContent,
    required String afterContent,
  }) {
    return hunksFromLines(
      linesFromBeforeAfter(
        beforeContent: beforeContent,
        afterContent: afterContent,
      ),
    );
  }

  /// [hunkIndex] の hunk だけ Keep（採用して基準にする）／Undo（元に戻す）する。
  /// 返す [CodingInlineDiffResolved.afterContent] がディスク上の本文、
  /// [CodingInlineDiffResolved.beforeContent] が次の Undo 基準。
  static CodingInlineDiffResolved? resolveHunk({
    required String beforeContent,
    required String afterContent,
    required int hunkIndex,
    required bool keep,
  }) {
    final lines = linesFromBeforeAfter(
      beforeContent: beforeContent,
      afterContent: afterContent,
    );
    final beforeOut = <String>[];
    final afterOut = <String>[];
    var found = false;
    var total = 0;
    for (final line in lines) {
      final h = line.hunkIndex;
      if (h != null && h + 1 > total) total = h + 1;
      switch (line.op) {
        case CodingInlineDiffOp.equal:
          beforeOut.add(line.text);
          afterOut.add(line.text);
        case CodingInlineDiffOp.delete:
          if (line.hunkIndex == hunkIndex) {
            found = true;
            // Keep: 削除を確定（両側から消える）／Undo: 削除を取り消し（両側に残る）
            if (!keep) {
              beforeOut.add(line.text);
              afterOut.add(line.text);
            }
          } else {
            beforeOut.add(line.text);
          }
        case CodingInlineDiffOp.insert:
          if (line.hunkIndex == hunkIndex) {
            found = true;
            // Keep: 追加を確定（両側に入る）／Undo: 追加を取り消し（両側から消える）
            if (keep) {
              beforeOut.add(line.text);
              afterOut.add(line.text);
            }
          } else {
            afterOut.add(line.text);
          }
      }
    }
    if (!found) return null;
    return CodingInlineDiffResolved(
      beforeContent: _joinLines(beforeOut, beforeContent),
      afterContent: _joinLines(afterOut, afterContent),
      remainingHunks: total - 1,
    );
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

  /// 編集列（equal／delete／insert）。変更塊の中は delete を先、insert を後に並べる。
  static List<CodingInlineDiffOp> _diffOps(
    List<String> a,
    List<String> b,
  ) {
    var prefix = 0;
    final minLen = a.length < b.length ? a.length : b.length;
    while (prefix < minLen && a[prefix] == b[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < a.length - prefix &&
        suffix < b.length - prefix &&
        a[a.length - 1 - suffix] == b[b.length - 1 - suffix]) {
      suffix++;
    }
    final ma = a.sublist(prefix, a.length - suffix);
    final mb = b.sublist(prefix, b.length - suffix);

    final middle = _myers(ma, mb) ?? _blockOps(ma.length, mb.length);
    return [
      for (var i = 0; i < prefix; i++) CodingInlineDiffOp.equal,
      ..._deletesBeforeInserts(middle),
      for (var i = 0; i < suffix; i++) CodingInlineDiffOp.equal,
    ];
  }

  static List<CodingInlineDiffOp> _blockOps(int deletes, int inserts) => [
    for (var i = 0; i < deletes; i++) CodingInlineDiffOp.delete,
    for (var i = 0; i < inserts; i++) CodingInlineDiffOp.insert,
  ];

  static List<CodingInlineDiffOp> _deletesBeforeInserts(
    List<CodingInlineDiffOp> ops,
  ) {
    final out = <CodingInlineDiffOp>[];
    var del = 0;
    var ins = 0;
    void flush() {
      for (var i = 0; i < del; i++) {
        out.add(CodingInlineDiffOp.delete);
      }
      for (var i = 0; i < ins; i++) {
        out.add(CodingInlineDiffOp.insert);
      }
      del = 0;
      ins = 0;
    }

    for (final op in ops) {
      switch (op) {
        case CodingInlineDiffOp.equal:
          flush();
          out.add(op);
        case CodingInlineDiffOp.delete:
          del++;
        case CodingInlineDiffOp.insert:
          ins++;
      }
    }
    flush();
    return out;
  }

  /// Myers O(ND)。編集距離が [_maxEditDistance] を超えたら null。
  static List<CodingInlineDiffOp>? _myers(List<String> a, List<String> b) {
    final n = a.length;
    final m = b.length;
    if (n == 0 && m == 0) return const [];
    if (n == 0) return _blockOps(0, m);
    if (m == 0) return _blockOps(n, 0);

    final max = n + m;
    final limit = max < _maxEditDistance ? max : _maxEditDistance;
    final off = max + 1;
    final v = Int32List(2 * max + 3);
    // trace[d] は d ラウンド終了時点の k=-d..d の x（添字は k + d）。
    final trace = <Int32List>[];

    int? finalD;
    for (var d = 0; d <= limit; d++) {
      for (var k = -d; k <= d; k += 2) {
        int x;
        if (k == -d || (k != d && v[off + k - 1] < v[off + k + 1])) {
          x = v[off + k + 1];
        } else {
          x = v[off + k - 1] + 1;
        }
        var y = x - k;
        while (x < n && y < m && a[x] == b[y]) {
          x++;
          y++;
        }
        v[off + k] = x;
        if (x >= n && y >= m) {
          finalD = d;
          break;
        }
      }
      trace.add(Int32List.fromList(v.sublist(off - d, off + d + 1)));
      if (finalD != null) break;
    }
    if (finalD == null) return null;

    final rev = <CodingInlineDiffOp>[];
    var x = n;
    var y = m;
    for (var d = finalD; d > 0; d--) {
      final prev = trace[d - 1];
      int prevAt(int k) => prev[k + (d - 1)];
      final k = x - y;
      final int prevK;
      if (k == -d || (k != d && prevAt(k - 1) < prevAt(k + 1))) {
        prevK = k + 1;
      } else {
        prevK = k - 1;
      }
      final prevX = prevAt(prevK);
      final prevY = prevX - prevK;
      while (x > prevX && y > prevY) {
        rev.add(CodingInlineDiffOp.equal);
        x--;
        y--;
      }
      rev.add(
        x == prevX ? CodingInlineDiffOp.insert : CodingInlineDiffOp.delete,
      );
      x = prevX;
      y = prevY;
    }
    while (x > 0 && y > 0) {
      rev.add(CodingInlineDiffOp.equal);
      x--;
      y--;
    }
    return rev.reversed.toList();
  }

  static String _joinLines(List<String> lines, String original) {
    if (lines.isEmpty) return '';
    final text = lines.join('\n');
    final normalized = original.replaceAll('\r\n', '\n');
    return normalized.endsWith('\n') ? '$text\n' : text;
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
