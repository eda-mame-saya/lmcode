import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_inline_diff.dart';

void main() {
  group('CodingInlineDiff.linesFromBeforeAfter', () {
    test('marks middle replace as delete then insert', () {
      const before = 'a\nold\nc\n';
      const after = 'a\nnew\nc\n';
      final lines = CodingInlineDiff.linesFromBeforeAfter(
        beforeContent: before,
        afterContent: after,
      );
      expect(lines.map((e) => e.op).toList(), [
        CodingInlineDiffOp.equal,
        CodingInlineDiffOp.delete,
        CodingInlineDiffOp.insert,
        CodingInlineDiffOp.equal,
      ]);
      expect(lines[1].text, 'old');
      expect(lines[2].text, 'new');
      expect(lines[1].beforeLine, 2);
      expect(lines[2].afterLine, 2);
      expect(CodingInlineDiff.firstChangeIndex(lines), 1);
    });

    test('insert-only', () {
      const before = 'a\nc\n';
      const after = 'a\nb\nc\n';
      final lines = CodingInlineDiff.linesFromBeforeAfter(
        beforeContent: before,
        afterContent: after,
      );
      expect(lines.map((e) => (e.op, e.text)).toList(), [
        (CodingInlineDiffOp.equal, 'a'),
        (CodingInlineDiffOp.insert, 'b'),
        (CodingInlineDiffOp.equal, 'c'),
      ]);
    });

    test('identical is all equal', () {
      const text = 'a\nb\n';
      final lines = CodingInlineDiff.linesFromBeforeAfter(
        beforeContent: text,
        afterContent: text,
      );
      expect(lines.every((e) => e.op == CodingInlineDiffOp.equal), isTrue);
      expect(CodingInlineDiff.firstChangeIndex(lines), isNull);
    });

    test('collapseUnchanged keeps deletes near the top', () {
      final before = [
        for (var i = 0; i < 40; i++) 'line$i',
        'old',
        for (var i = 41; i < 80; i++) 'line$i',
      ].join('\n');
      final after = [
        for (var i = 0; i < 40; i++) 'line$i',
        'new',
        for (var i = 41; i < 80; i++) 'line$i',
      ].join('\n');
      final full = CodingInlineDiff.linesFromBeforeAfter(
        beforeContent: '$before\n',
        afterContent: '$after\n',
      );
      final collapsed = CodingInlineDiff.collapseUnchanged(
        full,
        contextLines: 2,
      );
      expect(collapsed.length, lessThan(full.length));
      expect(
        collapsed.any((e) => e.op == CodingInlineDiffOp.delete && e.text == 'old'),
        isTrue,
      );
      expect(
        collapsed.any((e) => e.op == CodingInlineDiffOp.insert && e.text == 'new'),
        isTrue,
      );
      final preview = CodingInlineDiff.changePreview(full);
      expect(preview.deletedLines, ['old']);
      expect(preview.insertedLines, ['new']);
    });
  });
}
