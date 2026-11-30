/// 罫線で画面の下絵を出す＋（S16 設計「罫線UI」）の純粋ロジック。
///
/// 画面ID の読み取り・採番・新規／修正の判定・応答の読み取り・画面一覧の更新を持つ。
/// ディスク入出力は持たない（`data/coding_screen_design_store.dart`）。
library;

/// 画面設計フォルダ（ワークスペース相対）。
const codingScreenDesignDir = 'document/画面設計';

/// 画面一覧（ワークスペース相対）。
const codingScreenListPath = '$codingScreenDesignDir/画面一覧.md';

/// 画面ID の最大番号（数字2桁固定）。
const codingScreenIdMax = 99;

/// 画面名の最大文字数。
const codingScreenNameMaxChars = 30;

/// 役割の最大文字数。
const codingScreenRoleMaxChars = 80;

/// 1送信で残す図の最大枚数。
const codingScreenFigureMax = 3;

/// 形が欠けたとき、1回だけ送る書き直し文。
const codingScreenDesignRewritePrompt =
    '画面ID: と 画面: と 目的: と 領域: を書いてください。\n'
    '下絵は ```text の中に、┌ で始まり └ で終わる図にしてください。\n'
    '```tool と Begin/End Patch は書かないでください。';

/// 上限後の検査で使う、完了の形の一文。
const codingScreenDesignCompletionText =
    '画面ID:、画面:、目的:、領域: と、```text 内の罫線を書いてください。'
    'Begin/End Patch は禁止です。';

// ---------------------------------------------------------------------------
// 文字の整形
// ---------------------------------------------------------------------------

