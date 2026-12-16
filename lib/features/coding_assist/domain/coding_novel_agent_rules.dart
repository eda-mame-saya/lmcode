import 'dart:io';

import 'package:path/path.dart' as p;

import 'coding_prompt_action.dart';
import 'coding_text_file.dart';

/// 小説 WS の Agent 指示（`.agent/rules/`）。
///
/// コーディングの実装マップと同じ `.agent/` 配下。開いたときに無いファイルだけ作り、
/// 既存は上書きしない。＋メニューは対応ファイルの本文を送信時の指示にする。
abstract final class CodingNovelAgentRules {
  static const relativeDir = '.agent/rules';
  static const readmeFileName = 'README.md';

  /// system へ注入する索引の上限。
  static const indexSnippetChars = 2000;

  static const specs = <CodingNovelAgentRuleSpec>[
    CodingNovelAgentRuleSpec(
      action: CodingPromptAction.novelTypo,
      fileName: 'typo.md',
      template: _typoTemplate,
    ),
    CodingNovelAgentRuleSpec(
      action: CodingPromptAction.novelReader,
      fileName: 'reader.md',
      template: _readerTemplate,
    ),
    CodingNovelAgentRuleSpec(
      action: CodingPromptAction.novelSynopsis,
      fileName: 'synopsis.md',
      template: _synopsisTemplate,
    ),
    CodingNovelAgentRuleSpec(
      action: CodingPromptAction.novelKeywords,
      fileName: 'keywords_extract.md',
      template: _keywordsTemplate,
    ),
    CodingNovelAgentRuleSpec(
      action: CodingPromptAction.novelGhostwrite,
      fileName: 'ghostwrite.md',
      template: _ghostwriteTemplate,
    ),
  ];

  static CodingNovelAgentRuleSpec specFor(CodingPromptAction action) {
    for (final spec in specs) {
      if (spec.action == action) return spec;
    }
    throw ArgumentError('$action は小説の＋指示ではありません');
  }

  /// 無いファイルだけテンプレで作る。編集済みは残す。
  static Future<void> ensure(String workspaceRoot) async {
    final dir = Directory(p.join(workspaceRoot, relativeDir));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final readme = File(p.join(dir.path, readmeFileName));
    if (!await readme.exists()) {
      await readme.writeAsString(readmeTemplate, flush: true);
    }
    for (final spec in specs) {
      final file = File(p.join(dir.path, spec.fileName));
      if (await file.exists()) continue;
      await file.writeAsString(spec.template, flush: true);
    }
  }

  /// 送信時の指示本文。空・欠落・読取失敗はテンプレ。
  static String load(String? workspaceRoot, CodingNovelAgentRuleSpec spec) {
    final root = workspaceRoot?.trim() ?? '';
    if (root.isEmpty) return spec.template.trim();
    try {
      final file = File(p.join(root, relativeDir, spec.fileName));
      if (!file.existsSync()) return spec.template.trim();
      final text = CodingTextFile.readSync(file).trim();
      if (text.isEmpty) return spec.template.trim();
      return text;
    } catch (_) {
      return spec.template.trim();
    }
  }

  /// system に足す索引。ファイルが無ければ組み込みの README。
  static String readIndexSnippetSync(
    String workspaceRoot, {
    int maxChars = indexSnippetChars,
  }) {
    final root = workspaceRoot.trim();
    if (root.isEmpty) return _clip(readmeTemplate, maxChars);
    try {
      final file = File(p.join(root, relativeDir, readmeFileName));
      if (!file.existsSync()) return _clip(readmeTemplate, maxChars);
      final text = CodingTextFile.readSync(file).trim();
      if (text.isEmpty) return _clip(readmeTemplate, maxChars);
      return _clip(text, maxChars);
    } catch (_) {
      return _clip(readmeTemplate, maxChars);
    }
  }

