import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch.dart';

void main() {
  group('CodingPatchApplier context hunk (no 置換範囲)', () {
    test('applies update from context lines without replace range', () {
      const base = '''
void caller() {
  doOld();
}
''';
      const patch = CodingProposedPatch(
        id: 'p1',
        relativePath: 'lib/foo.dart',
        rawDiff: '''
*** Update File: lib/foo.dart
@@
 void caller() {
-  doOld();
+  doNew();
 }
''',
      );

      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      expect(result.content, contains('doNew();'));
      expect(result.content, isNot(contains('doOld();')));
      expect(
        CodingPatchApplier.applyReplaceRange(
          baseContent: base,
          patch: patch,
        ),
        isNull,
      );
    });

    test('inserts with surrounding context and without 挿入行', () {
      const base = '''
void existing() {}
''';
      const patch = CodingProposedPatch(
        id: 'p2',
        relativePath: 'lib/foo.dart',
        rawDiff: '''
*** Update File: lib/foo.dart
@@
 void existing() {}
+
+void bar() {
+  doSomething();
+}
''',
      );

      expect(CodingPatchApplier.hasLocatingContext(patch), isTrue);
      expect(CodingPatchApplier.hasInsertLocation(patch), isTrue);

      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      expect(result.content, contains('void bar() {'));
      expect(result.content, contains('void existing() {}'));
    });

    test('bare + only insert has no location without 挿入行', () {
      const patch = CodingProposedPatch(
        id: 'p3',
        relativePath: 'lib/foo.dart',
        rawDiff: '''
*** Update File: lib/foo.dart
@@
+void bar() {
+  doSomething();
+}
''',
      );
      expect(CodingPatchApplier.isInsertOnlyPatch(patch), isTrue);
      expect(CodingPatchApplier.hasLocatingContext(patch), isFalse);
      expect(CodingPatchApplier.hasInsertLocation(patch), isFalse);
    });

    test('bare + only with 挿入行 has location', () {
      const patch = CodingProposedPatch(
        id: 'p4',
        relativePath: 'lib/foo.dart',
        rawDiff: '''
*** Update File: lib/foo.dart
@@
+void bar() {}
''',
        suggestedInsertLine: 42,
      );
      expect(CodingPatchApplier.hasLocatingContext(patch), isFalse);
      expect(CodingPatchApplier.hasInsertLocation(patch), isTrue);
    });
  });
}
