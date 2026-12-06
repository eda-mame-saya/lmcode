import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_terminal_shell.dart';

void main() {
  group('Agent 貼り付け', () {
    test('選択があればその範囲、無ければ表示全体', () {
      expect(
        CodingTerminalShell.agentPaste(
          sourceLabel: 'ターミナル',
          selectedText: 'error: failed',
          bufferText: 'full log',
        ),
        '【ターミナル・選択範囲】\nerror: failed',
      );
      expect(
        CodingTerminalShell.agentPaste(
          sourceLabel: 'シリアル',
          selectedText: null,
          bufferText: 'boot ok',
        ),
        '【シリアル・出力】\nboot ok',
      );
    });

    test('空は貼らない。改行は揃える。長い出力は末尾だけ', () {
      expect(
        CodingTerminalShell.agentPaste(
          sourceLabel: 'ターミナル',
          selectedText: '   ',
          bufferText: '  \n',
        ),
        isNull,
      );
      expect(
        CodingTerminalShell.agentPaste(
          sourceLabel: 'シリアル',
          selectedText: null,
          bufferText: 'a\r\nb',
        ),
        '【シリアル・出力】\na\nb',
      );
      expect(
        CodingTerminalShell.agentPaste(
          sourceLabel: 'ターミナル',
          selectedText: null,
          bufferText: 'abcdef',
          maxChars: 3,
        ),
        '【ターミナル・出力】\n（末尾 3 文字）\ndef',
      );
    });
  });
}
