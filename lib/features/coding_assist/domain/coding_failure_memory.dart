/// 履歴ノートに並べるエラーの件数（13 K12）。
const codingFailureHistoryErrors = 5;

/// 履歴ノートの1行の最大文字数。
const codingFailureHistoryLineChars = 160;

final RegExp _analyzeError = RegExp(r'^\s*error\s+[•·-]\s+(.+)$');
final RegExp _bullet = RegExp(r'\s+[•·]\s+');
final RegExp _dash = RegExp(r'\s+-\s+');
final RegExp _location = RegExp(r'^(.+?):\d+(?::\d+)?$');
final RegExp _lineColumn = RegExp(r':\d+:\d+\b|(?<=\.\w{1,6}):\d+\b');
final RegExp _testClock = RegExp(
  r'^\d+:\d+\s+(?:\+\d+)?(?:\s*~\d+)?(?:\s*-\d+)?:\s*',
);
final RegExp _duration = RegExp(
  r'\(ran in [^)]*\)|\b\d+(?:\.\d+)?\s*(?:ms|s)\b',
  caseSensitive: false,
);
final RegExp _absolutePrefix = RegExp(
  r'(?:file://)?(?:/[^\s/:]+)+/(?=(?:lib|test|bin|web|tool|integration_test|example|packages)/)',
);
final RegExp _whitespace = RegExp(r'\s+');

/// エラー1行を、行番号・時刻・所要時間・絶対パスに左右されない形にする。
///
/// 修正で行がずれても同じエラーとして比べるために使う。
/// 失敗駆動の検索（12 A2）で検索語を作るときも、この形を元にする。
String codingNormalizeErrorLine(String line) {
  var text = line.trim();
  text = text.replaceFirst(_testClock, '');
  text = text.replaceAll(_absolutePrefix, '');
  text = text.replaceAll(_lineColumn, '');
  text = text.replaceAll(_duration, '');
  return text.replaceAll(_whitespace, ' ').trim();
}

/// 検証ログ [log] から、エラーごとの識別子を出現順に重複なく返す。
///
/// - `flutter analyze` の `error • 文言 • path:行:列 • コード` → `コード@path: 文言`
/// - `flutter test` の `[E]` 行 → 時刻と件数を除いたテスト名
/// - コンパイルエラー `path:行:列: Error: 文言` → 行と列を除いた形
List<String> codingVerifyErrorFingerprints(String log) {
  final out = <String>[];
  final seen = <String>{};
  void add(String fingerprint) {
    final text = fingerprint.trim();
    if (text.isEmpty) return;
    if (seen.add(text)) out.add(text);
  }

  for (final raw in log.replaceAll('\r', '\n').split('\n')) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) continue;
    final analyze = _analyzeError.firstMatch(line);
    if (analyze != null) {
      final rest = analyze.group(1)!;
      final parts = rest
          .split(_bullet.hasMatch(rest) ? _bullet : _dash)
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toList();
      final at = parts.indexWhere(_location.hasMatch);
      if (at >= 1) {
        final path = _location.firstMatch(parts[at])!.group(1)!;
        final message = parts.sublist(0, at).join(' ');
        final code = at + 1 < parts.length ? parts[at + 1] : '';
        add(
          '${code.isEmpty ? 'error' : code}@'
          '${codingNormalizeErrorLine(path)}: $message',
        );
      } else {
        add(codingNormalizeErrorLine(rest));
      }
      continue;
    }
    if (line.contains('[E]') || line.contains('Error:')) {
      add(codingNormalizeErrorLine(line));
    }
  }
  return out;
}

/// 検証が失敗した1回分。
final class CodingVerifyFailure {
  const CodingVerifyFailure({
    required this.commandLabel,
    required this.errors,
    required this.changedPaths,
  });

  final String commandLabel;

  /// [codingVerifyErrorFingerprints] の結果。
  final List<String> errors;

  /// この失敗の前に、直前の失敗以降でアプリが書いたファイル。
  final List<String> changedPaths;
}

/// 人の送信から次の送信までに起きた失敗の記憶。
///
/// 同じ失敗をもう一度起こす操作（同じ Patch の再適用、同じ直し方の再試行、
/// 2つの回答の行き来）をアプリ側で見つけるために使う。副作用は持たない。
final class CodingFailureMemory {
  final Set<String> _applyFailures = <String>{};
  final List<CodingVerifyFailure> _verifyFailures = <CodingVerifyFailure>[];
  final Set<String> _answers = <String>{};
  final Set<String> _commands = <String>{};

  List<CodingVerifyFailure> get verifyFailures =>
      List.unmodifiable(_verifyFailures);

  void clear() {
    _applyFailures.clear();
    _verifyFailures.clear();
    _answers.clear();
    _commands.clear();
  }

