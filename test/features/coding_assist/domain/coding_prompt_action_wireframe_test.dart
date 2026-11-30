import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_prompt_action.dart';

void main() {
  group('罫線でUIを考える の排他', () {
    test('簡潔・選択範囲付与とは併用できる', () {
      var toggle = CodingPromptAction.toggleApplied(
        current: const [CodingPromptAction.concise],
        action: CodingPromptAction.wireframeUi,
      );
      expect(toggle.applied, contains(CodingPromptAction.concise));
      expect(toggle.applied, contains(CodingPromptAction.wireframeUi));
      toggle = CodingPromptAction.toggleApplied(
        current: toggle.applied,
        action: CodingPromptAction.attachSelection,
      );
      expect(toggle.applied, contains(CodingPromptAction.wireframeUi));
      expect(toggle.removed, isEmpty);
    });

    test('ソース提案を期待は、後から押した方が残る', () {
      var toggle = CodingPromptAction.toggleApplied(
        current: const [CodingPromptAction.expectFileOutput],
        action: CodingPromptAction.wireframeUi,
      );
      expect(toggle.applied, [CodingPromptAction.wireframeUi]);
      expect(toggle.removed, [CodingPromptAction.expectFileOutput]);

      toggle = CodingPromptAction.toggleApplied(
        current: toggle.applied,
        action: CodingPromptAction.expectFixProposal,
      );
      expect(toggle.applied, [CodingPromptAction.expectFixProposal]);
      expect(toggle.removed, [CodingPromptAction.wireframeUi]);
    });

    test('テストを実行とも併用できず、検証は走らせない', () {
      final toggle = CodingPromptAction.toggleApplied(
        current: const [CodingPromptAction.runFlutterVerify],
        action: CodingPromptAction.wireframeUi,
      );
      expect(toggle.applied, [CodingPromptAction.wireframeUi]);
      expect(CodingPromptAction.skipsFlutterVerify(toggle.applied), isTrue);
    });
  });
}