/// 全角英数字を半角にそろえる（長さは変わらない）。
String codingScreenDesignHalfWidth(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    final isUpper = rune >= 0xFF21 && rune <= 0xFF3A;
    final isLower = rune >= 0xFF41 && rune <= 0xFF5A;
    final isDigit = rune >= 0xFF10 && rune <= 0xFF19;
    if (isUpper || isLower || isDigit) {
      out.writeCharCode(rune - 0xFEE0);
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

const _voicedHiragana = <int>{
  0x304B, 0x304D, 0x304F, 0x3051, 0x3053, // か行
  0x3055, 0x3057, 0x3059, 0x305B, 0x305D, // さ行
  0x305F, 0x3061, 0x3064, 0x3066, 0x3068, // た行
  0x306F, 0x3072, 0x3075, 0x3078, 0x307B, // は行
};

const _semiVoicedHiragana = <int>{0x306F, 0x3072, 0x3075, 0x3078, 0x307B};

int? _composeKana(int base, int mark) {
  var offset = 0;
  var hira = base;
  if (base >= 0x30A1 && base <= 0x30F6) {
    offset = 0x60;
    hira = base - 0x60;
  } else if (base < 0x3041 || base > 0x3096) {
    return null;
  }
  if (mark == 0x3099) {
    if (hira == 0x3046) return 0x3094 + offset; // う → ゔ／ウ → ヴ
    if (_voicedHiragana.contains(hira)) return hira + 1 + offset;
  } else if (mark == 0x309A) {
    if (_semiVoicedHiragana.contains(hira)) return hira + 2 + offset;
  }
  return null;
}

/// かな + 濁点／半濁点の結合を NFC にそろえる（macOS のファイル名由来の分解形対策）。
String codingScreenDesignNfc(String text) {
  if (!text.contains('\u3099') && !text.contains('\u309A')) return text;
  final out = <int>[];
  for (final rune in text.runes) {
    if ((rune == 0x3099 || rune == 0x309A) && out.isNotEmpty) {
      final composed = _composeKana(out.last, rune);
      if (composed != null) {
        out[out.length - 1] = composed;
        continue;
      }
    }
    out.add(rune);
  }
  return String.fromCharCodes(out);
}

String _clipRunes(String text, int max) {
  final runes = text.runes.toList();
  if (runes.length <= max) return text;
  return String.fromCharCodes(runes.take(max));
}

/// 画面名の整形。空なら `画面`。
String codingSanitizeScreenName(String raw) {
  var text = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  text = codingScreenDesignNfc(text);
  text = _clipRunes(text, codingScreenNameMaxChars).trim();
  return text.isEmpty ? '画面' : text;
}

/// 役割の整形。空文字を返しうる。
String codingSanitizeScreenRole(String raw) {
  var text = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return _clipRunes(text, codingScreenRoleMaxChars).trim();
}

/// 表セル用。`|` は `\|`、改行は空白。
String codingEscapeScreenTableCell(String raw) {
  return raw.replaceAll(RegExp(r'\r?\n|\r'), ' ').replaceAll('|', r'\|').trim();
}

/// `S03_ホーム.md` 形式のファイル名。
String codingScreenDesignFileName(String id, String name) {
  var text = name.replaceAll(RegExp(r'\s+'), '_');
  text = text.replaceAll(RegExp(r'[/\\:*?"<>|]'), '');
  text = text.replaceAll(RegExp(r'^[._]+|[._]+$'), '');
  if (text.isEmpty) text = '画面';
  return '${id}_$text.md';
}

// ---------------------------------------------------------------------------
// 画面ID
// ---------------------------------------------------------------------------

final _screenIdToken = RegExp(r'(?<![A-Za-z0-9])[Ss](\d{1,2})(?!\d)');

String _formatScreenId(int number) => 'S${number.toString().padLeft(2, '0')}';

/// `S3`・`s03`・`Ｓ０３` などを `S03` にそろえる。ID でなければ null。
String? codingNormalizeScreenId(String raw) {
  final text = codingScreenDesignHalfWidth(raw).trim();
  final match = RegExp(r'^[Ss](\d{1,2})$').firstMatch(text);
  if (match == null) return null;
  final number = int.parse(match.group(1)!);
  if (number < 1 || number > codingScreenIdMax) return null;
  return _formatScreenId(number);
}

/// 本文中の画面ID と位置（半角化後の文字列上の位置。長さは元と同じ）。
final class CodingScreenIdMatch {
  const CodingScreenIdMatch({
    required this.id,
    required this.start,
    required this.end,
  });

  final String id;
  final int start;
  final int end;
}

List<CodingScreenIdMatch> codingFindScreenIds(String text) {
  final half = codingScreenDesignHalfWidth(text);
  final out = <CodingScreenIdMatch>[];
  for (final match in _screenIdToken.allMatches(half)) {
    final number = int.parse(match.group(1)!);
    if (number < 1 || number > codingScreenIdMax) continue;
    out.add(
      CodingScreenIdMatch(
        id: _formatScreenId(number),
        start: match.start,
        end: match.end,
      ),
    );
  }
  return out;
}

/// 重複を除いた画面ID（出現順）。
List<String> codingExtractScreenIds(String text) {
  final seen = <String>{};
  final out = <String>[];
  for (final match in codingFindScreenIds(text)) {
    if (seen.add(match.id)) out.add(match.id);
  }
  return out;
}

/// 画面ID の最大番号＋1。上限を超えるときは null。
String? codingNextScreenId(Iterable<String> existingIds) {
  var max = 0;
  for (final raw in existingIds) {
    final id = codingNormalizeScreenId(raw);
    if (id == null) continue;
    final number = int.parse(id.substring(1));
    if (number > max) max = number;
  }
  if (max >= codingScreenIdMax) return null;
  return _formatScreenId(max + 1);
}

// ---------------------------------------------------------------------------
// 画面一覧
// ---------------------------------------------------------------------------

final class CodingScreenEntry {
  const CodingScreenEntry({
    required this.id,
    required this.name,
    this.role = '',
    this.designFile,
  });

  final String id;
  final String name;
  final String role;

  /// 設計リンクのファイル名（`S01_ログイン.md`）。
  final String? designFile;
}

final class CodingScreenTransition {
  const CodingScreenTransition({
    required this.from,
    required this.to,
    this.condition = '',
  });

  final String from;
  final String to;
  final String condition;

  @override
  bool operator ==(Object other) =>
      other is CodingScreenTransition &&
      other.from == from &&
      other.to == to &&
      other.condition == condition;

  @override
  int get hashCode => Object.hash(from, to, condition);

  @override
  String toString() => '$from→$to${condition.isEmpty ? '' : ': $condition'}';
}

final class CodingScreenListParse {
  const CodingScreenListParse({
    required this.screens,
    required this.transitions,
    required this.broken,
  });

  const CodingScreenListParse.empty()
    : screens = const [],
      transitions = const [],
      broken = false;

  final List<CodingScreenEntry> screens;
  final List<CodingScreenTransition> transitions;

  /// 本文はあるが、画面の表を読めなかった。
  final bool broken;

  CodingScreenEntry? screenById(String id) {
    for (final screen in screens) {
      if (screen.id == id) return screen;
    }
    return null;
  }
}

const _screenTableHeader = ['画面ID', '画面名', '役割', '設計'];
const _transitionTableHeader = ['元', '先', '条件'];

List<String> _splitTableRow(String line) {
  var text = line.trim();
  if (text.startsWith('|')) text = text.substring(1);
  if (text.endsWith('|') && !text.endsWith(r'\|')) {
    text = text.substring(0, text.length - 1);
  }
  final cells = <String>[];
  final buf = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == r'\' && i + 1 < text.length && text[i + 1] == '|') {
      buf.write('|');
      i++;
    } else if (c == '|') {
      cells.add(buf.toString().trim());
      buf.clear();
    } else {
      buf.write(c);
    }
  }
  cells.add(buf.toString().trim());
  return cells;
}

final class _TableRange {
  const _TableRange({required this.rowStart, required this.rowEnd});

  /// 最初のデータ行（区切り行の次）。
  final int rowStart;

  /// 最後のデータ行の次。
  final int rowEnd;
}

bool _isTableLine(String line) => line.trim().startsWith('|');

bool _headerMatches(List<String> cells, List<String> header) {
  if (cells.length < header.length) return false;
  for (var i = 0; i < header.length; i++) {
    if (cells[i] != header[i]) return false;
  }
  return true;
}

_TableRange? _findTable(List<String> lines, List<String> header) {
  for (var i = 0; i + 1 < lines.length; i++) {
    if (!_isTableLine(lines[i])) continue;
    if (!_headerMatches(_splitTableRow(lines[i]), header)) continue;
    if (!RegExp(r'^\|[\s:\-|]+$').hasMatch(lines[i + 1].trim())) continue;
    var end = i + 2;
    while (end < lines.length && _isTableLine(lines[end])) {
      end++;
    }
    return _TableRange(rowStart: i + 2, rowEnd: end);
  }
  return null;
}

