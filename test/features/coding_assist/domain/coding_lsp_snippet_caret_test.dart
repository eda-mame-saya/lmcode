import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_lsp_snippet.dart';
import 'package:re_editor/re_editor.dart';

/// re_editor 0.10.0 の確定処理（_code_editable.dart onAutocomplete）と同じ手順で適用する。
CodeLineEditingController _confirm({
  required String line,
  required String input,
  required String snippet,
}) {
  final parsed = CodingLspSnippetParser.parse(snippet);
  final cursor = CodingLspSnippetParser.editorSafeCursor(
    parsed.text,
    parsed.cursorOffset,
  );
  final prompt = CodeFieldPrompt(
    word: parsed.text,
    type: '',
    customAutocomplete: cursor == null
        ? null
        : CodeAutocompleteResult(
            input: input,
            word: parsed.text,
            selection: TextSelection.collapsed(offset: cursor),
          ),
  );
  final controller = CodeLineEditingController.fromText(line);
  controller.selection = CodeLineSelection.collapsed(
    index: 0,
    offset: line.length,
  );
  final value = CodeAutocompleteEditingValue(
    input: input,
    prompts: [prompt],
    index: 0,
  ).autocomplete;
  final selection = controller.selection;
  controller.replaceSelection(
    value.word,
    selection.copyWith(baseOffset: selection.baseOffset - value.input.length),
  );
  controller.selection = selection.copyWith(
    baseOffset: selection.baseOffset + value.selection.baseOffset,
    extentOffset: selection.extentOffset + value.selection.extentOffset,
  );
  return controller;
}

void _expectCaretInsideLine(CodeLineEditingController c) {
  final sel = c.selection;
  final lineText = c.codeLines[sel.extentIndex].text;
  expect(sel.extentOffset, inInclusiveRange(0, lineText.length));
  expect(sel.baseOffset, inInclusiveRange(0, lineText.length));
}

void main() {
  test('複数行スニペット（\$0 が 2 行目）でもキャレットは元の行に収まる', () {
    final c = _confirm(
      line: '    if',
      input: 'if',
      snippet: 'if (\${1:condition}) {\n  \$0\n}',
    );
    expect(c.text, '    if (condition) {\n  \n}');
    _expectCaretInsideLine(c);
    expect(c.selection.extentIndex, 0);
    expect(c.selection.extentOffset, '    if (condition) {'.length);
  });

  test('タブストップ無しの複数行も語末にせず 1 行目末尾', () {
    final c = _confirm(
      line: 'set',
      input: 'set',
      snippet: 'setState(() {\n});',
    );
    _expectCaretInsideLine(c);
    expect(c.selection.extentOffset, 'setState(() {'.length);
  });

  test('単一行の child: \${0}, はカンマの左', () {
    final c = _confirm(line: '  ch', input: 'ch', snippet: 'child: \${0},');
    expect(c.text, '  child: ,');
    _expectCaretInsideLine(c);
    expect(c.selection.extentOffset, '  child: '.length);
  });

  test('editorSafeCursor: 単一行でカーソル無しは null（既定の語末）', () {
    expect(CodingLspSnippetParser.editorSafeCursor('foo', null), isNull);
    expect(CodingLspSnippetParser.editorSafeCursor('foo', 9), 3);
    expect(CodingLspSnippetParser.editorSafeCursor('a\nb', null), 1);
    expect(CodingLspSnippetParser.editorSafeCursor('a\nb', 3), 1);
  });
}
