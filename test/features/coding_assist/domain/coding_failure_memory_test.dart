import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_auto_loop.dart';
import 'package:lmcode/features/coding_assist/domain/coding_failure_memory.dart';
import 'package:lmcode/features/coding_assist/presentation/prompt/coding_assist_prompts.dart';

const analyzeLog1 = '''
Analyzing app...

  error • The method 'foo' isn't defined for the type 'Bar' • lib/a.dart:12:5 • undefined_method
  error • Undefined name 'baz' • lib/b.dart:3:9 • undefined_identifier
   info • Unused import • lib/a.dart:1:8 • unused_import

3 issues found. (ran in 2.1s)
''';

/// 修正で行がずれ、1件は残り、1件は消え、1件が新しく出た。
const analyzeLog2 = '''
Analyzing app...

  error • The method 'foo' isn't defined for the type 'Bar' • lib/a.dart:15:7 • undefined_method
  error • Missing concrete implementation of 'Base.run' • lib/c.dart:8:7 • non_abstract_class_inherits_abstract_member

2 issues found. (ran in 1.4s)
''';

const testLog = '''
00:01 +0: loading test/widget_test.dart
00:03 +2 -1: test/widget_test.dart: カウンターが増える [E]
  Expected: <2>
    Actual: <1>
  test/widget_test.dart 21:5  main.<fn>
00:03 +2 -1: Some tests failed.
''';

