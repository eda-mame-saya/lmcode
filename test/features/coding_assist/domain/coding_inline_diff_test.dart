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

    test('top and bottom edits keep the middle as equal lines', () {
      final middle = [for (var i = 0; i < 30; i++) 'mid$i'];
      final before = ['top', ...middle, 'bottom'].join('\n');
      final after = ['TOP', ...middle, 'BOTTOM'].join('\n');
      final lines = CodingInlineDiff.linesFromBeforeAfter(
        beforeContent: '$before\n',
        afterContent: '$after\n',
      );
      final preview = CodingInlineDiff.changePreview(lines);
      expect(preview.deletedLines, ['top', 'bottom']);
      expect(preview.insertedLines, ['TOP', 'BOTTOM']);
      expect(
        lines.where((e) => e.op == CodingInlineDiffOp.equal).length,
        30,
      );
      final hunks = CodingInlineDiff.hunksFromLines(lines);
      expect(hunks.length, 2);
      expect(hunks[0].deletedLines, ['top']);
      expect(hunks[0].insertedLines, ['TOP']);
      expect(hunks[0].beforeStart, 1);
      expect(hunks[1].deletedLines, ['bottom']);
      expect(hunks[1].insertedLines, ['BOTTOM']);
      expect(hunks[1].beforeStart, 32);
      expect(hunks[1].afterStart, 32);
    });

    test('duplicate earlier line does not steal the later edit', () {
      final beforeLines = <String>[
        for (var i = 1; i <= 100; i++) 'unique-$i',
      ];
      beforeLines[59] = 'same-wording';
      beforeLines[87] = 'same-wording';
      beforeLines[88] = 'line-89-old';
      final afterLines = [...beforeLines];
      afterLines[87] = 'line-88-new';
      afterLines[88] = 'line-89-new';
      final hunks = CodingInlineDiff.hunks(
        beforeContent: '${beforeLines.join('\n')}\n',
        afterContent: '${afterLines.join('\n')}\n',
      );
      expect(hunks, hasLength(1));
      expect(hunks.single.beforeStart, 88);
      expect(hunks.single.beforeEnd, 89);
      expect(hunks.single.afterStart, 88);
      expect(hunks.single.afterEnd, 89);
      expect(hunks.single.deletedLines, ['same-wording', 'line-89-old']);
      expect(hunks.single.insertedLines, ['line-88-new', 'line-89-new']);

      final undone = CodingInlineDiff.resolveHunk(
        beforeContent: '${beforeLines.join('\n')}\n',
        afterContent: '${afterLines.join('\n')}\n',
        hunkIndex: 0,
        keep: false,
      )!;
      final restored = undone.afterContent.split('\n');
      expect(restored[59], 'same-wording');
      expect(restored[87], 'same-wording');
      expect(restored[88], 'line-89-old');
    });

    test('separate edits inside the body become separate hunks', () {
      const before = 'a\nb\nc\nd\ne\nf\ng\n';
      const after = 'a\nB\nc\nd\ne\nF\ng\n';
      final hunks = CodingInlineDiff.hunks(
        beforeContent: before,
        afterContent: after,
      );
      expect(hunks.length, 2);
      expect(hunks[0].deletedLines, ['b']);
      expect(hunks[1].insertedLines, ['F']);
    });
  });

  group('CodingInlineDiff.resolveHunk', () {
    const before = 'a\nm1\nm2\nz\n';
    const after = 'A\nm1\nm2\nZ\n';

    test('keep adopts only that hunk into the undo baseline', () {
      final r = CodingInlineDiff.resolveHunk(
        beforeContent: before,
        afterContent: after,
        hunkIndex: 0,
        keep: true,
      )!;
      expect(r.beforeContent, 'A\nm1\nm2\nz\n');
      expect(r.afterContent, after);
      expect(r.remainingHunks, 1);
    });

    test('undo reverts only that hunk in the current content', () {
      final r = CodingInlineDiff.resolveHunk(
        beforeContent: before,
        afterContent: after,
        hunkIndex: 1,
        keep: false,
      )!;
      expect(r.beforeContent, before);
      expect(r.afterContent, 'A\nm1\nm2\nz\n');
      expect(r.remainingHunks, 1);
    });

    test('resolving every hunk leaves no remaining diff', () {
      var b = before;
      var a = after;
      final first = CodingInlineDiff.resolveHunk(
        beforeContent: b,
        afterContent: a,
        hunkIndex: 0,
        keep: true,
      )!;
      b = first.beforeContent;
      a = first.afterContent;
      final second = CodingInlineDiff.resolveHunk(
        beforeContent: b,
        afterContent: a,
        hunkIndex: 0,
        keep: false,
      )!;
      expect(second.remainingHunks, 0);
      expect(second.afterContent, 'A\nm1\nm2\nz\n');
      expect(second.beforeContent, second.afterContent);
    });

    test('unknown hunk returns null', () {
      expect(
        CodingInlineDiff.resolveHunk(
          beforeContent: before,
          afterContent: after,
          hunkIndex: 9,
          keep: true,
        ),
        isNull,
      );
    });
  });
}
