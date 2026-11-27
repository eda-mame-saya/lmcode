import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_lsp_snippet.dart';

void main() {
  CodingLspSnippet parse(String s) => CodingLspSnippetParser.parse(s);

  test('child: ${0}, はカンマの左（": " の直後）にキャレット', () {
    final s = parse('child: \${0},');
    expect(s.text, 'child: ,');
    expect(s.cursorOffset, 'child: '.length);
  });

  test('child: \$0, も末尾のカンマを消さない', () {
    final s = parse(r'child: $0,');
    expect(s.text, 'child: ,');
    expect(s.cursorOffset, 7);
  });

  test('\$1 のみなら最初のタブストップへ', () {
    final s = parse(r'child: $1,');
    expect(s.text, 'child: ,');
    expect(s.cursorOffset, 7);
  });

  test('\$0 があれば \$1 より優先', () {
    final s = parse(r'foo(${1:a}, $0)');
    expect(s.text, 'foo(a, )');
    expect(s.cursorOffset, 7);
  });

  test('プレースホルダの既定値は残す（旧実装は消していた）', () {
    final s = parse(r'Text(${1:data})');
    expect(s.text, 'Text(data)');
    expect(s.cursorOffset, 5);
  });

  test('タブストップが無ければ末尾', () {
    final s = parse('Foo()');
    expect(s.text, 'Foo()');
    expect(s.cursorOffset, 5);
  });

  test('選択肢は先頭、エスケープと変数', () {
    expect(parse(r'${1|a,b|}x').text, 'ax');
    expect(parse(r'cost \$5').text, r'cost $5');
    expect(parse(r'$TM_FILENAME!').text, '!');
    expect(parse(r'${TM_FILENAME:def}!').text, 'def!');
  });

  test('入れ子のプレースホルダ', () {
    final s = parse(r'a(${1:b(${2:c})}, $0)');
    expect(s.text, 'a(b(c), )');
    expect(s.cursorOffset, 8);
  });

  test('hasTabStop は本文の \$identifier を見ない', () {
    expect(CodingLspSnippetParser.hasTabStop(r'$foo'), isFalse);
    expect(CodingLspSnippetParser.hasTabStop(r'a $1'), isTrue);
    expect(CodingLspSnippetParser.hasTabStop(r'${2:x}'), isTrue);
  });
}