/// 12 §4 A5: 同じ失敗をもう一度起こす操作を、アプリ側で見つけること。
void main() {
  group('codingVerifyErrorFingerprints', () {
    test('analyze の error だけを、行番号に左右されない形で拾う', () {
      expect(codingVerifyErrorFingerprints(analyzeLog1), [
        "undefined_method@lib/a.dart: The method 'foo' isn't defined for the type 'Bar'",
        "undefined_identifier@lib/b.dart: Undefined name 'baz'",
      ]);
    });

    test('行がずれても同じエラーは同じ識別子になる', () {
      final before = codingVerifyErrorFingerprints(analyzeLog1);
      final after = codingVerifyErrorFingerprints(analyzeLog2);
      expect(after.first, before.first);
    });

    test('test の [E] 行は、時刻と件数を除いたテスト名で拾う', () {
      expect(codingVerifyErrorFingerprints(testLog), [
        'test/widget_test.dart: カウンターが増える [E]',
      ]);
    });

    test('コンパイルエラーは行と列を除く', () {
      const log =
          "lib/a.dart:12:5: Error: The getter 'x' isn't defined for the class 'Y'.\n"
          "lib/a.dart:40:9: Error: The getter 'x' isn't defined for the class 'Y'.";
      expect(codingVerifyErrorFingerprints(log), [
        "lib/a.dart: Error: The getter 'x' isn't defined for the class 'Y'.",
      ]);
    });

    test('エラーの無いログは空', () {
      expect(codingVerifyErrorFingerprints('No issues found!'), isEmpty);
    });
  });

  group('codingNormalizeErrorLine', () {
    test('絶対パス・行と列・所要時間を落とす', () {
      expect(
        codingNormalizeErrorLine(
          '/Users/me/work/app/lib/a.dart:12:5: Error: boom (ran in 3.2s)',
        ),
        'lib/a.dart: Error: boom',
      );
    });
  });

  group('CodingFailureMemory: 適用の失敗', () {
    test('同じ Patch を同じ内容のファイルへ出し直したら既出', () {
      final memory = CodingFailureMemory();
      final key = CodingFailureMemory.applyKey(
        path: 'lib/a.dart',
        proposalBody: '-old\n+new',
        baseContent: 'void main() {}\n',
      );
      expect(memory.applyFailedBefore(key), isFalse);
      memory.noteApplyFailure(key);

      final again = CodingFailureMemory.applyKey(
        path: r'lib\a.dart',
        proposalBody: '-old\r\n+new\n',
        baseContent: 'void main() {}\n',
      );
      expect(memory.applyFailedBefore(again), isTrue);
    });

    test('Patch かファイルの内容が変われば別の試行', () {
      final memory = CodingFailureMemory()
        ..noteApplyFailure(
          CodingFailureMemory.applyKey(
            path: 'lib/a.dart',
            proposalBody: '-old\n+new',
            baseContent: 'v1',
          ),
        );

      expect(
        memory.applyFailedBefore(
          CodingFailureMemory.applyKey(
            path: 'lib/a.dart',
            proposalBody: '-old2\n+new',
            baseContent: 'v1',
          ),
        ),
        isFalse,
      );
      expect(
        memory.applyFailedBefore(
          CodingFailureMemory.applyKey(
            path: 'lib/a.dart',
            proposalBody: '-old\n+new',
            baseContent: 'v2',
          ),
        ),
        isFalse,
      );
    });

    test('clear で忘れる（人の送信で周期が変わる）', () {
      final memory = CodingFailureMemory();
      final key = CodingFailureMemory.applyKey(
        path: 'lib/a.dart',
        proposalBody: '+x',
        baseContent: '',
      );
      memory
        ..noteApplyFailure(key)
        ..rememberAnswer('A')
        ..rememberCommand('C')
        ..noteVerifyFailure(commandLabel: 'flutter analyze', log: analyzeLog1)
        ..clear();

      expect(memory.applyFailedBefore(key), isFalse);
      expect(memory.sawAnswer('A'), isFalse);
      expect(memory.sawCommand('C'), isFalse);
      expect(memory.verifyFailures, isEmpty);
    });
  });

  group('CodingFailureMemory: 検証の失敗', () {
    test('初回は履歴を付けない', () {
      final memory = CodingFailureMemory();
      expect(
        memory.verifyHistoryNote(
          commandLabel: 'flutter analyze',
          log: analyzeLog1,
        ),
        isEmpty,
      );
    });

    test('2回目は、直っていないエラーと新しく出たエラーを分けて伝える', () {
      final memory = CodingFailureMemory()
        ..noteVerifyFailure(
          commandLabel: 'flutter analyze',
          log: analyzeLog1,
          changedPaths: const ['lib/a.dart'],
        );

      final note = memory.verifyHistoryNote(
        commandLabel: 'flutter analyze',
        log: analyzeLog2,
        changedPaths: const ['lib/a.dart', 'lib/c.dart'],
      );

      expect(note, startsWith('【これまでの自動修正】'));
      expect(note, contains('- 1回目の検証（flutter analyze）: エラー 2件'));
      expect(note, contains('前回の修正で書いたファイル: lib/a.dart, lib/c.dart'));
      expect(note, contains('【前回の修正でも直っていないエラー】'));
      expect(note, contains("undefined_method@lib/a.dart: The method 'foo'"));
      expect(note, contains('前回と同じ Patch を出さない'));
      expect(note, contains('【前回の修正のあとに出たエラー】'));
      expect(note, contains('non_abstract_class_inherits_abstract_member'));
      // 消えたエラーは「直っていない」に入れない。
      expect(note.contains('undefined_identifier'), isFalse);
    });

    test('前回のエラーが消えたら、前回の修正を取り消させない', () {
      final memory = CodingFailureMemory()
        ..noteVerifyFailure(commandLabel: 'flutter analyze', log: analyzeLog1);

      final note = memory.verifyHistoryNote(
        commandLabel: 'flutter test',
        log: testLog,
        changedPaths: const ['lib/a.dart'],
      );

      expect(note, contains('前回（flutter analyze）のエラーは消えた'));
      expect(note, contains('取り消さず'));
      expect(note.contains('【前回の修正でも直っていないエラー】'), isFalse);
    });

    test('比べるのは直前の失敗。回数は全部並べる', () {
      final memory = CodingFailureMemory()
        ..noteVerifyFailure(commandLabel: 'flutter analyze', log: analyzeLog1)
        ..noteVerifyFailure(commandLabel: 'flutter analyze', log: analyzeLog2);

      final note = memory.verifyHistoryNote(
        commandLabel: 'flutter analyze',
        log: analyzeLog2,
      );

      expect(note, contains('- 1回目の検証'));
      expect(note, contains('- 2回目の検証'));
      expect(note, contains('前回の修正で書いたファイル: （なし）'));
      expect(note, contains('non_abstract_class_inherits_abstract_member'));
      expect(note.contains('【前回の修正のあとに出たエラー】'), isFalse);
    });

    test('直っていないエラーは5件まで。残りは件数', () {
      String log(int count) => [
        for (var i = 0; i < count; i++)
          '  error • Undefined name \'v$i\' • lib/a.dart:${i + 1}:1 • undefined_identifier',
      ].join('\n');
      final memory = CodingFailureMemory()
        ..noteVerifyFailure(commandLabel: 'flutter analyze', log: log(8));

      final note = memory.verifyHistoryNote(
        commandLabel: 'flutter analyze',
        log: log(8),
      );

      expect("Undefined name 'v".allMatches(note).length, 5);
      expect(note, contains('（ほか 3 件）'));
    });
  });

  group('修正依頼への載せ方', () {
    test('履歴は見出しのすぐ下、エラー文言の前に入る', () {
      final prompt = codingAssistAutoVerifyFixPrompt(
        setNumber: 2,
        maxSets: 3,
        commandLabel: 'flutter analyze',
        log: analyzeLog2,
        history: '【これまでの自動修正】\n- 1回目の検証（flutter analyze）: エラー 2件',
      );

      expect(prompt, startsWith('【自動検証 2/3】flutter analyze\n【これまでの自動修正】'));
      final history = prompt.indexOf('【これまでの自動修正】');
      final errors = prompt.indexOf('【エラー文言】');
      final rules = prompt.indexOf('【エラー解析の指示');
      expect(history < errors, isTrue);
      expect(errors < rules, isTrue);
    });

    test('履歴が無ければ従来の形のまま', () {
      final prompt = codingAssistAutoVerifyFixPrompt(
        setNumber: 1,
        maxSets: 3,
        commandLabel: 'flutter analyze',
        log: analyzeLog1,
      );
      expect(prompt, startsWith('【自動検証 1/3】flutter analyze\n【エラー文言】'));
    });
  });

  group('CodingAutoLoop.observe: 行き来する繰り返し', () {
    const a = CodingAutoExecution(signature: 'A', body: 'a');
    const b = CodingAutoExecution(signature: 'B', body: 'b');

    test('直前と違っても、この周期で既に出た実行なら繰り返し', () {
      final memory = CodingFailureMemory()
        ..rememberAnswer(a.signature)
        ..rememberAnswer(b.signature);

      // A → B → A。直前は B。
      final observation = CodingAutoLoop.observe(
        relocationsUsed: 0,
        previous: b,
        current: a,
        seenBefore: memory.sawAnswer(a.signature),
      );

      expect(observation.action, CodingAutoLoopAction.relocate);
      expect(observation.memory?.signature, 'A');
    });

    test('移したあとの再発は止める', () {
      final observation = CodingAutoLoop.observe(
        relocationsUsed: 1,
        previous: b,
        current: a,
        seenBefore: true,
      );
      expect(observation.action, CodingAutoLoopAction.stopAuto);
    });

    test('初めての実行は覚えるだけ（従来どおり）', () {
      final observation = CodingAutoLoop.observe(
        relocationsUsed: 0,
        previous: b,
        current: a,
      );
      expect(observation.action, CodingAutoLoopAction.remember);
    });

    test('直前と同じ実行は従来どおり繰り返し', () {
      final observation = CodingAutoLoop.observe(
        relocationsUsed: 0,
        previous: a,
        current: a,
      );
      expect(observation.action, CodingAutoLoopAction.relocate);
    });
  });
}