List<String> _linesOf(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');

final _designLink = RegExp(r'\[[^\]]*\]\(\./([^)]+)\)');

CodingScreenEntry? _parseScreenRow(List<String> cells) {
  if (cells.length < 2) return null;
  final id = codingNormalizeScreenId(cells[0]);
  if (id == null) return null;
  String? link;
  if (cells.length > 3) {
    link = _designLink.firstMatch(cells[3])?.group(1);
  }
  return CodingScreenEntry(
    id: id,
    name: cells[1],
    role: cells.length > 2 ? cells[2] : '',
    designFile: link,
  );
}

CodingScreenTransition? _parseTransitionRow(List<String> cells) {
  if (cells.length < 2) return null;
  final from = codingNormalizeScreenId(cells[0]);
  final to = codingNormalizeScreenId(cells[1]);
  if (from == null || to == null) return null;
  return CodingScreenTransition(
    from: from,
    to: to,
    condition: cells.length > 2 ? cells[2] : '',
  );
}

/// `画面一覧.md` を読む。空文書は壊れていない（画面0件）。
CodingScreenListParse codingParseScreenList(String? text) {
  if (text == null || text.trim().isEmpty) {
    return const CodingScreenListParse.empty();
  }
  final lines = _linesOf(text);
  final screenTable = _findTable(lines, _screenTableHeader);
  if (screenTable == null) {
    return const CodingScreenListParse(
      screens: [],
      transitions: [],
      broken: true,
    );
  }
  final screens = <CodingScreenEntry>[];
  for (var i = screenTable.rowStart; i < screenTable.rowEnd; i++) {
    final entry = _parseScreenRow(_splitTableRow(lines[i]));
    if (entry != null) screens.add(entry);
  }
  final transitions = <CodingScreenTransition>[];
  final transitionTable = _findTable(lines, _transitionTableHeader);
  if (transitionTable != null) {
    for (var i = transitionTable.rowStart; i < transitionTable.rowEnd; i++) {
      final t = _parseTransitionRow(_splitTableRow(lines[i]));
      if (t != null) transitions.add(t);
    }
  }
  return CodingScreenListParse(
    screens: List.unmodifiable(screens),
    transitions: List.unmodifiable(transitions),
    broken: false,
  );
}

final _designFileName = RegExp(r'^S(\d{2})_(.*)\.md$');

/// 画面設計フォルダのファイル名から、ID と画面名だけを拾う（一覧が壊れたとき）。
List<CodingScreenEntry> codingScreensFromFileNames(Iterable<String> names) {
  final out = <CodingScreenEntry>[];
  final seen = <String>{};
  for (final raw in names) {
    final name = codingScreenDesignNfc(raw.split('/').last);
    final match = _designFileName.firstMatch(name);
    if (match == null) continue;
    final number = int.parse(match.group(1)!);
    if (number < 1) continue;
    final id = _formatScreenId(number);
    if (!seen.add(id)) continue;
    out.add(
      CodingScreenEntry(
        id: id,
        name: (match.group(2) ?? '').replaceAll('_', ' ').trim(),
        designFile: name,
      ),
    );
  }
  out.sort((a, b) => a.id.compareTo(b.id));
  return out;
}

String _screenRow(CodingScreenEntry entry, String designFile) {
  final cells = [
    entry.id,
    codingEscapeScreenTableCell(entry.name),
    codingEscapeScreenTableCell(entry.role),
    '[$designFile](./$designFile)',
  ];
  return '| ${cells.join(' | ')} |';
}

String _transitionRow(CodingScreenTransition t) {
  return '| ${t.from} | ${t.to} | '
      '${codingEscapeScreenTableCell(t.condition)} |';
}

const _screenTableHead = [
  '| 画面ID | 画面名 | 役割 | 設計 |',
  '|--------|--------|------|------|',
];

const _transitionTableHead = ['| 元 | 先 | 条件 |', '|----|----|------|'];

/// `画面一覧.md` の更新結果。
final class CodingScreenListUpdate {
  const CodingScreenListUpdate({
    required this.text,
    required this.changes,
    required this.warnings,
    required this.rebuilt,
  });

  final String text;

  /// カードに出す反映内容。
  final List<String> changes;

  /// 一覧へ入れなかった遷移など。
  final List<String> warnings;

  /// 表を作り直した（新規作成を含む）。
  final bool rebuilt;
}

/// 応答の遷移を、一覧の規則（S16 設計 §6.2）で振り分けた結果。
final class _TransitionPlan {
  const _TransitionPlan({
    required this.outgoing,
    required this.incoming,
    required this.warnings,
  });

  /// 元が当該画面。既存の同じ元の行を置き換える。
  final List<CodingScreenTransition> outgoing;

  /// 先が当該画面で元が別。同じ（元,先）が無いときだけ足す。
  final List<CodingScreenTransition> incoming;
  final List<String> warnings;
}

_TransitionPlan _planTransitions({
  required String id,
  required Set<String> validIds,
  required List<CodingScreenTransition> transitions,
}) {
  final outgoing = <CodingScreenTransition>[];
  final incoming = <CodingScreenTransition>[];
  final warnings = <String>[];
  final seen = <String>{};
  for (final t in transitions) {
    if (!validIds.contains(t.from) || !validIds.contains(t.to)) {
      warnings.add('遷移 ${t.from}→${t.to} は画面一覧に無い画面を含むため、入れていません');
      continue;
    }
    if (t.from != id && t.to != id) {
      warnings.add('遷移 ${t.from}→${t.to} はこの画面が絡まないため、入れていません');
      continue;
    }
    if (!seen.add('${t.from}>${t.to}')) continue;
    if (t.from == id) {
      outgoing.add(t);
    } else {
      incoming.add(t);
    }
  }
  return _TransitionPlan(
    outgoing: outgoing,
    incoming: incoming,
    warnings: warnings,
  );
}

String _newListText(
  List<CodingScreenEntry> screens,
  List<CodingScreenTransition> transitions,
) {
  final buf = StringBuffer()
    ..writeln('# 画面一覧')
    ..writeln()
    ..writeln('## 画面')
    ..writeln();
  for (final line in _screenTableHead) {
    buf.writeln(line);
  }
  for (final screen in screens) {
    buf.writeln(
      _screenRow(
        screen,
        screen.designFile ?? codingScreenDesignFileName(screen.id, screen.name),
      ),
    );
  }
  buf
    ..writeln()
    ..writeln('## 画面遷移')
    ..writeln();
  for (final line in _transitionTableHead) {
    buf.writeln(line);
  }
  for (final t in transitions) {
    buf.writeln(_transitionRow(t));
  }
  return buf.toString();
}

/// 画面一覧に、この画面の反映を当てた新しい本文を作る。
///
/// - 一覧が無い、または [rebuild] のときは §5.2 の形で作り直す。
/// - 表以外の本文と、他の画面の行は触らない。
/// - 遷移は、元が当該画面の行を置き換える（応答に当該画面発の遷移があるときだけ）。
///   先が当該画面で元が別の行は、同じ（元,先）が無いときだけ足す。削除はしない。
/// - 有効な画面ID は、読み直した一覧にあるものと当該画面自身。
CodingScreenListUpdate codingUpdateScreenList({
  required String? currentText,
  required String id,
  required String name,
  required String role,
  required String designFile,
  required List<CodingScreenTransition> transitions,
  bool rebuild = false,
  List<CodingScreenEntry> fallbackScreens = const [],
}) {
  final parse = codingParseScreenList(currentText);
  final blank = currentText == null || currentText.trim().isEmpty;
  final changes = <String>[];

  if (blank || parse.broken) {
    final screens = <CodingScreenEntry>[
      for (final screen in fallbackScreens)
        if (screen.id != id) screen,
      CodingScreenEntry(id: id, name: name, role: role, designFile: designFile),
    ]..sort((a, b) => a.id.compareTo(b.id));
    final validIds = {for (final s in screens) s.id};
    final plan = _planTransitions(
      id: id,
      validIds: validIds,
      transitions: transitions,
    );
    final all = [...plan.outgoing, ...plan.incoming];
    changes.add(
      blank ? '画面一覧を新規作成し、$id $name を追加' : '画面一覧の表を作り直し、$id $name を追加',
    );
    for (final t in all) {
      changes.add('遷移を追加: $t');
    }
    return CodingScreenListUpdate(
      text: _newListText(screens, all),
      changes: changes,
      warnings: plan.warnings,
      rebuilt: true,
    );
  }

  final eol = currentText.contains('\r\n') ? '\r\n' : '\n';
  final lines = _linesOf(currentText);
  final validIds = {for (final s in parse.screens) s.id, id};
  final plan = _planTransitions(
    id: id,
    validIds: validIds,
    transitions: transitions,
  );

  final edits = <({int start, int end, List<String> lines})>[];

  // 画面の表
  final screenTable = _findTable(lines, _screenTableHeader)!;
  final existing = parse.screenById(id);
  final newRows = <String>[];
  var found = false;
  for (var i = screenTable.rowStart; i < screenTable.rowEnd; i++) {
    final entry = _parseScreenRow(_splitTableRow(lines[i]));
    if (entry != null && entry.id == id) {
      found = true;
      final updated = CodingScreenEntry(
        id: id,
        name: name,
        role: role.isEmpty ? entry.role : role,
        designFile: entry.designFile ?? designFile,
      );
      newRows.add(_screenRow(updated, updated.designFile!));
    } else {
      newRows.add(lines[i]);
    }
  }
  if (!found) {
    newRows.add(
      _screenRow(
        CodingScreenEntry(
          id: id,
          name: name,
          role: role,
          designFile: designFile,
        ),
        designFile,
      ),
    );
    changes.add('画面表に追加: $id $name');
  } else if (existing != null &&
      (existing.name != name || (role.isNotEmpty && existing.role != role))) {
    changes.add('画面表を更新: $id $name');
  } else {
    changes.add('画面表: $id は変更なし');
  }
  edits.add((
    start: screenTable.rowStart,
    end: screenTable.rowEnd,
    lines: newRows,
  ));

  // 遷移の表
  final replaceOutgoing = plan.outgoing.isNotEmpty;
  final transitionTable = _findTable(lines, _transitionTableHeader);
  final keptTransitions = <CodingScreenTransition>[];
  List<String> keptRows = const [];
  if (transitionTable != null) {
    final kept = <String>[];
    for (var i = transitionTable.rowStart; i < transitionTable.rowEnd; i++) {
      final t = _parseTransitionRow(_splitTableRow(lines[i]));
      if (t != null && replaceOutgoing && t.from == id) {
        changes.add('遷移を置き換え（削除）: $t');
        continue;
      }
      kept.add(lines[i]);
      if (t != null) keptTransitions.add(t);
    }
    keptRows = kept;
  }
  final addRows = <String>[];
  for (final t in plan.outgoing) {
    addRows.add(_transitionRow(t));
    changes.add('遷移を追加: $t');
  }
  for (final t in plan.incoming) {
    final exists = keptTransitions.any((k) => k.from == t.from && k.to == t.to);
    if (exists) continue;
    addRows.add(_transitionRow(t));
    changes.add('遷移を追加: $t');
  }
  var appendSection = <String>[];
  if (transitionTable != null) {
    if (addRows.isNotEmpty ||
        keptRows.length != transitionTable.rowEnd - transitionTable.rowStart) {
      edits.add((
        start: transitionTable.rowStart,
        end: transitionTable.rowEnd,
        lines: [...keptRows, ...addRows],
      ));
    }
  } else if (addRows.isNotEmpty) {
    appendSection = ['', '## 画面遷移', '', ..._transitionTableHead, ...addRows];
  }

  // 後ろの編集から当てる。
  edits.sort((a, b) => b.start.compareTo(a.start));
  final result = List<String>.from(lines);
  for (final edit in edits) {
    result.replaceRange(edit.start, edit.end, edit.lines);
  }
  if (appendSection.isNotEmpty) {
    while (result.isNotEmpty && result.last.trim().isEmpty) {
      result.removeLast();
    }
    result.addAll(appendSection);
    result.add('');
  }
  return CodingScreenListUpdate(
    text: result.join(eol),
    changes: changes,
    warnings: plan.warnings,
    rebuilt: false,
  );
}

// ---------------------------------------------------------------------------
// 新規か修正かの判定
// ---------------------------------------------------------------------------

enum CodingScreenResolutionKind {
  /// 新規。確認しない。
  createNew,

  /// 修正。確認しない（ID が明示の形で1つ）。
  modify,

  /// 確認A。ID または名前が1つだけ一致。
  confirm,

  /// 質問B。決められない。
  ask,
}

final class CodingScreenResolution {
  const CodingScreenResolution({
    required this.kind,
    this.screenId,
    this.candidateIds = const [],
    this.reason,
  });

  final CodingScreenResolutionKind kind;

  /// 修正対象。確認Aでは候補の ID。
  final String? screenId;

  /// 質問Bで出す候補（一致したもの）。空なら一覧すべて。
  final List<String> candidateIds;

  /// 質問Bに添える理由。
  final String? reason;
}

final _afterIdModify = RegExp(r'^[をの](?:修正|変更|更新|編集|直)');

/// ID が「明示の形」で書かれているか（S16 設計 §5.3）。
///
/// - 本文の先頭が ID で、直後が `:`／`：`／改行
/// - ID の直後に `を`／`の` と修正系の語
bool codingIsExplicitScreenId(String body, String id) {
  final half = codingScreenDesignHalfWidth(body);
  var lead = 0;
  while (lead < half.length && RegExp(r'\s').hasMatch(half[lead])) {
    lead++;
  }
  for (final match in codingFindScreenIds(body)) {
    if (match.id != id) continue;
    final after = half.substring(match.end);
    if (match.start == lead &&
        (after.startsWith(':') ||
            after.startsWith('：') ||
            RegExp(r'^[ \t]*(?:\r?\n|$)').hasMatch(after))) {
      return true;
    }
    if (_afterIdModify.hasMatch(after)) return true;
  }
  return false;
}

/// 送信前に、新規か修正かを決める。入力欄の本文だけを見る（添付は見ない）。
CodingScreenResolution codingResolveScreenTarget({
  required String body,
  required List<CodingScreenEntry> screens,
}) {
  if (screens.isEmpty) {
    return const CodingScreenResolution(
      kind: CodingScreenResolutionKind.createNew,
    );
  }
  final ids = codingExtractScreenIds(body);
  final listedIds = {for (final s in screens) s.id};
  final listed = [
    for (final id in ids)
      if (listedIds.contains(id)) id,
  ];
  final unknown = [
    for (final id in ids)
      if (!listedIds.contains(id)) id,
  ];
  final matchedNames = <String>[
    for (final screen in screens)
      if (screen.name.trim().isNotEmpty && body.contains(screen.name.trim()))
        screen.id,
  ];

  if (listed.isEmpty && unknown.isNotEmpty) {
    return CodingScreenResolution(
      kind: CodingScreenResolutionKind.ask,
      reason: '${unknown.join('、')} は画面一覧にありません',
    );
  }
  if (listed.length >= 2) {
    return CodingScreenResolution(
      kind: CodingScreenResolutionKind.ask,
      candidateIds: listed,
      reason: '画面ID が複数あります',
    );
  }
  if (listed.length == 1) {
    final id = listed.first;
    final others = [
      for (final n in matchedNames)
        if (n != id) n,
    ];
    if (others.isNotEmpty) {
      return CodingScreenResolution(
        kind: CodingScreenResolutionKind.ask,
        candidateIds: [id, ...others],
        reason: '画面ID と別の画面の名前が書かれています',
      );
    }
    if (codingIsExplicitScreenId(body, id)) {
      return CodingScreenResolution(
        kind: CodingScreenResolutionKind.modify,
        screenId: id,
      );
    }
    return CodingScreenResolution(
      kind: CodingScreenResolutionKind.confirm,
      screenId: id,
    );
  }
  if (matchedNames.length == 1) {
    return CodingScreenResolution(
      kind: CodingScreenResolutionKind.confirm,
      screenId: matchedNames.first,
    );
  }
  if (matchedNames.length >= 2) {
    return CodingScreenResolution(
      kind: CodingScreenResolutionKind.ask,
      candidateIds: matchedNames,
      reason: '画面名が複数一致しました',
    );
  }
  return const CodingScreenResolution(kind: CodingScreenResolutionKind.ask);
}

// ---------------------------------------------------------------------------
// モデルへ渡す前提
// ---------------------------------------------------------------------------

/// 添付ラベル（吹き出しとチップ）。
String codingScreenDesignLabel({
  required String id,
  String? name,
  required bool isNew,
}) {
  if (isNew) return '画面設計: $id 新規';
  final label = (name ?? '').trim();
  return label.isEmpty ? '画面設計: $id 修正' : '画面設計: $id $label 修正';
}

/// プロンプトの先頭側へ結合する前提ブロック。
String codingBuildScreenDesignContext({
  required String id,
  String? listText,
  String? targetFileName,
  String? targetBody,
}) {
  final buf = StringBuffer()
    ..writeln('【画面ID】')
    ..writeln(id);
  final list = listText?.trim() ?? '';
  if (list.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('【画面一覧】')
      ..writeln(list);
  }
  final body = targetBody?.trim() ?? '';
  if (body.isNotEmpty && targetFileName != null) {
    buf
      ..writeln()
      ..writeln('【修正対象の画面設計: $targetFileName】')
      ..writeln(body);
  }
  return buf.toString().trimRight();
}

// ---------------------------------------------------------------------------
// 応答の読み取り
// ---------------------------------------------------------------------------

final class CodingScreenFigure {
  const CodingScreenFigure({this.state, required this.text});

  /// 状態名。図が1枚で状態の指定が無いときは null。
  final String? state;
  final String text;
}

final class CodingScreenRegion {
  const CodingScreenRegion({required this.name, required this.detail});

  final String name;
  final String detail;

  String get line => detail.isEmpty ? name : '$name — $detail';
}

/// 応答から読んだ下絵。
final class CodingScreenDesignDraft {
  const CodingScreenDesignDraft({
    required this.id,
    required this.name,
    required this.role,
    required this.purpose,
    required this.figures,
    required this.regions,
    required this.transitions,
    required this.transitionsNone,
    required this.unresolved,
    required this.warnings,
    required this.headings,
    required this.hasFencedFigure,
  });

  /// 応答の `画面ID:` の値（そのまま。アプリが置き換える）。
  final String id;
  final String name;
  final String role;
  final String purpose;
  final List<CodingScreenFigure> figures;
  final List<CodingScreenRegion> regions;
  final List<CodingScreenTransition> transitions;
  final bool transitionsNone;
  final List<String> unresolved;
  final List<String> warnings;

  /// 見つかった見出し。
  final Set<String> headings;
  final bool hasFencedFigure;
}

final _headingPattern = RegExp(r'^(画面ID|画面|役割|目的|状態|領域|遷移|未確定)\s*[:：]\s*(.*)$');
final _regionLine = RegExp(r'^\d+\s*[.)、）．]\s*(.+)$');
final _bulletLine = RegExp(r'^[-*・•]\s*(.*)$');
final _regionSplit = RegExp(r'\s*[—―]\s*|\s+-\s+');
final _transitionLine = RegExp(
  r'^([Ss]\d{1,2})\s*(?:→|->|=>|⇒)\s*([Ss]\d{1,2})\s*(?:[:：]\s*(.*))?$',
);

({String kind, String value})? _headingOf(String line) {
  var text = line.replaceAll('**', '').trim();
  text = text.replaceFirst(RegExp(r'^#{1,6}\s*'), '');
  final match = _headingPattern.firstMatch(text);
  if (match == null) return null;
  return (kind: match.group(1)!, value: (match.group(2) ?? '').trim());
}

bool _isNone(String text) {
  final t = text.trim().replaceAll(RegExp(r'[。.]$'), '');
  return t == 'なし' || t == '（なし）' || t == '(なし)';
}

bool _startsWithBoxChar(String line) =>
    RegExp(r'^\s*[┌┐└┘├┤┬┴┼│─]').hasMatch(line);

String _trimBlankEdges(List<String> lines) {
  var start = 0;
  var end = lines.length;
  while (start < end && lines[start].trim().isEmpty) {
    start++;
  }
  while (end > start && lines[end - 1].trim().isEmpty) {
    end--;
  }
  return lines.sublist(start, end).join('\n');
}

/// 応答を読む。`画面ID:` の行が無ければ null。
CodingScreenDesignDraft? codingParseScreenDesignReply(String reply) {
  final lines = _linesOf(reply);
  var started = false;
  var inFence = false;
  var inPatch = false;
  var fenceBuf = <String>[];
  String? pendingState;
  String? section;
  final seen = <String>{};
  final headings = <String>{};
  final warnings = <String>[];
  final figures = <CodingScreenFigure>[];
  final regions = <CodingScreenRegion>[];
  final transitions = <CodingScreenTransition>[];
  final unresolved = <String>[];
  var transitionsNone = false;
  var id = '';
  var name = '';
  var role = '';
  var purpose = '';
  var fencedFigure = false;
  var firstIdLine = -1;

  void addFigure(String text) {
    if (figures.length >= codingScreenFigureMax) {
      warnings.add('図が$codingScreenFigureMax枚を超えたため、4枚目以降は入れていません');
      return;
    }
    figures.add(CodingScreenFigure(state: pendingState, text: text));
    pendingState = null;
  }

  void handleItem(String kind, String text) {
    switch (kind) {
      case '領域':
        final m = _regionLine.firstMatch(text);
        if (m == null) return;
        final body = m.group(1)!.trim();
        final split = _regionSplit.firstMatch(body);
        if (split == null) {
          regions.add(CodingScreenRegion(name: body, detail: ''));
        } else {
          regions.add(
            CodingScreenRegion(
              name: body.substring(0, split.start).trim(),
              detail: body.substring(split.end).trim(),
            ),
          );
        }
      case '遷移':
        final bullet = _bulletLine.firstMatch(text);
        final body = (bullet?.group(1) ?? text).trim();
        if (body.isEmpty) return;
        if (_isNone(body)) {
          transitionsNone = true;
          return;
        }
        final half = codingScreenDesignHalfWidth(body);
        final m = _transitionLine.firstMatch(half);
        if (m == null) {
          if (bullet != null) warnings.add('遷移の行を読めませんでした: $body');
          return;
        }
        final from = codingNormalizeScreenId(m.group(1)!);
        final to = codingNormalizeScreenId(m.group(2)!);
        if (from == null || to == null) {
          warnings.add('遷移の画面ID を読めませんでした: $body');
          return;
        }
        transitions.add(
          CodingScreenTransition(
            from: from,
            to: to,
            condition: (m.group(3) ?? '').trim(),
          ),
        );
      case '未確定':
        final bullet = _bulletLine.firstMatch(text);
        if (bullet == null) return;
        final body = bullet.group(1)!.trim();
        if (body.isEmpty || _isNone(body)) return;
        unresolved.add(body);
    }
  }

  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final trimmed = line.trim();
    if (inPatch) {
      if (trimmed.startsWith('*** End Patch')) inPatch = false;
      continue;
    }
    if (!inFence && trimmed.startsWith('*** Begin Patch')) {
      inPatch = true;
      continue;
    }
    if (trimmed.startsWith('```')) {
      if (!inFence) {
        inFence = true;
        fenceBuf = [];
      } else {
        inFence = false;
        if (started && fenceBuf.any((l) => l.contains('┌'))) {
          fencedFigure = true;
          addFigure(_trimBlankEdges(fenceBuf));
        }
      }
      continue;
    }
    if (inFence) {
      fenceBuf.add(line);
      continue;
    }
    final heading = _headingOf(line);
    if (heading != null) {
      final kind = heading.kind;
      if (kind == '画面ID') {
        if (!started) {
          started = true;
          firstIdLine = index;
          id = heading.value;
          seen.add(kind);
          headings.add(kind);
        }
        section = null;
        continue;
      }
      if (!started) continue;
      headings.add(kind);
      if (kind == '状態') {
        pendingState = heading.value.isEmpty ? null : heading.value;
        section = null;
        continue;
      }
      final duplicate = seen.contains(kind);
      seen.add(kind);
      switch (kind) {
        case '画面':
          if (!duplicate) name = heading.value;
          section = null;
        case '役割':
          if (!duplicate) role = heading.value;
          section = null;
        case '目的':
          if (!duplicate) purpose = heading.value;
          section = null;
        default:
          if (duplicate) {
            section = '';
          } else {
            section = kind;
            if (heading.value.isNotEmpty) {
              if (_isNone(heading.value)) {
                if (kind == '遷移') transitionsNone = true;
              } else if (kind == '遷移') {
                handleItem(
                  kind,
                  _bulletLine.hasMatch(heading.value)
                      ? heading.value
                      : '- ${heading.value}',
                );
              }
            }
          }
      }
      continue;
    }
    if (!started || trimmed.isEmpty || section == null || section.isEmpty) {
      continue;
    }
    handleItem(section, line.replaceAll('**', '').trim());
  }
  if (inFence && started && fenceBuf.any((l) => l.contains('┌'))) {
    fencedFigure = true;
    addFigure(_trimBlankEdges(fenceBuf));
  }
  if (!started) return null;

  if (figures.isEmpty) {
    // フェンスが無いとき: ┌ の行から、枠の文字で始まる連続行を図にする。
    var i = firstIdLine + 1;
    while (i < lines.length) {
      if (lines[i].contains('┌') && _startsWithBoxChar(lines[i])) {
        var end = i;
        while (end + 1 < lines.length && _startsWithBoxChar(lines[end + 1])) {
          end++;
        }
        if (lines.sublist(i, end + 1).any((l) => l.contains('└'))) {
          addFigure(_trimBlankEdges(lines.sublist(i, end + 1)));
        }
        i = end + 1;
      } else {
        i++;
      }
    }
  }
  return CodingScreenDesignDraft(
    id: id,
    name: name,
    role: role,
    purpose: purpose,
    figures: List.unmodifiable(figures),
    regions: List.unmodifiable(regions),
    transitions: List.unmodifiable(transitions),
    transitionsNone: transitionsNone,
    unresolved: List.unmodifiable(unresolved),
    warnings: List.unmodifiable(warnings),
    headings: headings,
    hasFencedFigure: fencedFigure,
  );
}

