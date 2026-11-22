/// 1回の生成の中で、同じ段落が繰り返されたときの扱い。
///
/// ターンが終わってから比べる同一実行検知では、この繰り返しは止まらない。
const codingGenerationRepeatMinChars = 40;

/// この回数に達したら生成を切る。
const codingGenerationRepeatTimes = 3;

/// 破棄した応答の代わりに履歴へ残す短い文。Patch も `不足:` も含まない。
const codingGenerationRepeatDiscarded = '（同じ内容の繰り返しが続いたため、この応答は破棄しました）';

/// [reply] が、繰り返しで破棄したあとの定型文か。
bool codingReplyWasRepeatDiscard(String reply) =>
    reply.trim() == codingGenerationRepeatDiscarded;

/// 空白を畳んだ 40 字以上の段落、または「。」で区切った文が [times] 回あるか。
bool codingGenerationRepeats(
  String text, {
  int minChars = codingGenerationRepeatMinChars,
  int times = codingGenerationRepeatTimes,
}) {
  if (minChars < 1 || times < 2) return false;
  if (text.length < minChars * times) return false;
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final counts = <String, int>{};
  void add(String raw) {
    final key = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (key.length < minChars) return;
    final next = (counts[key] ?? 0) + 1;
    counts[key] = next;
  }

  for (final paragraph in normalized.split(RegExp(r'\n\s*\n'))) {
    add(paragraph);
  }
  for (final sentence in normalized.split('。')) {
    add(sentence);
  }
  for (final count in counts.values) {
    if (count >= times) return true;
  }
  return false;
}

/// [codingGenerationRepeats] が真になる段落（または文）の、2回目が始まる位置。
///
/// ここより前は繰り返しを含まない。繰り返しが無ければ null。
/// 複数の段落が該当するときは、いちばん手前の位置を返す。
int? codingGenerationRepeatOffset(
  String text, {
  int minChars = codingGenerationRepeatMinChars,
  int times = codingGenerationRepeatTimes,
}) {
  if (minChars < 1 || times < 2) return null;
  if (text.length < minChars * times) return null;
  final spaces = RegExp(r'\s+');
  int? best;
  void scan(Pattern separator) {
    final starts = <String, List<int>>{};
    void add(int from, int to) {
      if (to <= from) return;
      final key = text.substring(from, to).replaceAll(spaces, ' ').trim();
      if (key.length < minChars) return;
      final offsets = starts.putIfAbsent(key, () => <int>[])..add(from);
      if (offsets.length < times) return;
      final second = offsets[1];
      if (best == null || second < best!) best = second;
    }

    var from = 0;
    for (final match in separator.allMatches(text)) {
      add(from, match.start);
      from = match.end;
    }
    add(from, text.length);
  }

  scan(RegExp(r'\n\s*\n'));
  scan('。');
  return best;
}
