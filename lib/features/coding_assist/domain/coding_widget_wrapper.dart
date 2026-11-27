/// ラップ先 Widget の定義（⌘. / Ctrl+. のドロップリスト用）。
class CodingWidgetWrapSpec {
  const CodingWidgetWrapSpec({
    required this.name,
    this.args = const [],
    this.multi = false,
    this.childParam,
  });

  /// 挿入するクラス名（表示名も兼ねる）。
  final String name;

  /// 子の前に置く追加引数（末尾カンマは付けない）。
  final List<String> args;

  /// `true` なら `children: [ … ]`、`false` なら `child: …`。
  final bool multi;

  /// 子を渡す名前付き引数。省略時は [multi] に応じて `child`／`children`。
  final String? childParam;

  String get resolvedChildParam => childParam ?? (multi ? 'children' : 'child');
}

/// 範囲（半開区間 `[start, end)`）。
typedef CodingTextRange = ({int start, int end});

/// 選択範囲またはキャレット位置の Widget を、別の Widget で包む。
///
/// 開き側（`Center(` + 引数 + `child: `）と閉じ側（`,` + `)`）の両方を必ず付ける。
abstract final class CodingWidgetWrapper {
  static const List<CodingWidgetWrapSpec> specs = [
    // 汎用。挿入後に `Widget` を任意のクラス名へ書き換える前提。
    CodingWidgetWrapSpec(name: 'Widget'),
    CodingWidgetWrapSpec(name: 'Center'),
    CodingWidgetWrapSpec(
      name: 'Padding',
      args: ['padding: const EdgeInsets.all(8)'],
    ),
    CodingWidgetWrapSpec(name: 'Container'),
    CodingWidgetWrapSpec(name: 'SizedBox', args: ['width: 100', 'height: 100']),
    CodingWidgetWrapSpec(name: 'Expanded'),
    CodingWidgetWrapSpec(name: 'Flexible'),
    CodingWidgetWrapSpec(
      name: 'Align',
      args: ['alignment: Alignment.center'],
    ),
    CodingWidgetWrapSpec(name: 'Column', multi: true),
    CodingWidgetWrapSpec(name: 'Row', multi: true),
    CodingWidgetWrapSpec(name: 'Stack', multi: true),
    CodingWidgetWrapSpec(name: 'Wrap', multi: true),
    CodingWidgetWrapSpec(name: 'SingleChildScrollView'),
    CodingWidgetWrapSpec(name: 'SafeArea'),
    CodingWidgetWrapSpec(name: 'Card'),
    CodingWidgetWrapSpec(
      name: 'GestureDetector',
      args: ['onTap: () {}'],
    ),
    CodingWidgetWrapSpec(name: 'InkWell', args: ['onTap: () {}']),
    CodingWidgetWrapSpec(
      name: 'ClipRRect',
      args: ['borderRadius: BorderRadius.circular(8)'],
    ),
    CodingWidgetWrapSpec(
      name: 'ConstrainedBox',
      args: ['constraints: const BoxConstraints(maxWidth: 400)'],
    ),
    CodingWidgetWrapSpec(
      name: 'DecoratedBox',
      args: ['decoration: const BoxDecoration()'],
    ),
    CodingWidgetWrapSpec(name: 'Opacity', args: ['opacity: 1.0']),
    CodingWidgetWrapSpec(
      name: 'Visibility',
      args: ['visible: true'],
    ),
    CodingWidgetWrapSpec(
      name: 'Positioned',
      args: ['top: 0', 'left: 0'],
    ),
    CodingWidgetWrapSpec(name: 'AspectRatio', args: ['aspectRatio: 1']),
    CodingWidgetWrapSpec(name: 'FittedBox'),
    CodingWidgetWrapSpec(name: 'IgnorePointer'),
    CodingWidgetWrapSpec(name: 'RepaintBoundary'),
    CodingWidgetWrapSpec(name: 'Hero', args: ["tag: 'tag'"]),
    CodingWidgetWrapSpec(name: 'Tooltip', args: ["message: ''"]),
  ];

  /// 選択の前後の空白と、末尾のカンマを範囲から外す（外側に残す）。
  /// 中身が空になったら `null`。
  static CodingTextRange? trimSelection(String text, int start, int end) {
    var s = start.clamp(0, text.length);
    var e = end.clamp(0, text.length);
    if (e < s) {
      final t = s;
      s = e;
      e = t;
    }
    while (s < e && _isWs(text.codeUnitAt(s))) {
      s++;
    }
    while (e > s && _isWs(text.codeUnitAt(e - 1))) {
      e--;
    }
    if (e > s && text.codeUnitAt(e - 1) == 0x2C /* , */) {
      e--;
      while (e > s && _isWs(text.codeUnitAt(e - 1))) {
        e--;
      }
    }
    if (e <= s) return null;
    return (start: s, end: e);
  }

