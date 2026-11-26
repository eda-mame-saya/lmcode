import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_patch.dart';

void main() {
  group('CodingPatchApplier.highlightRangeAfterApply', () {
    test('replaces a middle block', () {
      const before = 'a\nb\nc\nd\n';
      const after = 'a\nB\nC\nd\n';
      final range = CodingPatchApplier.highlightRangeAfterApply(
        beforeContent: before,
        afterContent: after,
      );
      expect(range, isNotNull);
      expect(range!.start, 2);
      expect(range.end, 3);
    });

    test('insert-only in the middle', () {
      const before = 'a\nc\n';
      const after = 'a\nb\nc\n';
      final range = CodingPatchApplier.highlightRangeAfterApply(
        beforeContent: before,
        afterContent: after,
      );
      expect(range, isNotNull);
      expect(range!.start, 2);
      expect(range.end, 2);
    });

    test('delete-only leaves a caret line', () {
      const before = 'a\nb\nc\n';
      const after = 'a\nc\n';
      final range = CodingPatchApplier.highlightRangeAfterApply(
        beforeContent: before,
        afterContent: after,
      );
      expect(range, isNotNull);
      expect(range!.start, 2);
      expect(range.end, 2);
    });

    test('identical content returns null', () {
      const text = 'a\nb\n';
      expect(
        CodingPatchApplier.highlightRangeAfterApply(
          beforeContent: text,
          afterContent: text,
        ),
        isNull,
      );
    });
  });

  group('CodingProposedPatch staged json', () {
    test('round-trips staged fields', () {
      const patch = CodingProposedPatch(
        id: 'p1',
        relativePath: 'lib/a.dart',
        rawDiff: '-a\n+b\n',
        status: CodingPatchStatus.staged,
        stagedBeforeContent: 'a\n',
        stagedAfterContent: 'b\n',
        stagedHighlightStart: 1,
        stagedHighlightEnd: 1,
      );
      final restored = CodingProposedPatch.fromJson(patch.toJson());
      expect(restored.status, CodingPatchStatus.staged);
      expect(restored.stagedBeforeContent, 'a\n');
      expect(restored.stagedAfterContent, 'b\n');
      expect(restored.stagedHighlightStart, 1);
      expect(restored.stagedHighlightEnd, 1);
      expect(restored.isStaged, isTrue);
    });
  });
}