/// 完了の形を満たすか（S16 設計 §3.1）。ツール・Patch の有無は問わない。
///
/// [strict] のとき（1回目）は `目的:` と ``` で囲んだ図も求める。
/// 2回目は `画面ID:`・`画面:`・`領域:` と、`┌` が先の `┌` と `└` だけで採用する。
bool codingScreenDesignReplyIsComplete(String reply, {bool strict = true}) {
  final draft = codingParseScreenDesignReply(reply);
  if (draft == null) return false;
  if (!draft.headings.contains('画面') || !draft.headings.contains('領域')) {
    return false;
  }
  final open = reply.indexOf('┌');
  final close = reply.indexOf('└');
  if (open < 0 || close < 0 || close < open) return false;
  if (strict) {
    if (!draft.headings.contains('目的')) return false;
    if (!draft.hasFencedFigure) return false;
  }
  return true;
}

// ---------------------------------------------------------------------------
// 画面ファイル
// ---------------------------------------------------------------------------

/// 画面ファイルの本文（S16 設計 §6.3）。列は数え直さない。
String codingBuildScreenDesignFile({
  required String id,
  required String name,
  required String role,
  required CodingScreenDesignDraft draft,
}) {
  final buf = StringBuffer()
    ..writeln('# $id $name')
    ..writeln();
  if (role.isNotEmpty) buf.writeln('役割: $role');
  if (draft.purpose.isNotEmpty) buf.writeln('目的: ${draft.purpose}');
  if (role.isNotEmpty || draft.purpose.isNotEmpty) buf.writeln();
  buf
    ..writeln('## 下絵')
    ..writeln();
  for (final figure in draft.figures) {
    if (figure.state != null) buf.writeln('状態: ${figure.state}');
    buf
      ..writeln('```text')
      ..writeln(figure.text)
      ..writeln('```')
      ..writeln();
  }
  buf
    ..writeln('## 領域')
    ..writeln();
  var n = 1;
  for (final region in draft.regions) {
    buf.writeln('$n. ${region.line}');
    n++;
  }
  if (draft.regions.isEmpty) buf.writeln('なし');
  buf
    ..writeln()
    ..writeln('## 遷移')
    ..writeln();
  if (draft.transitions.isEmpty) {
    buf.writeln('- なし');
  } else {
    for (final t in draft.transitions) {
      buf.writeln('- $t');
    }
  }
  buf
    ..writeln()
    ..writeln('## 未確定')
    ..writeln();
  if (draft.unresolved.isEmpty) {
    buf.writeln('- なし');
  } else {
    for (final item in draft.unresolved) {
      buf.writeln('- $item');
    }
  }
  return buf.toString();
}

