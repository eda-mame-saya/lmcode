import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_flow.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_novel_agent_rules.dart';
import 'package:lmcode/features/coding_assist/domain/coding_prompt_action.dart';
import 'package:lmcode/features/coding_assist/presentation/bloc/coding_assist_state.dart';
import 'package:lmcode/features/coding_assist/presentation/prompt/coding_assist_prompts.dart';

void main() {
  test('無いファイルだけ作り、編集済みは上書きしない', () async {
    final root = await Directory.systemTemp.createTemp('novel_rules_');
    addTearDown(() => root.delete(recursive: true));
    await CodingNovelAgentRules.ensure(root.path);
    final typo = File(
      '${root.path}/${CodingNovelAgentRules.relativeDir}/typo.md',
    );
    expect(await typo.exists(), isTrue);
    expect(
      await File(
        '${root.path}/${CodingNovelAgentRules.relativeDir}/README.md',
      ).exists(),
      isTrue,
    );
    await typo.writeAsString('人が直した指示\n');
    await CodingNovelAgentRules.ensure(root.path);
    expect((await typo.readAsString()).trim(), '人が直した指示');
    final spec = CodingNovelAgentRules.specFor(CodingPromptAction.novelTypo);
    expect(CodingNovelAgentRules.load(root.path, spec), '人が直した指示');
  });

  test('空の入力でも調査指示になり、Patch を禁止する', () {
    final text = codingAssistNovelAssistPrompt(
      '',
      action: CodingPromptAction.novelTypo,
    );
    expect(text, contains('【誤字脱字調査】'));
    expect(text, contains('誤字・脱字'));
    expect(text, contains('Begin/End Patch は出さない'));
  });

  test('代筆は空の入力でも続きの Update を求める', () {
    final text = codingAssistNovelAssistPrompt(
      '',
      action: CodingPromptAction.novelGhostwrite,
    );
    expect(text, contains('【代筆モード】'));
    expect(text, contains('*** Update File:'));
    expect(text, contains('既存本文を消す'));
  });

  test('編集したルールファイルを送信文に使う', () async {
    final root = await Directory.systemTemp.createTemp('novel_rules_load_');
    addTearDown(() => root.delete(recursive: true));
    await CodingNovelAgentRules.ensure(root.path);
    final reader = File(
      '${root.path}/${CodingNovelAgentRules.relativeDir}/reader.md',
    );
    await reader.writeAsString('呼称の揺れだけを見る\n');
    final text = codingAssistNovelAssistPrompt(
      '',
      action: CodingPromptAction.novelReader,
      workspaceRoot: root.path,
    );
    expect(text, contains('呼称の揺れだけを見る'));
    expect(text, isNot(contains('視点や人称の急な揺れ')));
  });

  test('小説の＋は同時に一つ。入力が空でも送信できる', () {
    final toggle = CodingPromptAction.toggleApplied(
      current: const [CodingPromptAction.novelTypo],
      action: CodingPromptAction.novelGhostwrite,
    );
    expect(toggle.applied, [CodingPromptAction.novelGhostwrite]);
    expect(toggle.removed, contains(CodingPromptAction.novelTypo));
    expect(CodingPromptAction.skipsFlutterVerify(toggle.applied), isTrue);
    const state = CodingAssistState(
      isLoading: false,
      workspaceRoot: '/tmp/novel',
      appliedPromptActions: [CodingPromptAction.novelSynopsis],
    );
    expect(state.canSend, isTrue);
  });

  test('調査の完了形は Patch を求めない', () {
    final text = codingFixedPromptCompletion(const [
      CodingPromptAction.novelReader,
    ]);
    expect(text, contains('Patch は禁止'));
    expect(
      codingMayRetryUnclosedPatch(const [CodingPromptAction.novelReader]),
      isFalse,
    );
    expect(
      codingMayRetryUnclosedPatch(const [CodingPromptAction.novelGhostwrite]),
      isTrue,
    );
  });

  test('行動プレビューは空入力と添付を区別する', () {
    final empty = CodingAgentFlow.build(
      const CodingAgentFlowInput(
        actions: [CodingPromptAction.novelTypo],
        draft: '',
      ),
    );
    expect(empty.headline, contains('誤字脱字'));
    expect(empty.notes.join('\n'), contains('対象ファイルがありません'));
    final attached = CodingAgentFlow.build(
      const CodingAgentFlowInput(
        actions: [CodingPromptAction.novelGhostwrite],
        draft: '',
        hasAttachments: true,
      ),
    );
    expect(attached.verdict.writes, CodingFlowWrites.approval);
    expect(attached.notes.join('\n'), contains('入力欄は空です'));
  });
}
