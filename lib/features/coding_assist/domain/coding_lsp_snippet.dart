/// LSP スニペット（`insertText` で `insertTextFormat == 2`）を、
/// 挿入する本文と、挿入後にキャレットを置く位置に分解する。
class CodingLspSnippet {
  const CodingLspSnippet({required this.text, required this.cursorOffset});

  /// プレースホルダを展開した本文。
  final String text;

  /// 挿入後のキャレット位置（[text] 内のオフセット）。
  final int cursorOffset;
}

abstract final class CodingLspSnippetParser {
  /// 文字列にスニペットのタブストップ（`$1`・`${1:…}` など）が含まれるか。
  /// `$foo` のような識別子は見ない（通常の Dart 本文と区別するため）。
  static bool hasTabStop(String raw) {
    for (var i = 0; i < raw.length; i++) {
      if (raw[i] != r'$') continue;
      if (i + 1 < raw.length && _isDigit(raw[i + 1])) return true;
      if (i + 2 < raw.length && raw[i + 1] == '{' && _isDigit(raw[i + 2])) {
        return true;
      }
    }
    return false;
  }

  static bool _isDigit(String ch) =>
      ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39;

  /// re_editor で確定したあとに置けるキャレット位置（[word] 内のオフセット）。
  ///
  /// re_editor は確定後のキャレットを「元の行」に置く。複数行の [word] で
  /// 2 行目以降を指すと行長を超え、IME 送信時にアサーションで落ちる。
  /// そのため 1 行目の末尾までに丸める。単一行で [cursor] が無ければ `null`（既定の語末）。
  static int? editorSafeCursor(String word, int? cursor) {
    final firstBreak = word.indexOf('\n');
    if (firstBreak < 0) {
      return cursor?.clamp(0, word.length);
    }
    if (cursor == null || cursor > firstBreak) return firstBreak;
    return cursor < 0 ? 0 : cursor;
  }

  /// キャレットは `$0`（最終位置）を優先する。無ければ最小の `$n`（n ≥ 1）、
  /// それも無ければ本文の末尾。
  static CodingLspSnippet parse(String raw) {
    final parser = _SnippetParser(raw);
    parser.parseText(inBrace: false);
    final text = parser.out.toString();
    final tabs = parser.tabStops;
    int cursor;
    if (tabs.containsKey(0)) {
      cursor = tabs[0]!;
    } else {
      final positive = tabs.keys.where((n) => n > 0).toList()..sort();
      cursor = positive.isEmpty ? text.length : tabs[positive.first]!;
    }
    return CodingLspSnippet(text: text, cursorOffset: cursor.clamp(0, text.length));
  }
}

class _SnippetParser {
  _SnippetParser(this.src);

  final String src;
  final StringBuffer out = StringBuffer();

  /// タブストップ番号 → 出力内の位置（同じ番号は最初の出現を使う）。
  final Map<int, int> tabStops = {};

  int _pos = 0;

  /// [inBrace] が true のとき、未対応の `}` で止まる（`}` は消費しない）。
  void parseText({required bool inBrace}) {
    while (_pos < src.length) {
      final c = src[_pos];
      if (inBrace && c == '}') return;
      if (c == r'\' && _pos + 1 < src.length) {
        out.write(src[_pos + 1]);
        _pos += 2;
        continue;
      }
      if (c == r'$') {
        _parseDollar();
        continue;
      }
      out.write(c);
      _pos++;
    }
  }

  void _parseDollar() {
    // src[_pos] == '$'
    final next = _pos + 1 < src.length ? src[_pos + 1] : '';
    if (next == '{') {
      _pos += 2;
      final digits = _readDigits();
      if (digits != null) {
        _parsePlaceholderBody(tabStop: digits);
        return;
      }
      final name = _readIdentifier();
      if (name != null) {
        // ${VAR} / ${VAR:default}（変数は展開しない）
        if (_peek() == ':') {
          _pos++;
          parseText(inBrace: true);
        }
        _consumeClosingBrace();
        return;
      }
      // 想定外の形。そのまま 1 文字ずつ扱う。
      out.write(r'${');
      return;
    }
    if (_isDigit(next)) {
      _pos += 1;
      final digits = _readDigits()!;
      _recordTabStop(digits);
      return;
    }
    if (_isIdentStart(next)) {
      // $TM_FILENAME 等の変数。展開せず空にする。
      _pos += 1;
      _readIdentifier();
      return;
    }
    out.write(r'$');
    _pos += 1;
  }

  /// `${n` の後ろ。`}` / `:default}` / `|a,b|}` のいずれか。
  void _parsePlaceholderBody({required int tabStop}) {
    final c = _peek();
    if (c == '}') {
      _recordTabStop(tabStop);
      _pos++;
      return;
    }
    if (c == ':') {
      _pos++;
      _recordTabStop(tabStop);
      parseText(inBrace: true);
      _consumeClosingBrace();
      return;
    }
    if (c == '|') {
      // 選択肢は先頭を採用する。
      _pos++;
      _recordTabStop(tabStop);
      final end = src.indexOf('|', _pos);
      final stop = end < 0 ? src.length : end;
      final options = src.substring(_pos, stop).split(',');
      out.write(options.first);
      _pos = end < 0 ? src.length : end + 1;
      _consumeClosingBrace();
      return;
    }
    // 不明な形。閉じ括弧まで読み飛ばす。
    _recordTabStop(tabStop);
    _consumeClosingBrace();
  }

  void _recordTabStop(int n) {
    tabStops.putIfAbsent(n, () => out.length);
  }

  void _consumeClosingBrace() {
    if (_peek() == '}') _pos++;
  }

  String _peek() => _pos < src.length ? src[_pos] : '';

  int? _readDigits() {
    final start = _pos;
    while (_pos < src.length && _isDigit(src[_pos])) {
      _pos++;
    }
    if (_pos == start) return null;
    return int.parse(src.substring(start, _pos));
  }

  String? _readIdentifier() {
    if (_pos >= src.length || !_isIdentStart(src[_pos])) return null;
    final start = _pos;
    while (_pos < src.length && _isIdentChar(src[_pos])) {
      _pos++;
    }
    return src.substring(start, _pos);
  }

  static bool _isDigit(String ch) =>
      ch.isNotEmpty && ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39;

  static bool _isIdentStart(String ch) {
    if (ch.isEmpty) return false;
    final c = ch.codeUnitAt(0);
    return (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F;
  }

  static bool _isIdentChar(String ch) => _isIdentStart(ch) || _isDigit(ch);
}
