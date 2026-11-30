/// 読み取りの規則を Agent に伝える文の正本。
///
/// 用語（プロンプト全体でこの意味だけに使う）:
/// - **読み取りの出力**: `read_file`・`list_dir`・`grep`・`不足:` の4つ。
/// - **読み取りの段階**: 次の3つ。どの段階かは、アプリがその送信で決める。
///
/// | 段階 | いつ | read_file | list_dir・grep | 不足: |
/// |------|------|-----------|----------------|-------|
/// | 通常 | 自動実行 OFF、または read_file 許可 ON | 書く | 書く | 書かない |
/// | 本文なし | 自動実行 ON、read_file 許可 OFF、本文がまだ無い | 書かない | 場所の確認だけ | 書く |
/// | 本文あり | 本文をアプリが渡したあと（検査・再指示を含む） | 書かない | 書かない | 書かない |
///
/// 禁止の文は、必ずここの定数を使う（S16 §5.2.3）。
abstract final class CodingReadPrompt {
  /// 読み取りの出力4つの並び。
  static const outputs = 'read_file・list_dir・grep・不足:';

  /// 段階「本文あり」。読み取りの出力を4つとも書かせない。
  static const forbidAll = '$outputs は書かない。';

  /// 段階「本文なし」。read_file だけを止める。足りない本文は 不足: で頼ませる。
  static const forbidReadFile =
      'read_file は書かない。'
      '本文が要るファイルは、ツールにせず 不足: と相対パスだけで頼む。'
      'list_dir・grep は場所の確認に使ってよいが、本文の代わりにはしない。';

  /// 段階「通常」で、既に読んだパスの読み直しだけを止める。
  static const forbidReread = '既読のパスは read_file しない。';

  /// list_dir・grep で調べる手順の末尾に付ける。段階「本文あり」では手順を行わせない。
  static const searchOnlyWhenAllowed =
      'この調べ方は list_dir・grep を書けるときだけ行う。'
      '「$forbidAll」と指示された送信では行わず、渡された本文と既に分かっているパスだけで決める。';
}
