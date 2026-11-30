import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch.dart';

CodingProposedPatch _patch(String diff, {bool add = false}) =>
    CodingProposedPatch(
      id: 'p',
      relativePath: 'README.md',
      rawDiff: diff,
      isAddFile: add,
    );

const _readme = '''
### 2. ビジュアルバーの仕様
*   **色の定義**:
    *   赤 (Red): 0% 〜 25%
    *   黄 (Yellow): 25% 〜 50%
    *   緑 (Green): 50% 〜 75%
    *   青 (Blue): 75% 〜 100%
*   **列の数**: 5行 × 4列（または 4行 × 5列）の構成

### 3. 通知機能
*   **半分経過時の通知**:
    *   「半分経過した瞬間」に通知を出す
    *   通知の内容
        * 「タイマー半分経過（残り時間）」
    *   通知の表示タイミング
        * タイマーが動いている時のみ
''';

// モデルが `*   ` を `* ` に詰めて書いた Patch。
const _colorPatch = '''
*** Update File: README.md
@@
 ### 2. ビジュアルバーの仕様
 * **色の定義**:
-    * 赤 (Red): 0% 〜 25%
-    * 黄 (Yellow): 25% 〜 50%
-    * 緑 (Green): 50% 〜 75%
-    * 青 (Blue): 75% 〜 100%
+    * 青 (Blue): 75% 〜 100%
+    * 緑 (Green): 50% 〜 75%
+    * 黄 (Yellow): 25% 〜 50%
+    * 赤 (Red): 0% 〜 25%
 * **列の数**: 5行 × 4列（または 4行 × 5列）の構成
''';

// 同じ内容がすでに反映済みの通知の Patch（空白は詰めて書いてある）。
const _notifyPatch = '''
*** Update File: README.md
@@
 ### 3. 通知機能
 * **半分経過時の通知**:
-    * 「半分経過した瞬間」に通知を出す
-    * 通知の内容
-        * 「タイマー半分経過（N分）」
+    * 「半分経過した瞬間」に通知を出す
+    * 通知の内容
+        * 「タイマー半分経過（残り時間）」
     * 通知の表示タイミング
         * タイマーが動いている時のみ
''';

void main() {
  group('空白を詰めて書かれた Patch', () {
    test('行内の空白がちがっても、一意に当たれば適用する', () {
      final result = CodingPatchApplier.applyDetailed(
        baseContent: _readme,
        patch: _patch(_colorPatch),
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      final lines = result.content!.split('\n');
      final i = lines.indexOf('*   **色の定義**:');
      expect(i, greaterThanOrEqualTo(0), reason: '文脈行は原文のまま残る');
      expect(lines[i + 1], '    *   青 (Blue): 75% 〜 100%');
      expect(lines[i + 2], '    *   緑 (Green): 50% 〜 75%');
      expect(lines[i + 3], '    *   黄 (Yellow): 25% 〜 50%');
      expect(lines[i + 4], '    *   赤 (Red): 0% 〜 25%');
      expect(lines[i + 5], '*   **列の数**: 5行 × 4列（または 4行 × 5列）の構成');
    });

    test('複数箇所に一致するときは適用しない', () {
      const base = '''
* a
  x
* b
  x
''';
      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: _patch('''
*** Update File: README.md
@@
-x
+y
'''),
      );
      expect(result.status, CodingPatchApplyStatus.failed);
    });
  });

  group('isAlreadyApplied', () {
    test('通知の変更は、反映済みの本文では true', () {
      // 通知は反映済み、空白は元のまま。
      expect(
        CodingPatchApplier.isAlreadyApplied(
          baseContent: _readme,
          patch: _patch(_notifyPatch),
        ),
        isTrue,
      );
    });

    test('未反映の本文では false', () {
      final before = _readme.replaceAll('（残り時間）', '（N分）');
      expect(
        CodingPatchApplier.isAlreadyApplied(
          baseContent: before,
          patch: _patch(_notifyPatch),
        ),
        isFalse,
      );
    });

    test('純粋な削除と Add File は判定しない', () {
      expect(
        CodingPatchApplier.isAlreadyApplied(
          baseContent: _readme,
          patch: _patch('''
*** Update File: README.md
@@
-無い行
'''),
        ),
        isFalse,
      );
      expect(
        CodingPatchApplier.isAlreadyApplied(
          baseContent: _readme,
          patch: _patch('*** Add File: a.md\n+x\n', add: true),
        ),
        isFalse,
      );
    });
  });

  group('diagnoseFailure', () {
    CodingPatchFailure? diagnose(String base, String diff) =>
        CodingPatchApplier.diagnoseFailure(
          baseContent: base,
          patch: _patch('*** Update File: README.md\n@@\n$diff'),
        );

    test('変更行が無い', () {
      final f = diagnose('a\nb\n', ' a\n b\n');
      expect(f?.kind, CodingPatchFailureKind.noChanges);
      expect(f?.detail, contains('- 行も + 行もありません'));
    });

    test('行が現状に無い', () {
      final f = diagnose('a\nb\n', '-存在しない行\n+c\n');
      expect(f?.kind, CodingPatchFailureKind.linesMissing);
      expect(f?.detail, contains('「存在しない行」'));
      expect(f?.summary, contains('現状に無い'));
    });

    test('複数箇所に一致して位置が決まらない', () {
      final f = diagnose('a\nb\nx\na\nb\n', '-a\n-b\n+c\n');
      expect(f?.kind, CodingPatchFailureKind.ambiguous);
      expect(f?.summary, contains('2 か所'));
    });

    test('各行は現状にあるが連続していない', () {
      final f = diagnose('b\nx\nc\n', '-b\n-c\n+d\n');
      expect(f?.kind, CodingPatchFailureKind.notContiguous);
    });

    test('+ だけで文脈行が無い', () {
      final f = diagnose('a\nb\n', '+only\n');
      expect(f?.kind, CodingPatchFailureKind.noContext);
    });

    test('適用できる Patch と Add File は null', () {
      expect(diagnose('a\nb\n', ' a\n-b\n+c\n'), isNull);
      expect(
        CodingPatchApplier.diagnoseFailure(
          baseContent: '',
          patch: _patch('*** Add File: a.md\n+x\n', add: true),
        ),
        isNull,
      );
    });
  });
}
