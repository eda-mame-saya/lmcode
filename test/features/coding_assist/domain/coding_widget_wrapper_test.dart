import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_widget_wrapper.dart';

void main() {
  const center = CodingWidgetWrapSpec(name: 'Center');
  const column = CodingWidgetWrapSpec(name: 'Column', multi: true);
  const padding = CodingWidgetWrapSpec(
    name: 'Padding',
    args: ['padding: const EdgeInsets.all(8)'],
  );

  group('wrap', () {
    test('単一行を child で包み、閉じ括弧も付く', () {
      final out = CodingWidgetWrapper.wrap(
        source: "Text('a')",
        spec: center,
        baseIndent: '    ',
        unit: '  ',
      );
      expect(out, "Center(\n      child: Text('a'),\n    )");
    });

    test('複数行は 2 行目以降を 1 段ずらす', () {
      final out = CodingWidgetWrapper.wrap(
        source: "Text(\n  'a',\n)",
        spec: padding,
        baseIndent: '',
        unit: '  ',
      );
      expect(
        out,
        "Padding(\n"
        "  padding: const EdgeInsets.all(8),\n"
        "  child: Text(\n"
        "    'a',\n"
        "  ),\n"
        ")",
      );
    });

    test('children 系は [ ] で包む', () {
      final out = CodingWidgetWrapper.wrap(
        source: "Text('a')",
        spec: column,
        baseIndent: '',
        unit: '  ',
      );
      expect(out, "Column(\n  children: [\n    Text('a'),\n  ],\n)");
    });
  });

  group('findWidgetAt', () {
    const src = '''
Widget build(BuildContext context) {
  return Padding(
    padding: const EdgeInsets.all(8),
    child: const Text('a (b)'),
  );
}''';

    String pick(int caret) {
      final r = CodingWidgetWrapper.findWidgetAt(src, caret)!;
      return src.substring(r.start, r.end);
    }

    test('最も内側の Widget（const 込み）', () {
      expect(pick(src.indexOf("'a (b)'")), "const Text('a (b)')");
    });

    test('値オブジェクトは対象にせず外側の Widget', () {
      expect(pick(src.indexOf('all(8)')), startsWith('Padding('));
    });

    test('メソッド呼び出しや無関係な位置は null', () {
      expect(CodingWidgetWrapper.findWidgetAt(src, 5), isNull);
    });
  });

  test('trimSelection は前後の空白と末尾カンマを外す', () {
    const t = "  Text('a'),\n";
    final r = CodingWidgetWrapper.trimSelection(t, 0, t.length)!;
    expect(t.substring(r.start, r.end), "Text('a')");
  });

  test('ラップ結果の括弧が釣り合う', () {
    final out = CodingWidgetWrapper.wrap(
      source: "Row(children: [Text('x)')])",
      spec: column,
      baseIndent: '  ',
      unit: '    ',
    );
    final r = CodingWidgetWrapper.findWidgetAt(out, 2)!;
    expect(r.end, out.length);
  });
}
