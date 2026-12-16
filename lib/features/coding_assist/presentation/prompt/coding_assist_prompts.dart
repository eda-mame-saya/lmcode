import '../../domain/coding_custom_prompt_id.dart';
import '../../domain/coding_custom_prompts.dart';
import '../../domain/coding_novel_agent_rules.dart';
import '../../domain/coding_patch_prompt.dart';
import '../../domain/coding_prompt_action.dart';
import '../../domain/coding_prompt_priority.dart';
import '../../domain/coding_read_prompt.dart';
import '../../domain/coding_url_fetch.dart';
import '../../domain/coding_workspace_kind.dart';
import '../../domain/entities/coding_assist_entities.dart';

String _customOr(
  CodingCustomPromptId id,
  String builtIn, {
  required bool applyCustom,
}) {
  if (!applyCustom) return builtIn;
  return CodingCustomPrompts.apply(id, builtIn);
}

/// 自動検証の失敗ログを、既存のエラー解析指示つきで Agent に渡す。
/// チャット上の先頭は `【自動検証 n/3】flutter analyze` のようになる。
///
/// [history] は2回目以降に添える、前回までの修正と直っていないエラー
/// （`CodingFailureMemory.verifyHistoryNote`）。見出し行のすぐ下に置く。
String codingAssistAutoVerifyFixPrompt({
  required int setNumber,
  required int maxSets,
  required String commandLabel,
  required String log,
  bool bodiesSupplied = false,
  String history = '',
  String webEvidence = '',
}) {
  final header = '【自動検証 $setNumber/$maxSets】$commandLabel';
  final note = history.trim();
  final evidence = webEvidence.trim();
  final head = note.isEmpty ? header : '$header\n$note\n';
  final body = codingAssistErrorAnalyzePrompt(
    log,
    omitReadFile: true,
    bodiesSupplied: bodiesSupplied,
  );
  if (evidence.isEmpty) return '$head\n$body';
  return '$head\n$evidence\n\n$body';
}

/// ＋メニュー「テストを実行」の印。再実行でも検証を始める判定に使う。
const codingAssistFlutterVerifyMarker = '【テスト実行】';

