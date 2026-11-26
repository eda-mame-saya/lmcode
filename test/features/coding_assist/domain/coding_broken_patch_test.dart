import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_fence_parser.dart';
import 'package:lmcode/features/coding_assist/domain/coding_prompt_action.dart';

/// 12 §4 A5: 閉じ忘れ／ファイル見出し落ちの Patch をカードにせず、1回書き直させる。
void main() {
  group('CodingFenceParser.headerlessClosedPatchCount', () {
    test('Update／Add 見出しが無い閉じ Patch を数える', () {
      const reply = '''
*** Begin Patch
@@
-old
+new
*** End Patch
''';
      expect(CodingFenceParser.headerlessClosedPatchCount(reply), 1);
      expect(codingReplyHasHeaderlessPatch(reply), isTrue);
      expect(CodingFenceParser.parse(reply).patches, isEmpty);
    });

    test('正しい見出しがあれば 0', () {
      const reply = '''
*** Begin Patch
*** Update File: lib/a.dart
@@
-old
+new
*** End Patch
''';
      expect(CodingFenceParser.headerlessClosedPatchCount(reply), 0);
      expect(codingReplyHasHeaderlessPatch(reply), isFalse);
      expect(CodingFenceParser.parse(reply).patches, hasLength(1));
    });

    test('正しい Patch と見出し落ちが混在しても見出し落ちを数える', () {
      const reply = '''
*** Begin Patch
*** Update File: lib/a.dart
@@
-a
+b
*** End Patch

*** Begin Patch
@@
-x
+y
*** End Patch
''';
      expect(CodingFenceParser.headerlessClosedPatchCount(reply), 1);
      expect(CodingFenceParser.parse(reply).patches, hasLength(1));
    });
  });

  group('codingReplyHasBrokenPatchFormat', () {
    test('救済できない閉じ忘れ・見出し落ちは壊れた形式', () {
      // 見出し無しの未閉じ → 救済不可
      expect(
        codingReplyHasBrokenPatchFormat(
          '*** Begin Patch\n@@\n+x\n',
        ),
        isTrue,
      );
      expect(
        codingReplyHasBrokenPatchFormat(
          '*** Begin Patch\n@@\n+x\n*** End Patch\n',
        ),
        isTrue,
      );
      expect(
        codingReplyHasBrokenPatchFormat(
          '*** Begin Patch\n*** Add File: lib/a.dart\n+x\n*** End Patch\n',
        ),
        isFalse,
      );
    });

    test('Update 付きの末尾未閉じは救済するため壊れた形式にしない', () {
      const unclosed =
          '*** Begin Patch\n*** Update File: lib/a.dart\n+x\n';
      expect(codingReplyHasUnclosedPatch(unclosed), isTrue);
      expect(codingReplyHasBrokenPatchFormat(unclosed), isFalse);
      expect(CodingFenceParser.parse(unclosed).patches, hasLength(1));
    });
  });

  group('書き直し文', () {
    test('見出し落ち向けの文は Update／Add を明示する', () {
      final text = codingHeaderlessPatchRepairMessage(
        requestText: '青にして',
        fixedPrompts: const [CodingPromptAction.expectFixProposal],
      );
      expect(text, startsWith('【アプリ】'));
      expect(text, contains('Update File'));
      expect(text, contains('Add File'));
      expect(text, contains('カードは0件'));
      expect(text, contains('【依頼】'));
      expect(text, contains('青にして'));
    });

    test('壊れた形式の種類で文を切り替える', () {
      // 見出し無しの未閉じは End 向けの書き直し文
      const unclosedNoHeader = '*** Begin Patch\n@@\n+x\n';
      const headerless = '*** Begin Patch\n@@\n+x\n*** End Patch\n';
      expect(
        codingBrokenPatchRepairMessage(reply: unclosedNoHeader),
        contains('End Patch が無いため'),
      );
      expect(
        codingBrokenPatchRepairMessage(reply: headerless),
        contains('Update File: または *** Add File:'),
      );
    });
  });
}