  /// [caret] を含む最も内側の Widget 呼び出し `Name(...)` の範囲。
  /// 直前の `const`／`new` も範囲に含める。見つからなければ `null`。
  static CodingTextRange? findWidgetAt(String text, int caret) {
    CodingTextRange? best;
    for (final r in _widgetRanges(text)) {
      if (r.start > caret || caret > r.end) continue;
      if (best == null || (r.end - r.start) < (best.end - best.start)) {
        best = r;
      }
    }
    return best;
  }

  /// [offset] がある行の先頭空白。
  static String lineIndentAt(String text, int offset) {
    final at = offset.clamp(0, text.length);
    final lineStart = at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1;
    var i = lineStart;
    while (i < text.length && (text[i] == ' ' || text[i] == '\t')) {
      i++;
    }
    return text.substring(lineStart, i);
  }

  /// [source]（ラップ対象の文字列）を [spec] で包んだ文字列。
  ///
  /// [baseIndent] は対象の開始行の先頭空白、[unit] は 1 段分のインデント。
  /// 先頭行は呼び出し側が置換位置に置くのでインデントなし。
  static String wrap({
    required String source,
    required CodingWidgetWrapSpec spec,
    required String baseIndent,
    required String unit,
  }) {
    final inner = baseIndent + unit;
    final shift = spec.multi ? unit + unit : unit;
    final srcLines = source.replaceAll('\r\n', '\n').split('\n');
    final shifted = StringBuffer(srcLines.first);
    for (var i = 1; i < srcLines.length; i++) {
      final line = srcLines[i];
      shifted
        ..write('\n')
        ..write(line.trim().isEmpty ? line : shift + line);
    }

    final b = StringBuffer()..write('${spec.name}(\n');
    for (final arg in spec.args) {
      b.write('$inner$arg,\n');
    }
    if (spec.multi) {
      b
        ..write('$inner${spec.resolvedChildParam}: [\n')
        ..write('$inner$unit$shifted,\n')
        ..write('$inner],\n');
    } else {
      b.write('$inner${spec.resolvedChildParam}: $shifted,\n');
    }
    b.write('$baseIndent)');
    return b.toString();
  }

  // ---- 走査 -------------------------------------------------------------

  static const Set<String> _valueNames = {
    'EdgeInsets',
    'EdgeInsetsDirectional',
    'BorderRadius',
    'Radius',
    'Color',
    'Colors',
    'Border',
    'BorderSide',
    'BoxShadow',
    'Duration',
    'Offset',
    'Size',
    'Rect',
    'Alignment',
    'AlignmentDirectional',
    'Curves',
    'FontWeight',
    'Matrix4',
    'DateTime',
    'Uri',
    'RegExp',
    'Locale',
    'List',
    'Map',
    'Set',
    'Future',
    'Stream',
    'IconData',
    'Key',
  };

  static const List<String> _valueSuffixes = [
    'Style',
    'Decoration',
    'Controller',
    'Data',
    'Border',
    'Key',
    'Exception',
    'Error',
    'Gradient',
    'Shadow',
    'Notifier',
    'Delegate',
    'Formatter',
    'Constraints',
    'Scheme',
    'Radius',
    'Insets',
    'Curve',
    'Animation',
    'Tween',
    'Route',
  ];

  static const Set<String> _nonWidgetMethods = {
    'of',
    'maybeOf',
    'parse',
    'tryParse',
    'now',
    'from',
    'fromJson',
  };