/// 「テストを実行」ボタン用。送信後にアプリが analyze と test を回す。
String codingAssistRunFlutterVerifyPrompt(
  String draft, {
  bool applyCustom = true,
}) {
  final builtIn =
      '''
【テスト実行】
今の実装を flutter analyze と flutter test で確認する。
コマンドはアプリが送信後にこの順で実行する。あなたは実行したことにしない。

- 依頼がテストだけのときはパッチを出さず、確認する対象を短く書く。合格・不合格はこの時点では書かない
- 実装・修正・新規ファイルの依頼があるときは、これまでどおり Begin/End Patch で出す。文章やコードフェンスだけのソースは禁止
- 「新規ソース提案を期待」と同時なら Add File の形式を守る
- 失敗ログが後から渡されたときは、そのログに対する修正 Patch を出す

${applyCustom ? CodingWorkspaceKindDetect.flutterRegressionTestRule : CodingWorkspaceKindDetect.flutterRegressionTestRuleBuiltIn}
''';
  final rules = _customOr(
    CodingCustomPromptId.runFlutterVerify,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 検証コマンドのあと、何をテストしどの結果で合格か不合格かを報告させる。
/// 印 `【テスト実行】` は付けない（再検証の判定に使わない）。
String codingAssistFlutterVerifyReportPrompt({
  required bool passed,
  required List<({String label, int? exitCode, bool timedOut, String log})>
  commands,
  bool applyCustom = true,
}) {
  final verdict = passed ? '合格' : '不合格';
  final blocks = commands
      .map((command) {
        final code = command.exitCode?.toString() ?? 'なし';
        final timeout = command.timedOut ? '\nタイムアウト: あり' : '';
        final log = command.log.trim().isEmpty ? '（ログなし）' : command.log.trim();
        return '### ${command.label}\n終了コード: $code$timeout\n$log';
      })
      .join('\n\n');
  const builtIn = '''
【検証結果の報告】
アプリがコマンドを実行し終えた。判定の材料は下の結果だけです。あなたはコマンドを実行したことにしない。

パッチ（*** Begin Patch / *** End Patch）も修正案も出さない。回答の最後は次の報告だけにする。

## 検証レポート
- 判定: {{verdict}}（この判定は変えない）
- 何を確認したか: 実行したコマンドと、ログにある対象（テスト名、ファイル、issue）。ログに無い対象は書かない
- 合格または不合格を分けた結果: 終了コードと、判断に使ったログの行

{{blocks}}
''';
  final template = _customOr(
    CodingCustomPromptId.flutterVerifyReport,
    builtIn,
    applyCustom: applyCustom,
  );
  return CodingCustomPrompts.substitute(template, {
    'verdict': verdict,
    'blocks': blocks,
  }).trim();
}

/// 同一実行の1回目。最後に実行した内容と、今の内容だけを新しい会話へ載せる。
String codingAssistAutoLoopContinuePrompt({
  required String lastBody,
  required String currentBody,
  bool applyCustom = true,
}) {
  const builtIn = '''
【ループ検知】
同じ応答、または同じコマンド結果が繰り返されたため、新しい会話で自動実行を続けます。
直前と同じ Patch、同じツール、同じ修正を出さない。別の原因と別の直し方を検討する。

【最後に実行した内容】
{{lastBody}}

【現在実行している内容】
{{currentBody}}
''';
  final template = _customOr(
    CodingCustomPromptId.autoLoopContinue,
    builtIn,
    applyCustom: applyCustom,
  );
  return CodingCustomPrompts.substitute(template, {
    'lastBody': lastBody,
    'currentBody': currentBody,
  }).trim();
}

/// 「エラー解析」ボタン用。貼り付け済みエラー本文に解析・修正指示を付与する。
///
/// [omitReadFile] は自動実行 ON。`read_file` を書かせず、足りないパスは `不足:` だけにする。
/// [bodiesSupplied] は本文を渡したあと。`不足:` を許さず、渡したファイルだけを直させる。
String codingAssistErrorAnalyzePrompt(
  String errorText, {
  bool omitReadFile = false,
  bool bodiesSupplied = false,
  CodingWorkspaceKind kind = CodingWorkspaceKind.flutter,
  bool applyCustom = true,
}) {
  final samples = CodingWorkspaceKindDetect.samplesFor(kind);
  final shortageExample = kind == CodingWorkspaceKind.flutter
      ? '相対/パス.dart'
      : samples.addFile;
  final regression = samples.usesFlutterTests
      ? (applyCustom
            ? CodingWorkspaceKindDetect.flutterRegressionTestRule
            : CodingWorkspaceKindDetect.flutterRegressionTestRuleBuiltIn)
      : '';
  final investigate = bodiesSupplied
      ? '2. 行番号は渡された本文の1行目から数える。渡したファイルだけを直す。一覧に無いパスは書かない。${CodingReadPrompt.forbidAll}'
      : omitReadFile
      ? '''
2. 行番号は渡された本文の1行目から数える。${CodingReadPrompt.forbidReadFile}
不足: の書き方（この形だけ）:
不足:
$shortageExample'''
      : '2. 必要なら list_dir または grep または read_file で該当箇所を確認する（推測で直さない）';
  final unknown = bodiesSupplied
      ? '渡した本文で直せないときは、そのファイルの Patch を出さず、直せない理由を1〜2行の文章で書く。渡していないパスは書かない。推測 Patch は出さない。'
      : omitReadFile
      ? 'エラーが特定できないときだけ、不足: と相対パスだけを書く。推測 Patch は出さない。'
      : 'エラーが特定できないときだけ、追加調査の tool 呼び出しに留め、推測 Patch は出さない。';
  final autoReads = bodiesSupplied
      ? (samples.usesFlutterTests
            ? '\n渡した本文だけで Patch を書く。テストの配置も渡された本文から決める。上のテスト規則にある list_dir・grep は、この送信では使わない。文法エラーだけの修正ではテスト Patch を出さない。'
            : '\n渡した本文だけで Patch を書く。文法エラーだけの修正ではテスト Patch を出さない。')
      : omitReadFile && samples.usesFlutterTests
      ? '\ntest/ のパスは、渡された本文か list_dir・grep の結果から決める。テストの本文が要るときは 不足: と相対パスだけを書く。'
      : '';
  final builtIn =
      '''
【エラー解析の指示】
貼り付けたビルド／実行エラーの原因を調べ、**修正案は UI カード用の Begin/End Patch 形式だけ**で出す。
説明だけで終わらない。Markdown の ``` コードブロックや「こう直してください」だけの文章修正はカードにならない。

手順:
1. エラー文言からファイルパス・行番号・シンボル名を読み取る
$investigate
3. 原因を日本語で短く（2〜4行）書く
4. 続けて修正 Patch を出す（形式は下記のみ。形式が崩れるとカードが出ない）

${CodingPatchPrompt.updateExamples(samples.updateFile)}

【C】新規ファイルが必要なときだけ:
${CodingPatchPrompt.addFileExample(samples.addFile)}

${CodingPatchPrompt.rules(bodyName: omitReadFile || bodiesSupplied ? CodingPatchPrompt.bodyFromSupplied : CodingPatchPrompt.bodyFromReadFile)}

${CodingPromptPriority.selfCheck([...CodingPatchPrompt.checkItems(), '修正案が文章や通常のコードブロックだけで、Patch が無い（「修正しました」だけを含む）', 'diff -u や unified diff など、Begin/End Patch 以外の形式を使っている'])}

$unknown

$regression$autoReads
''';
  final id = bodiesSupplied
      ? CodingCustomPromptId.errorAnalyzeBodies
      : omitReadFile
      ? CodingCustomPromptId.errorAnalyzeAuto
      : CodingCustomPromptId.errorAnalyze;
  final rules = _customOr(id, builtIn, applyCustom: applyCustom);
  final body = errorText.trim();
  if (body.isEmpty) return rules.trim();
  return '【エラー文言】\n$body\n\n$rules'.trim();
}

/// 「簡潔に表示」ボタン用。通常送信に簡潔指示を付与する。
String codingAssistConcisePrompt(String draft, {bool applyCustom = true}) {
  const builtIn = '【指示】回答は短く簡潔に。冗長な説明は避けてください。';
  final rules = _customOr(
    CodingCustomPromptId.concise,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules;
  return '$body\n\n$rules';
}

/// 「新規ソース提案を期待」ボタン用。新規ソースの形式と配置先の検討を明示する。
String codingAssistExpectFileOutputPrompt(
  String draft, {
  CodingWorkspaceKind kind = CodingWorkspaceKind.flutter,
  bool applyCustom = true,
}) {
  final samples = CodingWorkspaceKindDetect.samplesFor(kind);
  final searchHint = samples.usesFlutterTests
      ? '同機能の features、同種の util、test の並び'
      : '同じ種類のソースが置いてあるディレクトリ';
  final regression = samples.usesFlutterTests
      ? (applyCustom
            ? CodingWorkspaceKindDetect.flutterRegressionTestRule
            : CodingWorkspaceKindDetect.flutterRegressionTestRuleBuiltIn)
      : '';
  final builtIn =
      '''
【新規ソース提案の指示】
この依頼では新規ソースファイルの作成案を期待します。
**パスは推測で決めない。** 既存のフォルダ構成を確認してから、どこに作るかを決める。
作成先は必ずワークスペースルートからの相対パスで明示する（ファイル名だけは不可）。

配置の決め方（Patch を出す前に実施）:
1. list_dir または grep で、依頼に近い既存コードの置き場所を調べる（例: $searchHint）
2. そのプロジェクトの慣習に合わせた**ディレクトリ付き**相対パスを選ぶ（例: `${samples.addFile}`）
3. 同名／類似名が既にあるか確認し、衝突や重複配置を避ける
4. Patch の直前に必ず1行で書く: `配置先: ${samples.addFile}`（このパスと Add File 行を一致させる）
5. 必要なら続けて短い日本語1行で「なぜそのパスか」を書く
${CodingReadPrompt.searchOnlyWhenAllowed}

形式（この形だけ）:
${CodingPatchPrompt.addFileExample(samples.addFile)}

${CodingPatchPrompt.rules(update: false)}

この指示だけの条件:
- 既存ソースの修正は「修正ソース提案を期待」を使う
- 文書だけの作成・修正は「ドキュメント作成を期待」「修正ドキュメント提案を期待」を使う

${CodingPromptPriority.selfCheck([...CodingPatchPrompt.checkItems(update: false), '構成を見ずに ${samples.addFile} の例をそのまま使っている、または適当なパスに置いている', '${samples.layoutHint}を無視した配置になっている', if (!samples.usesFlutterTests) 'Flutter 用の lib/・test/・pubspec.yaml・*_test.dart を使っている'])}

$regression
''';
  final rules = _customOr(
    CodingCustomPromptId.expectFileOutput,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 「プログラム分析」ボタン用。取り込み／エディタ内容の説明依頼。
String codingAssistProgramAnalyzePrompt(
  String draft, {
  bool applyCustom = true,
}) {
  const builtIn = '''
【プログラム分析の指示】
取り込まれているソース（なければ直前に付与した開いているファイル）を読み、日本語で分かりやすく説明してください。

含めること:
- ファイルの役割・概要
- 主要な型／関数／クラスとその関係
- 処理の流れ（あれば）
- 注意点や依存関係（分かる範囲）

Begin/End Patch やコード変更案は出さない（説明のみ）。
ツールで別ファイルを広く探索する必要はない。付与された内容を正とする。
''';
  final rules = _customOr(
    CodingCustomPromptId.programAnalyze,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 「タスク分解」ボタン用。最初に目的、続けて実行タスク。ソースは出さない。
String codingAssistTaskDecomposePrompt(
  String draft, {
  CodingWorkspaceKind kind = CodingWorkspaceKind.flutter,
  bool applyCustom = true,
}) {
  final samples = CodingWorkspaceKindDetect.samplesFor(kind);
  final testTask = samples.usesFlutterTests
      ? '- Flutter で振る舞いを追加・修正するタスクがあるときは、対応する test/ の *_test.dart を別タスクにする（（新規）または（既存）。パッチは出さない）'
      : '- テスト用ファイルを別タスクにするのは、このワークスペースに既存のテスト配置があるときだけ。Flutter の test/ に合わせない';
  final builtIn =
      '''
【タスク分解の指示】
与えられた依頼を、あとで一つずつ実行できる小さなタスクに分解して提示してください。
ローカル LLM はまとめて頼むと精度が落ちるため、**クラウド向けより細かく・詳細に**分けることが目的です。粗すぎる分解は不可。
各タスクに「どのファイルで・何をするか」が無いとローカル LLM が混乱するため、**対象パスは必須**。

最初に、この分解が何を達成するためのタスクなのかを書いてください。実行タスクのリストより前です。
実行手順の羅列だけで始めない。

粒度の目安:
- 「画面を作る」「API を実装する」のような大きい塊は、さらに分割する
- 1タスク＝ファイル1つへの1種類の作業、または関数／メソッド1つの追加・修正、または設定1項目、までに落とす
- 作業の種類（新規作成・既存修正・設定）やファイルが違えば、別タスクにする
- 調査だけのタスクは、対象ファイルが依頼文から分からないときだけ書く
- タスクの数は、依頼に必要な作業の数で決める。1つで済む依頼は1タスクでよい。数をそろえるために、依頼に無い調査・接続・表示確認を足さない
- 1タスクに2種類以上の作業が混ざるか迷ったときは、分割する

各タスクに含めること:
- **どのファイルで**: ディレクトリ付きのワークスペース相対パスを明示（例: `${samples.addFile}`。ファイル名だけは不可）
- **何をするか**: そのファイルでの具体的な作業を1〜2文（関数名や画面要素が分かれば書く）
- 新規作成なら「（新規）相対パス」、既存修正なら「（既存）相対パス」と書く
- パスが未確定なら、想定のディレクトリ付きパスを書いたうえで「配置は既存構成を確認して確定」と1語添える（パス欄を空にしない）
- 1タスクに複数ファイルを詰め込まない（ファイルが違えばタスクを分ける）
$testTask
- 番号付きリストで、実行順に並べる
- 「適切に対応」など曖昧な表現は不可
- 依存がある場合は順序だけで示す

${CodingPromptPriority.selfCheck(['対象ファイルパスの無いタスクがある', 'ファイル名だけのパス（例: `${samples.bareName}`）や、UI メニュー選択位置を前提にした曖昧な場所指定がある', '「モデルと UI を実装する」のように、粗い大項目を1タスクにまとめている', '依頼に必要の無い調査・接続・表示確認のタスクを、数を増やすために足している', 'ソースコード、コード例、パッチ、ファイル全文、差分が入っている', 'ツール呼び出しやファイル読取をしている（分解の提示だけを行う）'])}

出力形式（この形だけ）:
目的: （この依頼が達成したいこと。1〜2文。手順は書かない）

1. （新規|既存）相対パス — 何をするか
2. （新規|既存）相対パス — 何をするか
3. …

例（2件は件数の目安ではない）:
目的: Todo の追加と一覧表示ができるようにする。

1. （新規）${samples.addFile} — そのファイルに、依頼の中の一つの型または画面を定義する
2. （既存）${samples.updateFile} — 既存の表示または処理を一つ直す

目的のあとは番号付きの実行タスクだけ。目的以外の前置きや締めの長文は不要。
''';
  final rules = _customOr(
    CodingCustomPromptId.taskDecompose,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 「罫線でUIを考える」用。画面の下絵を罫線で1枚出す。ソースもパッチも書かない。
///
/// 画面ID・一覧・修正対象は、アプリが前処理で本文の先頭側へ添える。
/// 出力は `codingParseScreenDesignReply` が読む。見出しの綴りを変えない。
String codingAssistWireframeUiPrompt(String draft, {bool applyCustom = true}) {
  const builtIn = '''
【罫線UIの指示】
画面の下絵を罫線で出してください。ソースもパッチも書きません。ファイルも読みません。

入力:
- 文に ┌┐└┘├┤┬┴┼│─ があるときは、その図が下絵です。文章で頼まれた変更だけ反映する
- 罫線が無いときは、文章から下絵を1枚起こす
- 添付は、画面に何があるかの参考です。コードは写さない
- 【画面一覧】と【修正対象の画面設計】は、アプリが渡した現状です。読み直さない
- 【画面ID】は、アプリが決めた値をそのまま書く。自分で採番しない

枠に使ってよい文字は次だけです。
┌ ┐ └ ┘ ├ ┤ ┬ ┴ ┼ │ ─
ボタンは [ラベル]。一行入力は [____]（アンダースコア4個以上）。
絵文字、╔ ═ ║、斜線の絵は使わない。
横幅は半角で40文字前後。日本語の字幅は数えない。各行は │ で始まり │ で終わる。

出力はこの順だけ。前置きを書かない。ツール呼び出し（```tool）と Begin/End Patch は書かない。
画面ID: （渡された値）
画面: （名前。1行）
役割: （画面一覧に載せる短い説明。1行）
目的: （1文）

```text
┌──────────────┐
│ …            │
└──────────────┘
```

領域:
1. （領域名） — （何を置くか）

遷移:
- （元の画面ID）→（先の画面ID）: （条件）。この画面が絡むものだけ。書いてよい画面IDは、【画面一覧】にあるものと、【画面ID】（この画面自身）だけ。矢印は → を使う。無ければ「なし」

未確定:
- （人が決めること。無ければ「なし」）

図は1枚。ユーザーが空・エラーなど状態の違いを頼んだときだけ、最大3枚。各図の直前に「状態:」を1行置く。
領域番号は、図の上から読んだ順と一致させる。図に無い要素を領域へ足さない。
文章にあり図に置けなかったものは「未確定」へ1行で書く。

状態を増やす例（ユーザーが「通常とエラー」と書いたとき）:
画面ID: S01
画面: ログイン
役割: メールとパスワードで入る
目的: メールとパスワードで入れる

状態: 通常
```text
┌──────────────┐
│ ログイン     │
│ [____]       │
│ [____]       │
│ [入る]       │
└──────────────┘
```

状態: エラー
```text
┌──────────────┐
│ ログイン     │
│ [____]       │
│ [____]       │
│ 入れません   │
│ [入る]       │
└──────────────┘
```

領域:
1. 画面名 — 表示テキスト
2. メール — 一行入力
3. パスワード — 一行入力
4. エラー — エラーのときだけ出す文言
5. 入る — ボタン

遷移:
- S01→S02: ログイン成功

未確定:
- なし
''';
  final rules = _customOr(
    CodingCustomPromptId.wireframeUi,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 罫線でUIを考えるターンで、system の末尾に足す。ツールと Patch を止める。
const codingWireframeSystemSuffix = '''
【このターンの規則】
ツールは使わない。read_file・list_dir・grep・fetch_library_docs・fetch_url を呼ばない。
Begin/End Patch は書かない。ソースコードも書かない。
指示された形式の文章と罫線の下絵だけで答える。
''';

/// ＋メニュー「罫線でUIを考える」の説明。
const codingAssistWireframeUiHint =
    '文章か罫線から、画面の下絵を罫線で出します。ソースは書きません。画面設計フォルダに残せます。';

/// 「ドキュメント作成を期待」ボタン用。文書の新規ファイルだけを出し、検証は走らせない。
String codingAssistExpectDocumentCreatePrompt(
  String draft, {
  bool applyCustom = true,
}) {
  final builtIn =
      '''
【ドキュメント作成の指示】
この依頼では文書の新規作成だけを期待します。
ソース、テスト、設定ファイルは出さない。この送信のあと flutter analyze と flutter test は走らない。

配置の決め方（Patch を出す前に実施）:
1. list_dir または grep で、既存の文書の置き場所を調べる（例: document/ 配下の同種の Markdown）
2. その並びの慣習に合わせたディレクトリ付き相対パスを選ぶ（例: `document/notes/example.md`）
3. 同名が既にあるか確認し、衝突を避ける
4. Patch の直前に必ず1行で書く: `配置先: document/.../file.md`（このパスと Add File 行を一致させる）
${CodingReadPrompt.searchOnlyWhenAllowed}

形式（この形だけ）:
配置先: document/notes/example.md
*** Begin Patch
*** Add File: document/notes/example.md
@@
+# 見出し
+本文
*** End Patch

${CodingPatchPrompt.rules(update: false)}

この指示だけの条件:
- 中身は Markdown などの文書。Dart やソースの実装にしない

${CodingPromptPriority.selfCheck([...CodingPatchPrompt.checkItems(update: false), 'lib/ や test/ へのソース、*_test.dart、pubspec.yaml の変更、または回帰テストが入っている', '既存文書の修正になっている（それは「修正ドキュメント提案を期待」）'])}
''';
  final rules = _customOr(
    CodingCustomPromptId.expectDocumentCreate,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 「修正ドキュメント提案を期待」ボタン用。節単位の文書修正。検証は走らせない。
String codingAssistExpectDocumentEditPrompt(
  String draft, {
  bool applyCustom = true,
}) {
  final builtIn =
      '''
【ドキュメント修正の指示】
既存の文書を、節または連続する範囲で直します。関数単位ではありません。
ソース、テスト、設定ファイルは出さない。この送信のあと flutter analyze と flutter test は走らない。

【A】既存範囲の修正（文脈行＋-／+。行番号は使わない）:
*** Begin Patch
*** Update File: document/notes/example.md
@@
 ## 前後の見出し
-## 旧見出し
-旧本文
+## 新見出し
+新本文
 ## 次の見出し
*** End Patch

【B】新しい節の追加（**位置必須**。前後の文脈で位置を示す）:
*** Begin Patch
*** Update File: document/notes/example.md
@@
 ## 直前の節
+
+## 追加する節
+本文
*** End Patch

${CodingPatchPrompt.rules(add: false)}

この指示だけの条件:
- 文書の文言だけを変える。ソースの実装に書き換えない

${CodingPromptPriority.selfCheck([...CodingPatchPrompt.checkItems(add: false), 'lib/、test/、*_test.dart、pubspec.yaml、回帰テストに触れている', 'Add File を使っている（新規文書は「ドキュメント作成を期待」）'])}
''';
  final rules = _customOr(
    CodingCustomPromptId.expectDocumentEdit,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 文書だけの指示が本文にあり、ソース系の指示が無い。再実行で＋ ID が無いときの判定。
bool codingTextSkipsFlutterVerify(String text) {
  const documentMarks = ['【ドキュメント作成の指示', '【ドキュメント修正の指示'];
  if (!documentMarks.any(text.contains)) return false;
  const sourceMarks = [
    '【新規ソース提案の指示',
    '【ファイル出力の指示',
    '【修正ソース提案の指示',
    '【エラー解析の指示',
    codingAssistFlutterVerifyMarker,
  ];
  return !sourceMarks.any(text.contains);
}

/// 「修正ソース提案を期待」ボタン用。文脈 hunk の -/+（行番号なし）を明示する。
String codingAssistExpectFixProposalPrompt(
  String draft, {
  CodingWorkspaceKind kind = CodingWorkspaceKind.flutter,
  bool applyCustom = true,
}) {
  final samples = CodingWorkspaceKindDetect.samplesFor(kind);
  final regression = samples.usesFlutterTests
      ? (applyCustom
            ? CodingWorkspaceKindDetect.flutterRegressionTestRule
            : CodingWorkspaceKindDetect.flutterRegressionTestRuleBuiltIn)
      : '';
  final builtIn =
      '''
【修正ソース提案の指示】
既存修正は **前後の文脈行＋`-`／`+`** で出す。アプリは本文一致で適用する。

${CodingPatchPrompt.updateExamples(samples.updateFile)}

${CodingPatchPrompt.rules(add: false)}

${CodingPromptPriority.selfCheck([...CodingPatchPrompt.checkItems(add: false), '既存ファイルの修正に Add File を使っている（Add File は新規ファイル用。形式は「新規ソース提案を期待」に従う）', '「適当な場所」「末尾付近」だけの曖昧な位置指定がある', if (!samples.usesFlutterTests) 'Flutter 用の lib/・test/・pubspec.yaml を使っている'])}

$regression
''';
  final rules = _customOr(
    CodingCustomPromptId.expectFixProposal,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// 開いているファイル取り込み用ブロック（送信時合成。読取上限は tool と同程度）。
String codingAssistOpenFilePromptBlock({
  required String relativePath,
  required String content,
  int maxChars = 80000,
}) {
  return CodingAttachedOpenFile(
    relativePath: relativePath,
    content: content,
  ).toPromptBlock(maxChars: maxChars);
}

/// ＋メニュー「セレクト範囲情報をプロンプトに貼り付け」の説明。
const codingAssistAttachSelectionHint = 'エディタの選択範囲を送信時に付与します（入力欄には書きません）';

/// ＋メニュー「エラー解析」の説明。
const codingAssistErrorAnalyzeHint =
    '押すと適用（もう一度で解除）。他の補助とは同時に適用できません。入力欄のエラー文言に解析・修正指示を付け、送信ボタンで送ります。';

/// 「エラーの再現」用。本番修正の前に test/ へ再現コードを書かせる。
String codingAssistReproduceErrorPrompt(
  String errorText, {
  CodingWorkspaceKind kind = CodingWorkspaceKind.flutter,
  bool applyCustom = true,
}) {
  final samples = CodingWorkspaceKindDetect.samplesFor(kind);
  final flutter = samples.usesFlutterTests;
  final testPath = flutter
      ? 'test/repro/error_repro_test.dart'
      : (kind == CodingWorkspaceKind.python
            ? 'tests/repro/test_error_repro.py'
            : kind == CodingWorkspaceKind.react
            ? 'src/__tests__/error_repro.test.ts'
            : 'test/repro/error_repro_test.txt');
  final testHint = flutter
      ? 'Flutter なら `test/repro/` 配下の `*_test.dart`（package:flutter_test）。`flutter test` で単体実行できること'
      : '既存のテスト配置に合わせ、単体で実行・確認できる最小コードにする';
  final builtIn =
      '''
【エラーの再現】
貼り付けたエラーを、**本番コードを直す前に**、単体で再現できる最小コードとして test 配下に作る。
ローカル LLM はいきなり本番修正すると外れやすい。まずは再現環境を作り、そこで試行錯誤する。

このターンの成果物:
- **Add File のみ**（必要なら複数。いずれも再現用）。本番の lib／src 等への Update／修正 Patch は出さない
- 配置の目安: `$testPath`（既存の test 構成があればそれに合わせる。list_dir で確認）
- $testHint

手順:
1. エラー文言から現象・パス・シンボルを読み取る。必要なら list_dir / grep / read_file / hover で根拠を取る
2. 本番の大きな依存を持ち込まず、同じ失敗が起きるように最小化する（モックやスタブ可）
3. 再現用ファイルを Begin/End Patch の **Add File** で出す
4. 短いコメントまたはテスト名で「何を再現しているか」を書く
5. 実行方法を日本語で1〜3行（例: `flutter test test/repro/error_repro_test.dart`）

必須形式:
${CodingPatchPrompt.addFileExample(testPath)}

${CodingPatchPrompt.rules(update: false)}

${CodingPromptPriority.selfCheck([...CodingPatchPrompt.checkItems(update: false), '本番ソースの Update File や修正 Patch が入っている', '「直しました」だけで再現コードが無い、または Markdown のコードフェンスだけでソースを出している（カードにならない）'])}

次のターン以降（人がテストを回したあと、または続きの依頼）:
- 再現が安定するまで test/repro 側を直してよい
- 再現できたあとで、本番修正が必要なら「修正ソース提案を期待」や通常の修正依頼へ進む
''';
  final rules = _customOr(
    CodingCustomPromptId.reproduceError,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = errorText.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// ＋メニュー「エラーの再現」の説明。
const codingAssistReproduceErrorHint =
    '押すと適用（もう一度で解除）。エラー解析・即時修正とは同時に使えません。本番を直す前に test 配下へ再現コードを書かせます。';

/// ＋メニュー「簡潔に表示」の説明。
const codingAssistConciseHint = '押すと適用（もう一度で解除）。「短く簡潔に」の指示を送信時に付けます。';

/// ＋メニュー「新規ソース提案を期待」の説明。
const codingAssistExpectFileOutputHint = '押すと適用（もう一度で解除）。新規ソースの形式ルールを送信時に付けます。';

/// ＋メニュー「修正ソース提案を期待」の説明。
const codingAssistExpectFixProposalHint =
    '押すと適用（もう一度で解除）。文脈行＋-／+ の修正形式ルールを送信時に付けます。';

/// ＋メニュー「ドキュメント作成を期待」の説明。
const codingAssistExpectDocumentCreateHint =
    '押すと適用（もう一度で解除）。文書の新規作成ルールを送信時に付けます。flutter analyze は走りません。';

/// ＋メニュー「修正ドキュメント提案を期待」の説明。
const codingAssistExpectDocumentEditHint =
    '押すと適用（もう一度で解除）。既存文書の修正ルールを送信時に付けます。flutter analyze は走りません。';

/// ＋メニュー「プログラム分析」の説明。
const codingAssistProgramAnalyzeHint =
    '押すと適用（もう一度で解除）。取り込み、無ければ表示中ファイルを分析する指示を送信時に付けます。';

/// 「最新の情報を取得して調査」用。fetch_library_docs を必須にする。
String codingAssistFetchLatestDocsPrompt(
  String draft, {
  bool applyCustom = true,
}) {
  final builtIn =
      '''
【最新情報の取得・調査】
学習データや記憶だけで答えず、**先に** `fetch_library_docs` で版付き docs を取ってから調査・回答する。
ローカルのコード（hover や依存の実体）を見ても直らないことが多いので、Web の docs を先に取る。
この指示があるときは、ローカルのコードだけで足りそうでも1回は呼ぶ（system の説明より、この指示を取る）。
docs は、使用中の版（lock／package_config の版。`version` を指定したときはその版）の説明。
結論と Patch は、fetch_library_docs の結果が返ってから出す。

手順:
1. 依頼から関係するライブラリ／パッケージ名を特定する（複数なら主要なものを最大3つ）
2. 各ライブラリについて次を出す（query は具体的な API・やり方の語句）:
```tool
{"name":"fetch_library_docs","args":{"library":"パッケージ名","query":"調べたいこと"}}
```
3. tool 結果の `source` / `version` / `url` を根拠にする。取れなかった、またはツールが使えない旨が返ったときは、その旨を回答に1行で書き、hover / go_to_definition で続ける
4. docs で分かった使い方が、使用中の版に存在するかを hover / go_to_definition で確認する（シグネチャ、引数名、戻り値）。確認できなければ、その旨を回答に書く
5. そのあと通常の調査（list_dir / read_file / シンボルツール）を行い、同時に適用中の他の＋の成果物（Patch、タスクなど）を出す

注意:
- 使い方・設定・エラーの原因の根拠は docs を先に取る。ただし、コードが通るかの事実（シグネチャの有無）は hover / go_to_definition を正とする。食い違うときは hover を取り、食い違いを回答に1行で書く
- ソース全文をネットに送る内容にしない（library・version・短い query のみ）

${CodingPromptPriority.selfCheck(['fetch_library_docs を1回も呼ばないまま、結論や Patch を出している', 'docs で取れなかったのに、取れたような書き方をしている'])}
''';
  final rules = _customOr(
    CodingCustomPromptId.fetchLatestDocs,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// ＋メニュー「最新の情報を取得して調査」の説明。
const codingAssistFetchLatestDocsHint =
    '押すと適用（もう一度で解除）。送信時に、使用中の版のライブラリ docs を Web から先に取り、そのあと hover などで確かめる指示を付けます。歯車の「版付きライブラリ docs」が OFF のときは使えません。';

/// 「URL を読んで調査」用。fetch_url を必須にする。
String codingAssistFetchUrlInvestigatePrompt(
  String draft, {
  bool applyCustom = true,
}) {
  final builtIn =
      '''
【URL を読んで調査】
ブラウザ等で人が選んだページを根拠にする。学習データや記憶だけで結論を出さない。
**先に** 依頼文中の http(s) URL に対して `fetch_url` を呼んでから調査・回答する。
結論と Patch は、fetch_url の結果が返ってから出す。ただし URL が無いとき、または上限を超えた URL は、下の手順1・4に従う。

手順:
1. 依頼文から URL を拾う（最大 $codingUrlFetchMaxUrlsPerTurn 件。無いときは「URL を貼ってください」と短く返す）
2. 各 URL について次を出す:
```tool
{"name":"fetch_url","args":{"url":"https://..."}}
```
3. tool 結果の url／title／本文を根拠にし、回答に引用 URL を含める
4. 取れなかったらその旨を短く書き、ローカル調査や（使えるなら）fetch_library_docs で補う
5. そのあと通常の調査を行い、同時に適用中の他の＋の成果物（Patch、タスクなど）を出す

注意:
- 自分で URL を推測・発明して取得しない。ページ内リンクの自動巡回もしない
- ソース全文をネットに送る内容にしない（取得するのは公開 URL の本文のみ）
- 上限を超えた URL は取得しない。読めなかった URL があることを回答に1行で書く

${CodingPromptPriority.selfCheck(['依頼文に URL があるのに、fetch_url を1回も呼ばないまま、結論や Patch を出している', '依頼文に無い URL を取得している'])}
''';
  final rules = _customOr(
    CodingCustomPromptId.fetchUrlInvestigate,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = draft.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// ＋メニュー「URL を読んで調査」の説明。
const codingAssistFetchUrlInvestigateHint =
    '押すと適用（もう一度で解除）。送信時に、貼った URL を fetch_url で必ず先に読む指示を付けます。検索 API は使いません。歯車の「URL からページを取得」が OFF のときは使えません。';

/// ＋メニュー「タスク分解」の説明。
const codingAssistTaskDecomposeHint =
    '押すと適用（もう一度で解除）。最初に目的、続けて細かい実行タスクを出す指示を送信時に付けます。ソースは出しません。';

/// 「タスク評価」用。分解結果を別会話で見直す。元の依頼文は含めない。
String codingAssistTaskEvaluatePrompt(String tasks, {bool applyCustom = true}) {
  final builtIn =
      '''
【タスク評価の指示】
これはタスクを出した会話の続きではありません。下のタスク案を、初めて見るものとして評価してください。
同じ流れで出した側が「問題ない」とまとめるのを避けるため、別の会話に移しています。
元の依頼文は渡していません。何のための分解かは、タスク案の先頭にある「目的:」を正としてください。

見ること（添付ファイルと目的に照らす）:
- 目的を達成するのに足りない作業
- 1タスクに複数ファイルや複数種類の作業が混ざっていないか
- パスが添付の内容や書かれている目的と食い違っていないか
- 依存の順序
- Flutter の振る舞いを変えるのに、対応する test/ の *_test.dart が別タスクに無いか
- 目的と関係のないタスク

判定のしかた:
- 「問題なし」「このままでよい」の一言だけで終えない
- 添付に無い実装を想像して、足りていることにしない
- 問題が無い観点は、何を確認して問題が無かったかを1行で書く

出力形式（この形だけ）:
判定: 要修正
または
判定: このまま
指摘:
- （タスク番号、または全体）何が足りないか、何が誤っているか。問題が無い確認も1行以上
直し後のタスク:
目的: （元の目的。変えるなら理由を同じ行に短く書く）
1. （新規|既存）相対パス — 何をするか

判定が「このまま」のときは「直し後のタスク: なし」。
要修正のときは、実行できる粒度でタスクを書き直す。

${CodingPromptPriority.selfCheck(['ソースコード、パッチ、Begin/End Patch、実装そのものが入っている', '元の依頼文を再構成している', '指摘が「問題なし」の一言だけで、確認した内容が書かれていない'])}
''';
  final rules = _customOr(
    CodingCustomPromptId.taskEvaluate,
    builtIn,
    applyCustom: applyCustom,
  );
  final body = tasks.trim();
  if (body.isEmpty) return rules.trim();
  return '$body\n\n$rules'.trim();
}

/// ＋メニュー「タスク評価」の説明。
const codingAssistTaskEvaluateHint =
    '押すと、直近のタスク分解をコピーして新しい会話で評価します。添付ファイルは引き継ぎ、元の依頼文は渡しません。';

/// ＋メニュー「テストを実行」の説明。
const codingAssistRunFlutterVerifyHint =
    '押すと適用（もう一度で解除）。送信後に flutter analyze と flutter test を実行し、何をテストしどの結果で合格か不合格かを報告させます。入力が空でも送れます。';

/// ＋メニュー「誤字脱字調査」の説明。
const codingAssistNovelTypoHint =
    '押すと適用（もう一度で解除）。添付原稿の誤字脱字を調べます。入力が空でも、ファイルを取り込んでいれば送れます。指示は .agent/rules/typo.md。';

/// ＋メニュー「読者の違和感調査」の説明。
const codingAssistNovelReaderHint =
    '押すと適用（もう一度で解除）。読者として引っかかる箇所を指摘します。入力が空でも、ファイルを取り込んでいれば送れます。指示は .agent/rules/reader.md。';

/// ＋メニュー「ここまでのあらすじ調査」の説明。
const codingAssistNovelSynopsisHint =
    '押すと適用（もう一度で解除）。添付の範囲だけであらすじをまとめます。入力が空でも、ファイルを取り込んでいれば送れます。指示は .agent/rules/synopsis.md。';

/// ＋メニュー「keywords抽出調査」の説明。
const codingAssistNovelKeywordsHint =
    '押すと適用（もう一度で解除）。原稿から keywords.md に無い項目を足す案を出します。入力が空でも、ファイルを取り込んでいれば送れます。指示は .agent/rules/keywords_extract.md。';

/// ＋メニュー「代筆モード」の説明。
const codingAssistNovelGhostwriteHint =
    '押すと適用（もう一度で解除）。添付原稿の続きを同じ文体で足します。入力が空でも、ファイルを取り込んでいれば送れます。指示は .agent/rules/ghostwrite.md。';

/// 小説の＋。入力が空でも、ルールファイルの指示を返す。
String codingAssistNovelAssistPrompt(
  String draft, {
  required CodingPromptAction action,
  String? workspaceRoot,
  bool omitReadFile = false,
}) {
  final spec = CodingNovelAgentRules.specFor(action);
  final rules = CodingNovelAgentRules.load(workspaceRoot, spec);
  final buf = StringBuffer();
  final body = draft.trim();
  if (body.isNotEmpty) {
    buf
      ..writeln(body)
      ..writeln();
  }
  buf
    ..writeln('【${action.menuLabel}】')
    ..writeln('指示の正本: ${spec.relativePath}')
    ..writeln(rules)
    ..writeln()
    ..writeln(
      '対象は添付の原稿（【開いているファイル】または選択範囲）だけ。'
      'そのパスは read_file しない。添付に無い本文は想像しない。'
      '入力欄が空でも、添付が依頼です。',
    );
  if (action.novelWritesFile) {
    buf
      ..writeln()
      ..writeln(_novelWriteShape(action, omitReadFile: omitReadFile));
  } else {
    buf.writeln('Begin/End Patch は出さない。原稿も keywords.md も変更しない。');
  }
  return buf.toString().trim();
}

String _novelWriteShape(
  CodingPromptAction action, {
  required bool omitReadFile,
}) {
  final format = CodingPatchPrompt.rules(
    add: false,
    bodyName: CodingPatchPrompt.bodyFromSupplied,
  );
  if (action == CodingPromptAction.novelKeywords) {
    final readKeywords = omitReadFile
        ? 'keywords.md が添付に無ければ、本文を書かず `不足: keywords.md` とだけ書いて止める。'
        : 'keywords.md が添付に無ければ read_file してから足す。原稿のパスは読まない。';
    return '''
書き出し（この形だけ。カードにするため）:
- 変えるのはワークスペース直下の keywords.md だけ。原稿は変更しない
- $readKeywords
$format

見本（中身は原稿に合わせる。見出し行は書かない）:
*** Begin Patch
*** Update File: keywords.md
@@
 # 地名
+
+## 新しい地名
+
+（原稿にある説明だけ）
*** End Patch
''';
  }
  return '''
書き出し（この形だけ。カードにするため）:
- 添付原稿の相対パスへ、末尾に続きを足す Update File。既存本文を消す - は出さない
- 直前の2〜3行を文脈行（行頭スペース1つ）にし、続きは + 行
$format

見本（パスと文は添付に合わせる）:
*** Begin Patch
*** Update File: chapters/01.txt
@@
 原稿の末尾の行。
+
+続きの段落。
*** End Patch
''';
}

/// 検査・再指示の API に足す、＋の指示本文。下書きは含めない。
String codingAssistFixedPromptRules(
  List<CodingPromptAction> applied, {
  bool omitReadFile = false,
  bool bodiesSupplied = false,
  CodingWorkspaceKind kind = CodingWorkspaceKind.flutter,
  String? workspaceRoot,
}) {
  if (applied.isEmpty) return '';
  return codingAssistApplyPromptActions(
    '',
    applied,
    omitReadFile: omitReadFile,
    bodiesSupplied: bodiesSupplied,
    kind: kind,
    workspaceRoot: workspaceRoot,
  ).trim();
}

/// 適用中の補助を、押した順に下書きへ重ねる。送信ボタンでのみ使う。
String codingAssistApplyPromptActions(
  String draft,
  List<CodingPromptAction> applied, {
  bool omitReadFile = false,
  bool bodiesSupplied = false,
  CodingWorkspaceKind kind = CodingWorkspaceKind.flutter,
  String? workspaceRoot,
}) {
  var text = draft;
  for (final action in applied) {
    text = switch (action) {
      CodingPromptAction.errorAnalyze => codingAssistErrorAnalyzePrompt(
        text,
        omitReadFile: omitReadFile,
        bodiesSupplied: bodiesSupplied,
        kind: kind,
      ),
      CodingPromptAction.reproduceError => codingAssistReproduceErrorPrompt(
        text,
        kind: kind,
      ),
      CodingPromptAction.concise =>
        applied.contains(CodingPromptAction.wireframeUi)
            ? '${codingAssistConcisePrompt(text)}\n図の行は削らず、領域の説明だけを短くしてください。'
            : codingAssistConcisePrompt(text),
      CodingPromptAction.expectFileOutput => codingAssistExpectFileOutputPrompt(
        text,
        kind: kind,
      ),
      CodingPromptAction.expectFixProposal =>
        codingAssistExpectFixProposalPrompt(text, kind: kind),
      CodingPromptAction.expectDocumentCreate =>
        codingAssistExpectDocumentCreatePrompt(text),
      CodingPromptAction.expectDocumentEdit =>
        codingAssistExpectDocumentEditPrompt(text),
      CodingPromptAction.programAnalyze => codingAssistProgramAnalyzePrompt(
        text,
      ),
      CodingPromptAction.fetchLatestDocs => codingAssistFetchLatestDocsPrompt(
        text,
      ),
      CodingPromptAction.fetchUrlInvestigate =>
        codingAssistFetchUrlInvestigatePrompt(text),
      CodingPromptAction.taskDecompose => codingAssistTaskDecomposePrompt(
        text,
        kind: kind,
      ),
      CodingPromptAction.wireframeUi => codingAssistWireframeUiPrompt(text),
      CodingPromptAction.taskEvaluate => text,
      CodingPromptAction.runFlutterVerify => codingAssistRunFlutterVerifyPrompt(
        text,
      ),
      CodingPromptAction.novelTypo ||
      CodingPromptAction.novelReader ||
      CodingPromptAction.novelSynopsis ||
      CodingPromptAction.novelKeywords ||
      CodingPromptAction.novelGhostwrite => codingAssistNovelAssistPrompt(
        text,
        action: action,
        workspaceRoot: workspaceRoot,
        omitReadFile: omitReadFile,
      ),
      CodingPromptAction.attachSelection => text,
    };
  }
  return text;
}
