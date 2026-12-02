// SPDX-License-Identifier: Apache-2.0
//
// packages/re_editor の独自修正（LMCODE-PATCH re_editor-ime-macos）の回帰テスト。
// macOS の日本語 IME で文節変換中に未確定文字が二重になる問題。
// kIsMacOS は初回参照時に確定するため、このファイルは macOS 固定で動かす。
// 詳細: document/基本設計/16_依存ライブラリ独自修正_保守方針.md
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';

TextEditingValue _marked(
  String text, {
  required int composingEnd,
  required int selStart,
  required int selEnd,
}) {
  return TextEditingValue(
    text: text,
    selection: TextSelection(baseOffset: selStart, extentOffset: selEnd),
    composing: TextRange(start: 0, end: composingEnd),
  );
}

void main() {
  // テスト本体の終了時にオーバーライドが残ると不変条件違反になるため、
  // 本体を try/finally で包んで必ず解除する。
  void macTest(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await body(tester);
        // カーソル点滅・補完の遅延タイマーを消化してから破棄する。
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 200));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  Future<CodeLineEditingController> pumpEditor(WidgetTester tester) async {
    final controller = CodeLineEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CodeEditor(controller: controller, autofocus: true),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byType(CodeEditor));
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isTrue);
    return controller;
  }

  macTest('文節変換中に未確定文字の後半が二重にならない', (tester) async {
    final controller = await pumpEditor(tester);

    // 入力中: たいへんながらく
    tester.testTextInput.updateEditingValue(
      _marked('たいへんながらく', composingEnd: 8, selStart: 8, selEnd: 8),
    );
    await tester.pump();
    expect(controller.text, 'たいへんながらく');

    // スペース: 先頭文節「大変」が選択され、全体が未確定のまま
    tester.testTextInput.updateEditingValue(
      _marked('大変ながらく', composingEnd: 6, selStart: 0, selEnd: 2),
    );
    await tester.pump();
    expect(controller.text, '大変ながらく');

    // 候補を切り替え（選択が空でない状態からの更新）
    tester.testTextInput.updateEditingValue(
      _marked('大辺ながらく', composingEnd: 6, selStart: 0, selEnd: 2),
    );
    await tester.pump();
    expect(controller.text, '大辺ながらく');
    expect(controller.isComposing, isTrue);

    // 確定
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '大辺ながらく',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    await tester.pump();
    expect(controller.text, '大辺ながらく');
    expect(controller.isComposing, isFalse);
  });

  macTest('通常の英数字入力が反映される', (tester) async {
    final controller = await pumpEditor(tester);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'abc',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    await tester.pump();
    expect(controller.text, 'abc');
  });
}
