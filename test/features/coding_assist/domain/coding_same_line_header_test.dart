import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_agent_tools.dart';
import 'package:lmcode/features/coding_assist/domain/coding_fence_parser.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch_prompt.dart';

/// 小さいモデルが `*** Begin Patch *** Update File: パス` と1行に書いてもカードにする。
void main() {
  group('Begin Patch と見出しが同じ行', () {
    const sameLine = '''
説明です。

【A】既存の修正（文脈行＋-／+）:

*** Begin Patch *** Update File: lib/a.dart
@@
 void f() {
-  old();
+  next();
 }
*** End Patch

*** Begin Patch *** Add File: lib/b.dart
@@
+line1
+line2
*** End Patch
''';

    test('閉じた Patch が2枚ともカードになる', () {
      final patches = CodingFenceParser.parse(sameLine).patches;
      expect(patches, hasLength(2));
      expect(patches[0].relativePath, 'lib/a.dart');
      expect(patches[0].isAddFile, isFalse);
      expect(patches[0].oldSnippet, contains('old();'));
      expect(patches[0].newSnippet, contains('next();'));
      expect(patches[1].relativePath, 'lib/b.dart');
      expect(patches[1].isAddFile, isTrue);
    });

    test('見出し落ちとは数えず、壊れた形式にもしない', () {
      expect(CodingFenceParser.headerlessClosedPatchCount(sameLine), 0);
      expect(codingReplyHasHeaderlessPatch(sameLine), isFalse);
      expect(codingReplyHasBrokenPatchFormat(sameLine), isFalse);
    });

    test('End 忘れの末尾でも救済してカードにする', () {
      const reply = '''
*** Begin Patch *** Update File: lib/a.dart
@@
 void f() {
-  old();
+  next();
 }
''';
      expect(CodingFenceParser.canSalvageTrailingOpenPatch(reply), isTrue);
      final patches = CodingFenceParser.parse(reply).patches;
      expect(patches, hasLength(1));
      expect(patches.single.relativePath, 'lib/a.dart');
    });

    test('従来の改行ありの形は変わらない', () {
      const reply = '''
*** Begin Patch
*** Update File: lib/a.dart
@@
-old
+new
*** End Patch
''';
      expect(CodingFenceParser.parse(reply).patches, hasLength(1));
    });

    test('見出し以外の文字が続く Begin 行は、従来どおり読まない', () {
      const reply = '''
*** Begin Patch 変更します
@@
-old
+new
*** End Patch
''';
      expect(CodingFenceParser.parse(reply).patches, isEmpty);
    });
  });

  group('Patch の規則に、同じ行に続けないことがある', () {
    test('枠の規則と確認項目', () {
      final rules = CodingPatchPrompt.rules();
      expect(rules, contains('`*** Begin Patch` は1行だけで書く'));
      expect(rules, contains('見本の【A】【B】などの見出し行は書かない'));
      expect(
        CodingPatchPrompt.checkItems().first,
        contains('と同じ行に見出しを続けている'),
      );
    });
  });
}
