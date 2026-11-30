import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch_prompt.dart';
import 'package:lmcode/features/coding_assist/domain/coding_prompt_priority.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/presentation/prompt/coding_assist_prompts.dart';

void main() {
  group('CodingPromptPriority.selfCheck', () {
    test('項目が空なら何も出さない', () {
      expect(CodingPromptPriority.selfCheck(const []), '');
    });

    test('見出しと箇条書きを出す', () {
      final text = CodingPromptPriority.selfCheck(
        const ['A である', 'B である'],
        when: 'Patch を出す前',
      );
      expect(text, startsWith('Patch を出す前の確認'));
      expect(text, contains('答えには書かない'));
      expect(text, contains('- A である\n- B である'));
    });
  });

  group('system の優先と出す前の確認', () {
    test('すべてのプロファイルに入る', () {
      for (final kind in CodingWorkspaceKind.values) {
        final text = CodingWorkspaceKindDetect.systemPrompt(
          kind,
          applyCustom: false,
        );
        expect(text, contains(CodingPromptPriority.rules), reason: kind.name);
        expect(text, contains('Patch を出す前の確認'), reason: kind.name);
        expect(text, isNot(contains('すぐに tool か Patch へ進む')), reason: kind.name);
      }
    });

    test('Patch の確認項目は節ごとに変わる', () {
      final both = CodingPatchPrompt.checkItems().join('\n');
      final updateOnly = CodingPatchPrompt.checkItems(add: false).join('\n');
      final addOnly = CodingPatchPrompt.checkItems(update: false).join('\n');
      expect(both, contains('置換範囲:'));
      expect(both, contains('配置先:'));
      expect(updateOnly, isNot(contains('配置先:')));
      expect(addOnly, isNot(contains('置換範囲:')));
    });
  });

  group('＋の指示から罰則の言い方が消えている', () {
    test('見出しに「最優先」「やり直し」が無く、見出しの接頭辞は残る', () {
      final prompts = <String, String>{
        '【エラー解析の指示': codingAssistErrorAnalyzePrompt('E', applyCustom: false),
        '【新規ソース提案の指示':
            codingAssistExpectFileOutputPrompt('x', applyCustom: false),
        '【修正ソース提案の指示':
            codingAssistExpectFixProposalPrompt('x', applyCustom: false),
        '【ドキュメント作成の指示':
            codingAssistExpectDocumentCreatePrompt('x', applyCustom: false),
        '【ドキュメント修正の指示':
            codingAssistExpectDocumentEditPrompt('x', applyCustom: false),
        '【タスク分解の指示':
            codingAssistTaskDecomposePrompt('x', applyCustom: false),
        '【タスク評価の指示':
            codingAssistTaskEvaluatePrompt('x', applyCustom: false),
        '【エラーの再現':
            codingAssistReproduceErrorPrompt('x', applyCustom: false),
        '【最新情報の取得・調査':
            codingAssistFetchLatestDocsPrompt('x', applyCustom: false),
        '【URL を読んで調査':
            codingAssistFetchUrlInvestigatePrompt('x', applyCustom: false),
      };
      for (final e in prompts.entries) {
        expect(e.value, contains(e.key), reason: e.key);
        expect(e.value, isNot(contains('最優先')), reason: e.key);
        expect(e.value, isNot(contains('やり直し')), reason: e.key);
        expect(e.value, isNot(contains('厳守')), reason: e.key);
        expect(e.value, contains('出す前の確認'), reason: e.key);
      }
    });

    test('罫線UIの規則に「最優先」が無い', () {
      expect(codingWireframeSystemSuffix, startsWith('【このターンの規則】'));
    });

    test('取得系は先に呼ぶ指示と、system より優先する旨がある', () {
      final docs = codingAssistFetchLatestDocsPrompt('x', applyCustom: false);
      expect(docs, contains('この指示を取る'));
      final url = codingAssistFetchUrlInvestigatePrompt('x', applyCustom: false);
      expect(url, contains('URL が無いとき'));
    });
  });
}