/// 「下絵をコピー」用。図だけを並べる。
String codingScreenDesignFiguresText(CodingScreenDesignDraft draft) {
  return [
    for (final figure in draft.figures)
      if (figure.state != null)
        '状態: ${figure.state}\n${figure.text}'
      else
        figure.text,
  ].join('\n\n');
}

/// チャットに出す本文。応答に混ざったツール呼び出しと Patch は除く（実行も適用もしないため）。
String codingScreenDesignDisplayText(String reply) {
  var text = reply.replaceAll(RegExp(r'```tool[\s\S]*?(?:```|$)'), '');
  text = text.replaceAll(
    RegExp(r'\*\*\* Begin Patch[\s\S]*?(?:\*\*\* End Patch|$)'),
    '',
  );
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  return text.isEmpty ? reply.trim() : text;
}

/// 添付ラベルから、画面ID・画面名・新規かを戻す（再実行用）。
({String id, String? name, bool isNew})? codingParseScreenDesignLabel(
  String label,
) {
  final match = RegExp(
    r'^画面設計:\s*(S\d{2})(?:\s+(.*?))?\s+(新規|修正)$',
  ).firstMatch(label.trim());
  if (match == null) {
    final bare = RegExp(
      r'^画面設計:\s*(S\d{2})\s+(新規|修正)$',
    ).firstMatch(label.trim());
    if (bare == null) return null;
    return (id: bare.group(1)!, name: null, isNew: bare.group(2) == '新規');
  }
  final name = (match.group(2) ?? '').trim();
  return (
    id: match.group(1)!,
    name: name.isEmpty ? null : name,
    isNew: match.group(3) == '新規',
  );
}
