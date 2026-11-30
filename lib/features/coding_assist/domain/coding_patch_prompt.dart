/// Agent に Patch 形式を指示する文の正本。
///
/// system と各＋プロンプトは、Patch の規則をここから取る。
/// 規則を直すときはこのファイルだけを直す（S16 §5.3.1）。
abstract final class CodingPatchPrompt {
  /// `read_file` の本文を、`-` 行と文脈行の照合元にするときの呼び名。
  static const bodyFromReadFile = 'read_file の本文';

  /// アプリが渡した本文を、照合元にするときの呼び名。
  static const bodyFromSupplied = '渡された本文';

  /// Patch 全体の規則。
  ///
  /// [update] は既存ファイルの修正（Update File）を許すか。
  /// [add] は新規ファイル（Add File）を許すか。
  /// [bodyName] は `-` 行と文脈行を一致させる本文の呼び名。
  static String rules({
    bool update = true,
    bool add = true,
    String bodyName = bodyFromReadFile,
  }) {
    final blocks = <String>[_frameRules(update: update, add: add)];
    if (update) {
      blocks
        ..add(_updateRules(bodyName))
        ..add(_insertRules());
    }
    if (add) blocks.add(_addFileRules());
    return blocks.join('\n\n');
  }

  /// Patch を出す前の確認項目（当てはまると困るもの）。
  ///
  /// `CodingPromptPriority.selfCheck` に渡す。節は [rules] と同じ [update]／[add] で選ぶ。
  static List<String> checkItems({bool update = true, bool add = true}) => [
    '*** Begin Patch と *** End Patch で囲んでいない、2行目の見出し（Update File／Add File）が無い、または `*** Begin Patch` と同じ行に見出しを続けている',
    if (update) '消す行を `-` にせず文脈行にしている、または `置換範囲:` を書いている',
    if (update)
      '`+` だけの挿入なのに前後の文脈行も `挿入行:` も無い、または @@ が1 Patch に2回以上ある',
    if (add)
      'Add File のパスがファイル名だけ、`配置先:` の行とパスが違う、または `+` 以外の行がある',
  ];

  /// 既存修正の形式見本。[insert] が true のとき、新規挿入の見本も付ける。
  static String updateExamples(String updateFile, {bool insert = true}) {
    final buf = StringBuffer()
      ..writeln('【A】既存の修正（文脈行＋-／+）:')
      ..writeln('*** Begin Patch')
      ..writeln('*** Update File: $updateFile')
      ..writeln('@@')
      ..writeln(' void caller() {')
      ..writeln('-  doOld();')
      ..writeln('+  doNew();')
      ..writeln(' }')
      ..write('*** End Patch');
    if (insert) {
      buf
        ..writeln()
        ..writeln()
        ..writeln('【B】新規の挿入（位置は前後の文脈で示す）:')
        ..writeln('*** Begin Patch')
        ..writeln('*** Update File: $updateFile')
        ..writeln('@@')
        ..writeln(' void existing() {}')
        ..writeln('+')
        ..writeln('+void bar() {')
        ..writeln('+  doSomething();')
        ..writeln('+}')
        ..write('*** End Patch');
    }
    return buf.toString();
  }

  /// 新規ファイルの形式見本。
  static String addFileExample(String addFile) =>
      '配置先: $addFile\n'
      '*** Begin Patch\n'
      '*** Add File: $addFile\n'
      '@@\n'
      '+1行目\n'
      '+2行目\n'
      '*** End Patch';

  static String _frameRules({required bool update, required bool add}) {
    final headings = [
      if (update) '  - `*** Update File: 相対パス` … 既存ファイルの修正',
      if (add) '  - `*** Add File: 相対パス` … 新規ファイル',
    ].join('\n');
    return '''
Patch の枠:
- 必ず *** Begin Patch で始め、*** End Patch で閉じる。End を書かないと不完全な案になる
- `*** Begin Patch` は1行だけで書く。同じ行に見出しや他の文字を続けない。必ず改行する
- 各 Patch の2行目に、次の見出しを必ず書く（省略しない）:
$headings
- 見本の【A】【B】などの見出し行は書かない。Patch は `*** Begin Patch` の行から始める
- パスはワークスペースルート基準の相対パス。list_dir したフォルダや開いているファイルからの相対にはしない
- Markdown のコードフェンス（```）で Patch を包まない。文章や通常のコードブロックだけで修正を示してもカードにならない''';
  }

  static String _updateRules(String bodyName) =>
      '''
既存ファイルの修正（Update File）:
- 変更は文脈行＋`-`／`+`。文脈行は先頭にスペース1つ、`-` は削除する行、`+` は追加する行
- 消す行は必ず `-` で書く。先頭スペースの文脈行にしない（`-` を省略すると削除がカードに出ない）
- `-` 行と文脈行は $bodyName と一字一句同じにする。省略や言い換えをしない
- 位置を一意にするため、直前と直後に文脈行を各2〜3行付ける。ファイルの先頭や末尾で足りないときは、あるだけ付ける
- 行番号は使わない。`置換範囲:` は書かない（アプリは本文一致で適用する）
- 1 Patch は連続した1か所（関数1つ、文書なら節1つなど）。@@ は1 Patch に1回だけ。離れた箇所は Begin/End Patch を分ける（同じファイルでもよい）
- クラスやファイルの全文を再掲しない。今回の変更に関係ない行（無関係なコメントなど）を混ぜない''';

  static String _insertRules() => '''
新規の挿入（既存ファイルへの追加。Update File を使う）:
- 位置を必ず示す。入れ先の前後の文脈行（クラス、関数、直前のメソッドなど）＋`+` 行
- 文脈行を付けられないときだけ、Patch の直前に `挿入行: N`（1始まり）を書き、`+` 行だけにする
- 文脈行も `挿入行:` も無い `+` だけの Patch は出さない（アプリにカーソル挿入は無い）
- トップレベルの定数やフィールドを足すときも同じ''';

  static String _addFileRules() => '''
新規ファイル（Add File）:
- *** Add File: の後ろは、ディレクトリを含むワークスペース相対パス（`/` を含む）。ファイル名だけは不可
- Patch の直前に1行 `配置先: パス` を書き、Add File 行のパスと同じにする
- 本文は `+` 行だけ（文脈行と `-` 行は書かない）
- 作成先は依頼と既存のフォルダ構成だけで決める。UI のメニュー選択位置や開いているタブの場所は根拠にしない
- 説明用の記号名や括弧付きラベルをパスに入れない
- 内容が入っている既存ファイルへの Add File は出さない（上書きになる）。既存ファイルの修正は Update File を使う''';
}
