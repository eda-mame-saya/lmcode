import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/generative_ai/presentation/coding_llm_startup_screen.dart';
import 'package:lmcode/theme.dart';

void main() {
  testWidgets('モデル読込待ちは残り秒数を出す', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppLightTheme(),
        home: const CodingLlmStartupScreen(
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
        home: const CodingLlmStartupScreen(status: '起動しています…'),
      ),
    );

    expect(find.text('起動しています…'), findsOneWidget);
    expect(find.textContaining('残り'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