  static String _clip(String text, int maxChars) {
    final normalized = text.replaceAll('\r\n', '\n').trim();
    if (normalized.length <= maxChars) return normalized;
    return '${normalized.substring(0, maxChars)}\n…';
  }
}

/// `.agent/rules/` の1ファイル。
final class CodingNovelAgentRuleSpec {
  const CodingNovelAgentRuleSpec({
    required this.action,
    required this.fileName,
    required this.template,
  });

  final CodingPromptAction action;
  final String fileName;
  final String template;

  String get relativePath => '${CodingNovelAgentRules.relativeDir}/$fileName';
}

const readmeTemplate = '''
# 小説 Agent のルール

コーディングの実装マップと同じ `.agent/` 配下です。このフォルダの Markdown が、小説モードの＋メニューの指示です。アプリは無いファイルだけ作り、既存は上書きしません。文面を変えると、次の送信から反映されます。

調べ方・書き方はこのファイル群が正です。調査は文章だけ、keywords 抽出と代筆は Patch の器をアプリが足します。

| ファイル | ＋メニュー |
|---|---|
| typo.md | 誤字脱字調査 |
| reader.md | 読者の違和感調査 |
| synopsis.md | ここまでのあらすじ調査 |
| keywords_extract.md | keywords抽出調査 |
| ghostwrite.md | 代筆モード |

登場人物などの正本は、ワークスペース直下の `keywords.md` です。`keywords_extract.md` は抜き方の指示です。
''';

const _typoTemplate = '''
添付された原稿の誤字・脱字・変換ミス・送り仮名・ルビの閉じ忘れ（| と《》の対応）を探す。

出し方:
- 見つかったものだけ。各件は「引用（短く）／直し／理由」
- 文体の好みやあらすじの感想は書かない
- 原稿は書き換えない
- 該当が無ければ「誤字脱字は見当たりません」と1行
''';

const _readerTemplate = '''
添付された原稿を初めて読む読者として、引っかかった箇所だけを指摘する。

見るもの:
- 設定・呼称・時間・場所の食い違い
- 視点や人称の急な揺れ
- 説明が足りず場面がつながらない箇所
- 既に書いた情報の繰り返し
- 感情や行動が前の文から飛んでいる箇所

出し方:
- 引用（短く）のあとに、何が引っかかったかを1〜2文
- 直しの文案は書いてよい。原稿ファイルは変更しない
- 良い点の感想やあらすじの再話は書かない
- 該当が無ければ「読者として引っかかる箇所は見当たりません」と、確認した観点を1行ずつ
''';

const _synopsisTemplate = '''
添付された原稿に書かれている範囲だけで、ここまでのあらすじをまとめる。

出し方:
- 時系列で短く。添付に無い出来事は書かない
- 最後に、登場人物ごとの現状（場所・目的・他者との関係）を、原稿にあるものだけ箇条書き
- 原稿は変更しない
- 複数ファイルがあるときは、添付の順に読む
''';

const _keywordsTemplate = '''
添付された原稿から、登場人物・地名・組織・アイテム・能力を抜き、ワークスペース直下の keywords.md に無いものだけを足す。

出し方:
- 既存の見出しと本文は消さない。足りない項目だけを足す
- 原稿に無い設定を想像して足さない
- 原稿ファイル自体は変更しない
- 変更は keywords.md への Update だけ
- 何を足したかを最後に短く列挙する。足すものが無ければ「追加なし」と、既にある見出しとの対応を1行
''';

const _ghostwriteTemplate = '''
添付された原稿の続きを、同じ作者の続きとして書く。

守ること:
- 人称・時制・文体・字下げ・セリフ記号・ルビ記法（|漢字《かんじ》）を原稿に合わせる
- 既存の段落は書き換えない。末尾に続きを足す
- 入力欄に長さや方針があればそれに従う。空なら、末尾から自然につながる1シーン
- 添付に無い設定を新しく増やしすぎない。keywords.md があれば呼称はそれに合わせる
- 続きは原稿ファイルへの Update（末尾への挿入）で出す
''';
