import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_inline_diff.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch.dart';

List<int> _changedLines(String before, String after) {
  final a = before.replaceAll('\r\n', '\n').split('\n');
  final b = after.replaceAll('\r\n', '\n').split('\n');
  if (a.isNotEmpty && a.last.isEmpty) a.removeLast();
  if (b.isNotEmpty && b.last.isEmpty) b.removeLast();
  final n = a.length > b.length ? a.length : b.length;
  final out = <int>[];
  for (var i = 0; i < n; i++) {
    final al = i < a.length ? a[i] : null;
    final bl = i < b.length ? b[i] : null;
    if (al != bl) out.add(i + 1);
  }
  return out;
}

String _fileWithDuplicate() {
  final lines = <String>[for (var i = 1; i <= 100; i++) 'unique-$i'];
  lines[59] = 'same-wording';
  lines[87] = 'same-wording';
  lines[88] = 'line-89-old';
  return '${lines.join('\n')}\n';
}

void main() {
  group('duplicate line apply', () {
    test('adjacent pair stays on 88-89 when line 60 matches line 88', () {
      final base = _fileWithDuplicate();
      const patch = CodingProposedPatch(
        id: 'p',
        relativePath: 'lib/a.dart',
        rawDiff: '''
*** Update File: lib/a.dart
@@
-same-wording
-line-89-old
+line-88-new
+line-89-new
''',
      );
      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      expect(_changedLines(base, result.content!), [88, 89]);
      final hunks = CodingInlineDiff.hunks(
        beforeContent: base,
        afterContent: result.content!,
      );
      expect(hunks, hasLength(1));
      expect(hunks.single.afterStart, 88);
      expect(hunks.single.afterEnd, 89);
    });

    test('gapped pair anchors to the later copy, not line 60', () {
      final lines = <String>[for (var i = 1; i <= 100; i++) 'unique-$i'];
      lines[59] = 'same-wording';
      lines[87] = 'same-wording';
      lines[88] = '/* between */';
      lines[89] = 'line-89-old';
      final base = '${lines.join('\n')}\n';
      const patch = CodingProposedPatch(
        id: 'p',
        relativePath: 'lib/a.dart',
        rawDiff: '''
*** Update File: lib/a.dart
@@
-same-wording
-line-89-old
+line-88-new
+line-89-new
''',
      );
      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      expect(_changedLines(base, result.content!), [88, 90]);
      final applied = result.content!.split('\n');
      expect(applied[59], 'same-wording');
      expect(applied[88], '/* between */');
    });

    test('gapped later copy with trailing space beats the earlier exact line', () {
      final lines = <String>[for (var i = 1; i <= 100; i++) 'unique-$i'];
      lines[59] = 'same-wording';
      lines[87] = 'same-wording ';
      lines[88] = '/* between */';
      lines[89] = 'line-89-old';
      final base = '${lines.join('\n')}\n';
      const patch = CodingProposedPatch(
        id: 'p',
        relativePath: 'lib/a.dart',
        rawDiff: '''
*** Update File: lib/a.dart
@@
-same-wording
-line-89-old
+line-88-new
+line-89-new
''',
      );
      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      expect(_changedLines(base, result.content!), [88, 90]);
      final applied = result.content!.split('\n');
      expect(applied[59], 'same-wording');
      expect(applied[87], 'line-88-new');
      expect(applied[89], 'line-89-new');
      final hunks = CodingInlineDiff.hunks(
        beforeContent: base,
        afterContent: result.content!,
      );
      expect(hunks.map((h) => h.afterStart).toList(), [88, 90]);
    });

    test('trailing space on the later copy still beats the earlier exact line', () {
      final lines = <String>[for (var i = 1; i <= 100; i++) 'unique-$i'];
      lines[59] = 'same-wording';
      lines[87] = 'same-wording ';
      lines[88] = 'line-89-old';
      final base = '${lines.join('\n')}\n';
      const patch = CodingProposedPatch(
        id: 'p',
        relativePath: 'lib/a.dart',
        rawDiff: '''
*** Update File: lib/a.dart
@@
-same-wording
-line-89-old
+line-88-new
+line-89-new
''',
      );
      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      expect(_changedLines(base, result.content!), [88, 89]);
      expect(result.content!.split('\n')[59], 'same-wording');
    });

    test('a single duplicated line is not applied to the earlier copy', () {
      final base = _fileWithDuplicate();
      const patch = CodingProposedPatch(
        id: 'p',
        relativePath: 'lib/a.dart',
        rawDiff: '''
*** Update File: lib/a.dart
@@
-same-wording
+line-88-new
''',
      );
      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.failed);
      expect(result.content, isNull);
    });

    test('comment between unique changed lines still applies', () {
      const base = '''
ThemeData(
  // color
  color: Colors.red,
  // surface
  surface: Colors.white,
)
''';
      const patch = CodingProposedPatch(
        id: 'p',
        relativePath: 'lib/a.dart',
        rawDiff: '''
*** Update File: lib/a.dart
@@
-  color: Colors.red,
-  surface: Colors.white,
+  color: Colors.blue,
+  surface: Colors.grey,
''',
      );
      final result = CodingPatchApplier.applyDetailed(
        baseContent: base,
        patch: patch,
      );
      expect(result.status, CodingPatchApplyStatus.applied);
      expect(result.content, contains('color: Colors.blue'));
      expect(result.content, contains('surface: Colors.grey'));
      expect(result.content, contains('// color'));
      expect(result.content, contains('// surface'));
    });
  });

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
