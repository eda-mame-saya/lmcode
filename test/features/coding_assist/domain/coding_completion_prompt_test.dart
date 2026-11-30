import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_completion_prompt.dart';
import 'package:lmcode/features/coding_assist/domain/coding_prompt_action.dart';
import 'package:lmcode/features/coding_assist/domain/coding_tool_loop_guard.dart';
import 'package:lmcode/features/coding_assist/domain/coding_workspace_kind.dart';

void main() {
  group('system の用語と中断の形', () {
    test('すべてのプロファイルに定義がある', () {
      for (final kind in CodingWorkspaceKind.values) {
        final text = CodingWorkspaceKindDetect.systemPrompt(
          kind,
          applyCustom: false,
        );
        expect(text, contains(CodingCompletionPrompt.glossary), reason: kind.name);
        expect(
          text,
          contains(CodingCompletionPrompt.interruptForm),
          reason: kind.name,
        );
      }
    });

    test('中断の形はリンクと取り込みの依頼を含む', () {
      const text = CodingCompletionPrompt.interruptForm;
      expect(text, contains('coding-file:'));
      expect(text, contains('「取り込み」'));
      expect(text, contains('A・B・C'));
    });
  });

  group('codingFixedPromptCompletion の出力例', () {
    test('タスク評価とタスク分解', () {
      expect(
        codingFixedPromptCompletion(const [CodingPromptAction.taskEvaluate]),
        contains(CodingCompletionPrompt.evaluateExample),
      );
      expect(
        codingFixedPromptCompletion(const [CodingPromptAction.taskDecompose]),
        contains(CodingCompletionPrompt.decomposeExample),
      );
    });

    test('Patch は既存修正だけ、新規だけ、両方で例が変わる', () {
      final update = codingFixedPromptCompletion(const [
        CodingPromptAction.expectFixProposal,
      ]);
      expect(update, contains(CodingCompletionPrompt.updateExample));
      expect(update, isNot(contains(CodingCompletionPrompt.addExample)));
      expect(update, contains('手元の本文で'));

      final add = codingFixedPromptCompletion(const [
        CodingPromptAction.expectFileOutput,
      ]);
      expect(add, contains(CodingCompletionPrompt.addExample));
      expect(add, isNot(contains(CodingCompletionPrompt.updateExample)));

      final both = codingFixedPromptCompletion(const [
        CodingPromptAction.expectFixProposal,
        CodingPromptAction.expectFileOutput,
      ]);
      expect(both, contains(CodingCompletionPrompt.updateExample));
      expect(both, contains(CodingCompletionPrompt.addExample));
    });

    test('例の無い完了の形', () {
      final plain = codingFixedPromptCompletion(const []);
      expect(plain, CodingCompletionPrompt.plainAnswer);
      expect(plain, isNot(contains('出力の例')));
      expect(
        codingFixedPromptCompletion(const [CodingPromptAction.programAnalyze]),
        isNot(contains('出力の例')),
      );
    });

    test('簡潔は例の前に付く', () {
      final text = codingFixedPromptCompletion(const [
        CodingPromptAction.expectFixProposal,
        CodingPromptAction.concise,
      ]);
      expect(text.indexOf('回答は短く簡潔に。'), lessThan(text.indexOf('出力の例')));
    });
  });

  group('足りているときの動き', () {
    test('ツールの記録の案内', () {
      for (final omit in [true, false]) {
        expect(
          codingToolLedgerNextHint(omitReadFile: omit),
          contains(CodingCompletionPrompt.sufficient),
        );
      }
    });

    test('読み取りの報告は完了の形を見出し付きで載せる', () {
      final text = codingReadBatchReport(
        const ['lib/a.dart'],
        completion: 'DONE',
      );
      expect(text, contains(CodingCompletionPrompt.sufficient));
      expect(text, contains(CodingCompletionPrompt.insufficientRead));
      expect(text, contains('【完了の形】\nDONE'));
    });

    test('自動実行と検査の system 末尾', () {
      expect(
        codingAutoExecuteNoReadFileSuffix,
        contains(CodingCompletionPrompt.sufficient),
      );
      expect(
        codingAutoExecuteAllowReadFileSuffix,
        contains(CodingCompletionPrompt.sufficient),
      );
      expect(
        codingDeliverableSystemSuffixBuiltIn,
        contains(CodingCompletionPrompt.sufficient),
      );
    });
  });

  group('足りないときの動き（本文あり）', () {
    test('system 末尾と検査メッセージに、書けない理由の書き方がある', () {
      const cannot = CodingCompletionPrompt.cannotComplete;
      expect(codingDeliverableCloseSystemSuffixBuiltIn, contains(cannot));
      expect(codingAlreadySuppliedCloseMessage(), contains(cannot));
      expect(codingReadStepLimitRetryMessage(allowUnreadReads: false), contains(cannot));
      expect(
        codingReadStepLimitCheckMessage(const ['lib/a.dart'], forbidReadFile: true),
        contains(cannot),
      );
    });
  });

  group('完了の形の見出し', () {
    test('再指示のメッセージは【完了の形】を付け、「従う」だけの指示を残さない', () {
      final messages = [
        codingUnclosedPatchCloseMessage(),
        codingHeaderlessPatchRepairMessage(),
        codingAlreadySuppliedCloseMessage(),
        codingReadStepLimitRetryMessage(allowUnreadReads: false),
        codingReadStepLimitCheckMessage(const ['lib/a.dart']),
      ];
      for (final text in messages) {
        expect(text, contains('【完了の形】'));
        expect(text, isNot(contains('完了の形に従う')));
      }
    });
  });
}
