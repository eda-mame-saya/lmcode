import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/generative_ai/presentation/coding_llm_startup_screen.dart';
import 'package:lmcode/theme.dart';

void main() {
  testWidgets('選択フェーズは起動／スキップの2ボタン', (tester) async {
    var started = false;
    var skipped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppLightTheme(),
        home: CodingLlmStartupScreen(
          phase: CodingLlmStartupPhase.choose,
          status: '',
          onStartWithLlm: () => started = true,
          onOpenWithoutLlm: () => skipped = true,
        ),
      ),
    );

    expect(find.text('ローカル LLM を起動しますか？'), findsOneWidget);
    expect(find.text('ローカルLLMを起動して開く'), findsOneWidget);
    expect(find.text('起動せずに開く'), findsOneWidget);
    expect(find.textContaining('残り'), findsNothing);

    await tester.tap(find.text('ローカルLLMを起動して開く'));
    await tester.pump();
    expect(started, isTrue);

    await tester.tap(find.text('起動せずに開く'));
    await tester.pump();
    expect(skipped, isTrue);
  });

  testWidgets('モデル読込待ちは残り秒数を出す', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppLightTheme(),
        home: const CodingLlmStartupScreen(
          phase: CodingLlmStartupPhase.waiting,
          status: 'llama-server の準備を待っています（モデル読込）…',
          remaining: Duration(seconds: 180),
          total: Duration(seconds: 180),
        ),
      ),
    );

    expect(find.text('残り 180 秒'), findsOneWidget);
    expect(
      find.text('llama-server の準備を待っています（モデル読込）…'),
      findsOneWidget,
    );
    expect(find.text('0 になると起動を打ち切り、アプリを開きます。'), findsOneWidget);
  });

  testWidgets('ヘルス待ちの前はスピナーだけ', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppLightTheme(),
        home: const CodingLlmStartupScreen(
          phase: CodingLlmStartupPhase.waiting,
          status: '起動しています…',
        ),
      ),
    );

    expect(find.text('起動しています…'), findsOneWidget);
    expect(find.textContaining('残り'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
