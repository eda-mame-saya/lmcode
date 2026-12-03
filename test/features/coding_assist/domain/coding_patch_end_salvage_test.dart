import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_fence_parser.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch.dart';
import 'package:lmcode/features/coding_assist/domain/coding_prompt_action.dart';

/// End 忘れ救済と propose_patch からのカード化。
void main() {
  group('trailing open Patch salvage', () {
    test('End が無くても Update と -/+ があればカード化する', () {
      const reply = '''
変更します。
*** Begin Patch
*** Update File: lib/a.dart
@@
 void f() {
-  old();
+  neu();
 }
''';
      expect(CodingFenceParser.canSalvageTrailingOpenPatch(reply), isTrue);
      expect(codingReplyHasUnclosedPatch(reply), isTrue);
      expect(codingReplyHasBrokenPatchFormat(reply), isFalse);
      final parsed = CodingFenceParser.parse(reply);
      expect(parsed.patches, hasLength(1));
      expect(parsed.patches.single.relativePath, 'lib/a.dart');
      expect(parsed.displayText, isNot(contains('*** Begin Patch')));
    });

    test('見出しの無い未閉じは救済せず壊れた形式のまま', () {
      const reply = '''
*** Begin Patch
@@
-old
+new
''';
      expect(CodingFenceParser.canSalvageTrailingOpenPatch(reply), isFalse);
      expect(codingReplyHasBrokenPatchFormat(reply), isTrue);
      expect(CodingFenceParser.parse(reply).patches, isEmpty);
    });

    test('閉じた Patch のあとの未閉じも救済する', () {
      const reply = '''
*** Begin Patch
*** Update File: lib/a.dart
@@
-a
+b
*** End Patch

*** Begin Patch
*** Update File: lib/b.dart
@@
-c
+d
''';
      final parsed = CodingFenceParser.parse(reply);
      expect(parsed.patches, hasLength(2));
      expect(parsed.patches.map((p) => p.relativePath).toList(), [
        'lib/a.dart',
        'lib/b.dart',
      ]);
    });
  });

  group('propose_patch tool', () {
    test('args.input からカード化し調査ツール一覧には載せない', () {
      const reply = '''
```tool
{"name":"propose_patch","args":{"input":"*** Begin Patch\\n*** Update File: lib/a.dart\\n@@\\n-old\\n+new\\n*** End Patch"}}
```
''';
      final parsed = CodingFenceParser.parse(reply);
      expect(parsed.toolCalls, isEmpty);
      expect(parsed.patches, hasLength(1));
      expect(parsed.patches.single.relativePath, 'lib/a.dart');
      expect(parsed.displayText, contains('propose_patch'));
    });

    test('End 忘れの input でも救済できる', () {
      final patches = CodingFenceParser.patchesFromProposePatchArgs({
        'input':
            '*** Begin Patch\n'
            '*** Add File: lib/new.dart\n'
            '@@\n'
            '+hello\n',
      });
      expect(patches, hasLength(1));
      expect(patches.single.isAddFile, isTrue);
    });
  });

  group('codingReplyMissesFixedPrompt', () {
    test('救済できる End 忘れは成果物ありとみなす', () {
      const reply = '''
*** Begin Patch
*** Update File: lib/a.dart
@@
-old
+new
''';
      expect(
        codingReplyMissesFixedPrompt(reply, const [
          CodingPromptAction.expectFixProposal,
        ]),
        isFalse,
      );
    });
  });

  group('自動適用のカード案内', () {
    test('パッチだけの案内を、カード操作の文にしない', () {
      const raw = '変更案を提案しました（下のカードから適用／却下できます）';
      expect(CodingFenceParser.displayWithoutApplyCards(raw), '変更を自動適用します');
    });

    test('omitCard は保存して戻る', () {
      const patch = CodingProposedPatch(
        id: 'p1',
        relativePath: 'lib/a.dart',
        rawDiff: '*** Update File: lib/a.dart',
        omitCard: true,
      );
      final restored = CodingProposedPatch.fromJson(patch.toJson());
      expect(restored.omitCard, isTrue);
      expect(restored.copyWith(omitCard: false).omitCard, isFalse);
    });
  });
}