  /// 「この Patch を、この内容のファイルへ」の同一性。
  ///
  /// [proposalBody] は Patch の -/+ 行。[baseContent] は適用を試した本文。
  /// どちらかが変われば別の試行として扱う。
  static String applyKey({
    required String path,
    required String proposalBody,
    required String baseContent,
  }) {
    final rel = path.replaceAll('\\', '/').trim();
    final proposal = proposalBody.replaceAll('\r\n', '\n').trim();
    final base = baseContent.replaceAll('\r\n', '\n');
    return '$rel|${proposal.length}:${proposal.hashCode}'
        '|${base.length}:${base.hashCode}';
  }

  /// 同じ Patch を同じ内容のファイルへ適用して、既に失敗している。
  bool applyFailedBefore(String key) => _applyFailures.contains(key);

  void noteApplyFailure(String key) => _applyFailures.add(key);

  /// 同じ回答（[CodingAutoExecution.signature]）が、この周期で既に出ている。
  bool sawAnswer(String signature) => _answers.contains(signature);

  void rememberAnswer(String signature) {
    if (signature.isNotEmpty) _answers.add(signature);
  }

  /// 同じ失敗ログが、この周期で既に出ている。
  bool sawCommand(String signature) => _commands.contains(signature);

  void rememberCommand(String signature) {
    if (signature.isNotEmpty) _commands.add(signature);
  }

  /// 検証の失敗を記録する。[verifyHistoryNote] を作ったあとに呼ぶ。
  void noteVerifyFailure({
    required String commandLabel,
    required String log,
    Iterable<String> changedPaths = const [],
  }) {
    _verifyFailures.add(
      CodingVerifyFailure(
        commandLabel: commandLabel,
        errors: codingVerifyErrorFingerprints(log),
        changedPaths: List.unmodifiable(changedPaths),
      ),
    );
  }

  /// 2回目以降の修正依頼に添える、これまでの修正と結果。初回は空文字。
  ///
  /// [log] は今回の失敗ログ、[changedPaths] は前回の失敗以降に書いたファイル。
  /// 自動実行の作業記憶は前の修正ターンを残さないので、前回何を直して
  /// 何が直らなかったかは、ここで毎回渡す。
  String verifyHistoryNote({
    required String commandLabel,
    required String log,
    Iterable<String> changedPaths = const [],
  }) {
    if (_verifyFailures.isEmpty) return '';
    final previous = _verifyFailures.last;
    final current = codingVerifyErrorFingerprints(log);
    final before = previous.errors.toSet();
    final persisted = [
      for (final error in current)
        if (before.contains(error)) error,
    ];
    final added = [
      for (final error in current)
        if (!before.contains(error)) error,
    ];
    final changed = changedPaths.toList();

    final buf = StringBuffer()..writeln('【これまでの自動修正】');
    for (var i = 0; i < _verifyFailures.length; i++) {
      final failure = _verifyFailures[i];
      final count = failure.errors.isEmpty
          ? '失敗'
          : 'エラー ${failure.errors.length}件';
      buf.writeln('- ${i + 1}回目の検証（${failure.commandLabel}）: $count');
    }
    buf.writeln(
      '- 前回の修正で書いたファイル: '
      '${changed.isEmpty ? '（なし）' : changed.join(', ')}',
    );

    if (persisted.isNotEmpty) {
      buf
        ..writeln('【前回の修正でも直っていないエラー】')
        ..writeln(_lines(persisted))
        ..writeln('前回の直し方では直らなかった。前回と同じ Patch を出さない。原因を見直し、別の直し方にする。');
    } else if (current.isNotEmpty && previous.errors.isNotEmpty) {
      buf.writeln(
        '前回（${previous.commandLabel}）のエラーは消えた。'
        '前回までの修正を取り消さず、下のエラーだけを直す。',
      );
    }
    if (added.isNotEmpty && persisted.isNotEmpty) {
      buf
        ..writeln('【前回の修正のあとに出たエラー】')
        ..writeln(_lines(added));
      if (previous.commandLabel == commandLabel) {
        buf.writeln('前回の修正が原因の可能性がある。書いたファイルを見直す。');
      }
    }
    return buf.toString().trimRight();
  }

  static String _lines(List<String> errors) {
    final shown = errors.take(codingFailureHistoryErrors).map((error) {
      final text = error.length <= codingFailureHistoryLineChars
          ? error
          : '${error.substring(0, codingFailureHistoryLineChars)}…';
      return '- $text';
    });
    final rest = errors.length - codingFailureHistoryErrors;
    return [...shown, if (rest > 0) '- （ほか $rest 件）'].join('\n');
  }
}
