import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_read_prompt.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';
import 'package:lmcode/features/coding_assist/presentation/prompt/coding_assist_prompts.dart';

void main() {
  group('CodingReadPrompt の定義', () {
    test('読み取りの出力は4つ', () {
      for (final word in ['read_file', 'list_dir', 'grep', '不足:']) {
        expect(CodingReadPrompt.outputs, contains(word));
      }
      expect(CodingReadPrompt.forbidAll, '${CodingReadPrompt.outputs} は書かない。');
    });

    test('本文なしの段階は read_file だけを止める', () {
      const text = CodingReadPrompt.forbidReadFile;
      expect(text, startsWith('read_file は書かない。'));
      expect(text, contains('不足: と相対パスだけ'));
      expect(text, isNot(contains('list_dir・grep は書かない')));
    });
  });

  group('本文あり（全面禁止）を使う文', () {
    final forbidAll = CodingReadPrompt.forbidAll;

    test('検査・再指示のメッセージ', () {
      expect(
        codingReadStepLimitCheckMessage(const ['lib/a.dart'], forbidReadFile: true),
        contains(forbidAll),
      );
      expect(
        codingReadStepLimitRetryMessage(allowUnreadReads: false),
        contains(forbidAll),
      );
      expect(codingUnclosedPatchCloseMessage(), contains(forbidAll));
      expect(codingHeaderlessPatchRepairMessage(), contains(forbidAll));
      expect(codingAlreadySuppliedCloseMessage(), contains(forbidAll));
    });

    test('渡した本文のブロックと system 末尾', () {
      final bodies = codingSuppliedFileBodies([
        (path: 'lib/a.dart', body: 'void a() {}'),
      ]);
      expect(bodies, contains(forbidAll));
      expect(codingDeliverableCloseSystemSuffixBuiltIn, contains(forbidAll));
    });

    test('エラー解析（本文供給後）', () {
      final text = codingAssistErrorAnalyzePrompt(
        'x',
        omitReadFile: true,
        bodiesSupplied: true,
        applyCustom: false,
      );
      expect(text, contains(forbidAll));
      expect(text, isNot(contains(CodingReadPrompt.forbidReadFile)));
    });
  });

  group('本文なし（read_file だけ禁止）を使う文', () {
    test('自動実行の system 末尾', () {
      expect(
        codingAutoExecuteNoReadFileSuffix,
        contains(CodingReadPrompt.forbidReadFile),
      );
    });

    test('エラー解析（自動実行）は list_dir・grep を止めない', () {
      final text = codingAssistErrorAnalyzePrompt(
        'x',
        omitReadFile: true,
        applyCustom: false,
      );
      expect(text, contains(CodingReadPrompt.forbidReadFile));
      expect(text, isNot(contains('list_dir・grep も read_file も書かない')));
      expect(text, isNot(contains('read_file・list_dir・grep は書かない')));
    });
  });

  group('既読の読み直し禁止', () {
    test('通常段階の suffix と報告', () {
      expect(
        codingDeliverableSystemSuffixBuiltIn,
        contains(CodingReadPrompt.forbidReread),
      );
      expect(
        codingReadStepLimitCheckMessage(const ['lib/a.dart']),
        contains(CodingReadPrompt.forbidReread),
      );
    });
  });

  group('list_dir・grep で調べる手順に段階の注意を付ける', () {
    test('新規ソース提案・ドキュメント作成・Flutter 回帰テスト規則', () {
      const note = CodingReadPrompt.searchOnlyWhenAllowed;
      expect(
        codingAssistExpectFileOutputPrompt('', applyCustom: false),
        contains(note),
      );
      expect(
        codingAssistExpectDocumentCreatePrompt('', applyCustom: false),
        contains(note),
      );
      expect(
        CodingWorkspaceKindDetect.flutterRegressionTestRuleBuiltIn,
        contains(note),
      );
    });
  });
}