  static bool _isWs(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

  static bool _isIdent(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      c == 0x5F ||
      c == 0x24;

  /// 先頭（`_` を除く）が英大文字か。
  static bool _isUpperName(String name) {
    var i = 0;
    while (i < name.length && name.codeUnitAt(i) == 0x5F) {
      i++;
    }
    if (i >= name.length) return false;
    final c = name.codeUnitAt(i);
    return c >= 0x41 && c <= 0x5A;
  }

  static bool _isValueType(String className, String? method) {
    if (_valueNames.contains(className)) return true;
    if (method != null) {
      if (_valueNames.contains('$className.$method')) return true;
      if (_nonWidgetMethods.contains(method)) return true;
      if (method.endsWith('From')) return true; // styleFrom など
    }
    for (final s in _valueSuffixes) {
      if (className.length > s.length && className.endsWith(s)) return true;
    }
    return false;
  }

  static List<CodingTextRange> _widgetRanges(String text) {
    final out = <CodingTextRange>[];
    // 開き括弧ごとの Widget 開始位置（Widget でなければ -1）。
    final stack = <int>[];
    var i = 0;
    while (i < text.length) {
      final c = text[i];
      if (c == '/' && i + 1 < text.length) {
        final n = text[i + 1];
        if (n == '/') {
          final nl = text.indexOf('\n', i);
          i = nl < 0 ? text.length : nl;
          continue;
        }
        if (n == '*') {
          final close = text.indexOf('*/', i + 2);
          i = close < 0 ? text.length : close + 2;
          continue;
        }
      }
      if (c == "'" || c == '"') {
        i = _skipString(text, i);
        continue;
      }
      if (c == '(') {
        stack.add(_widgetStartBefore(text, i));
      } else if (c == ')') {
        if (stack.isNotEmpty) {
          final start = stack.removeLast();
          if (start >= 0) out.add((start: start, end: i + 1));
        }
      }
      i++;
    }
    return out;
  }

  /// `(` の直前が Widget 名なら、その開始位置（`const`／`new` 込み）。なければ -1。
  static int _widgetStartBefore(String t, int openIdx) {
    var j = openIdx - 1;
    while (j >= 0 && _isWs(t.codeUnitAt(j))) {
      j--;
    }
    // ジェネリクス `Foo<T>(` を飛ばす（`=>` は除く）。
    if (j >= 0 && t[j] == '>' && !(j > 0 && t[j - 1] == '=')) {
      var depth = 0;
      var k = j;
      while (k >= 0) {
        final ch = t[k];
        if (ch == '>') depth++;
        if (ch == '<') {
          depth--;
          if (depth == 0) break;
        }
        if (ch == ';' || ch == '{' || ch == '}') return -1;
        k--;
      }
      if (k < 0) return -1;
      j = k - 1;
    }
    final idEnd = j + 1;
    while (j >= 0 && _isIdent(t.codeUnitAt(j))) {
      j--;
    }
    final idStart = j + 1;
    if (idStart == idEnd) return -1;
    final last = t.substring(idStart, idEnd);

    var start = idStart;
    String className = last;
    String? method;
    if (j >= 0 && t[j] == '.') {
      var m = j - 1;
      while (m >= 0 && _isIdent(t.codeUnitAt(m))) {
        m--;
      }
      if (m + 1 >= j) return -1; // `..add(` や `.foo(` はメソッド呼び出し
      final first = t.substring(m + 1, j);
      // `a.b.C(` のような連鎖の途中は扱わない。
      if (m >= 0 && t[m] == '.') return -1;
      start = m + 1;
      if (_isUpperName(first)) {
        className = first;
        method = last;
      } else if (_isUpperName(last)) {
        // import プレフィックス: `m.Text(`
        className = last;
      } else {
        return -1;
      }
    } else if (!_isUpperName(last)) {
      return -1;
    }

    if (_isValueType(className, method)) return -1;

    // 直前の const / new を含める。
    var p = start - 1;
    while (p >= 0 && _isWs(t.codeUnitAt(p))) {
      p--;
    }
    for (final kw in const ['const', 'new']) {
      final from = p - kw.length + 1;
      if (from >= 0 &&
          t.substring(from, p + 1) == kw &&
          (from == 0 || !_isIdent(t.codeUnitAt(from - 1)))) {
        start = from;
        break;
      }
    }
    return start;
  }

  /// 文字列リテラル終端の次のインデックス（`$` 補間内の入れ子も考慮）。
  static int _skipString(String t, int i) {
    final q = t[i];
    final raw =
        i > 0 && t[i - 1] == 'r' && (i < 2 || !_isIdent(t.codeUnitAt(i - 2)));
    final triple = i + 2 < t.length && t[i + 1] == q && t[i + 2] == q;
    var j = i + (triple ? 3 : 1);
    while (j < t.length) {
      final c = t[j];
      if (!raw && c == r'\') {
        j += 2;
        continue;
      }
      if (!raw && c == r'$' && j + 1 < t.length && t[j + 1] == '{') {
        j = _skipInterpolation(t, j + 2);
        continue;
      }
      if (triple) {
        if (c == q && t.startsWith(q * 3, j)) return j + 3;
      } else {
        if (c == q) return j + 1;
        if (c == '\n') return j;
      }
      j++;
    }
    return t.length;
  }

  static int _skipInterpolation(String t, int from) {
    var depth = 1;
    var j = from;
    while (j < t.length) {
      final c = t[j];
      if (c == "'" || c == '"') {
        j = _skipString(t, j);
        continue;
      }
      if (c == '{') depth++;
      if (c == '}') {
        depth--;
        if (depth == 0) return j + 1;
      }
      j++;
    }
    return t.length;
  }
}
