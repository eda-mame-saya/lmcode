/// 指示の優先順位と、出す前の確認の書き方の正本。
///
/// 「最優先で厳守」「1つでもしたらやり直し」は使わない。
/// - モデルは出力済みの応答を取り消せないので、「やり直し」は効かない。
///   代わりに、出す前に1回だけ確認する項目を並べる（[selfCheck]）。
/// - 「最優先」を各指示に付けると、＋を重ねたときに順位が決まらない。
///   代わりに、優先の順を system に1か所だけ書く（[rules]）。
abstract final class CodingPromptPriority {
  /// system に入れる、指示の優先と重ね方。
  ///
  /// ＋の指示は、押した順に下書きの後ろへ重なる（`codingAssistApplyPromptActions`）。
  /// したがって「後ろの指示」は、あとから押した＋の指示。
  static const rules = '''
指示の優先と重ね方:
- 優先の順は、【このターンの規則】、ユーザー発言の【…の指示】、この system の一般規則。食い違うときは前を取る
- ユーザー発言に【…の指示】が複数あるときは、すべて守る。食い違うときだけ、後ろの指示を取る
- 成果物を決める指示（Patch、タスク、下絵、説明）が複数あるときは、それぞれの成果物をすべて出す
- 先に調べる指示（最新情報、URL）は、成果物より前に実行する。調べた結果は成果物の根拠に使う
- 「簡潔に」は文章の量だけを減らす。Patch や図の行は削らない
''';

  /// 出す前の確認の見出し。答えには書かせない。
  static String selfCheckHeader({String when = '出す前'}) =>
      '${when}の確認（頭の中で1回だけ。答えには書かない）:\n'
      '次に当てはまるものがあれば、その部分を直してから出す。';

  /// 出す前に確認する項目（当てはまると困るもの）を並べた文。
  ///
  /// 項目が空なら空文字を返す。長いと読まれないので、項目は少なく保つ（同じ種類の問題は1項目にまとめる）。
  static String selfCheck(Iterable<String> problems, {String when = '出す前'}) {
    final items = problems.where((p) => p.trim().isNotEmpty).toList();
    if (items.isEmpty) return '';
    return '${selfCheckHeader(when: when)}\n'
        '${items.map((p) => '- $p').join('\n')}';
  }
}
