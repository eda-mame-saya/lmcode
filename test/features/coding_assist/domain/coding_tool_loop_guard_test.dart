import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_fence_parser.dart';
import 'package:lmcode/features/coding_assist/domain/coding_generation_repeat.dart';
import 'package:lmcode/features/coding_assist/domain/coding_tool_loop_guard.dart';

String grepFence(String pattern, {String path = 'lib'}) =>
    '```tool\n{"name":"grep","args":{"pattern":"$pattern","path":"$path"}}\n```';

CodingToolCall grepCall(String pattern, {String path = 'lib'}) =>
    CodingToolCall(name: 'grep', args: {'pattern': pattern, 'path': path});

CodingToolCall readCall(String path) =>
    CodingToolCall(name: 'read_file', args: {'path': path});

/// 12 §4 A1: 小さいモデルがツール呼び出しを延々と並べる暴走を、生成中に切り、
/// 手前の有効な呼び出しだけを採用し、同じ呼び出しを二度実行しないこと。
void main() {
  group('codingToolCallSignature', () {
    test('引数の順序・空白・パス表記の違いを同じ呼び出しとして扱う', () {
      final a = codingToolCallSignature('grep', {
        'pattern': 'Colors',
        'path': 'lib',
      });
      final b = codingToolCallSignature('grep', {
        'path': './lib/',
        'pattern': ' Colors ',
      });
      expect(a, b);
    });

    test('regex と is_regex は同じ意味。偽なら付けないのと同じ', () {
      final plain = codingToolCallSignature('grep', {'pattern': 'a.b'});
      expect(
        codingToolCallSignature('grep', {'pattern': 'a.b', 'regex': false}),
        plain,
      );
      final regex = codingToolCallSignature('grep', {
        'pattern': 'a.b',
        'regex': true,
      });
      expect(
        codingToolCallSignature('grep', {'pattern': 'a.b', 'is_regex': 'true'}),
        regex,
      );
      expect(regex, isNot(plain));
    });

    test('pattern や path が違えば別の呼び出し', () {
      expect(
        codingToolCallSignature('grep', {'pattern': 'Color', 'path': 'lib'}),
        isNot(
          codingToolCallSignature('grep', {'pattern': 'Colors', 'path': 'lib'}),
        ),
      );
      expect(
        codingToolCallSignature('grep', {'pattern': 'Color', 'path': 'lib'}),
        isNot(
          codingToolCallSignature('grep', {'pattern': 'Color', 'path': 'test'}),
        ),
      );
    });

    test('ルートを指す path の書き方は同じ', () {
      expect(
        codingToolCallSignature('list_dir', {'path': '.'}),
        codingToolCallSignature('list_dir', {'path': ''}),
      );
    });
  });

  group('codingStreamCut: 報告された暴走（grep を延々と並べる）', () {
    // 「メインテーマカラーを変更したい。青にして」に対する Gemma 12B 級の出力。
    const patterns = [
      'Color',
      'Theme',
      'blue',
      'primary',
      'secondary',
      'accent',
      'Colors',
      'ThemeData',
      'ColorScheme',
    ];

    test('同じ grep が2回目に出た時点で切り、手前の呼び出しは採用する', () {
      final text = [
        for (final pattern in patterns) grepFence(pattern),
        for (var i = 0; i < 30; i++) grepFence('Colors'),
      ].join('\n');

      // 上限を外して、重複だけで切れることを確かめる。
      final cut = codingStreamCut(text, toolCallLimit: 0);

      expect(cut, isNotNull);
      expect(cut!.kind, CodingStreamCutKind.duplicateToolCall);
      expect(cut.actionable, isTrue);
      final calls = CodingFenceParser.parse(cut.kept).toolCalls;
      expect(calls.map((call) => call.args['pattern']), patterns);
    });

    test('既定では上限の6件で切る（7件目の grep は採用しない）', () {
      final text = [
        for (final pattern in patterns) grepFence(pattern),
        for (var i = 0; i < 30; i++) grepFence('Colors'),
      ].join('\n');

      final cut = codingStreamCut(text);

      expect(cut, isNotNull);
      expect(cut!.kind, CodingStreamCutKind.tooManyToolCalls);
      final calls = CodingFenceParser.parse(cut.kept).toolCalls;
      expect(calls, hasLength(codingToolCallsPerReply));
      expect(
        calls.map((call) => call.args['pattern']),
        patterns.take(codingToolCallsPerReply),
      );
    });

    test('生成の途中（2回目の grep を書き終えた直後）でも切れる', () {
      final head = [grepFence('Color'), grepFence('Colors')].join('\n');
      expect(codingStreamCut(head), isNull);

      final cut = codingStreamCut('$head\n${grepFence('Colors')}\n```tool\n{"na');

      expect(cut, isNotNull);
      expect(cut!.kind, CodingStreamCutKind.duplicateToolCall);
      expect(CodingFenceParser.parse(cut.kept).toolCalls, hasLength(2));
      // 書きかけのフェンスは残さない。
      expect(cut.kept, head);
    });

    test('フェンスを付けず JSON 行だけを繰り返しても切る', () {
      const line = '{"name":"grep","args":{"pattern":"Colors","path":"lib"}}';
      final text = [
        grepFence('Color'),
        for (var i = 0; i < 20; i++) line,
        '',
      ].join('\n');

      final cut = codingStreamCut(text);

      expect(cut, isNotNull);
      expect(cut!.kind, CodingStreamCutKind.repeatedLines);
      // 1行目は残る。繰り返しの2回目以降を落とす。
      expect(line.allMatches(cut.kept).length, 1);
      expect(cut.actionable, isTrue);
    });
  });

  group('codingStreamCut: 繰り返しの検知', () {
    test('普通の応答は切らない', () {
      final text = [
        'テーマの定義を探します。',
        grepFence('ThemeData'),
        grepFence('ColorScheme'),
      ].join('\n');
      expect(codingStreamCut(text), isNull);
    });

    test('短い行の連続（閉じ括弧など）は繰り返しにしない', () {
      final text = [
        '*** Begin Patch',
        '*** Update File: lib/a.dart',
        '@@',
        for (var i = 0; i < 10; i++) '+  }',
        '*** End Patch',
        '',
      ].join('\n');
      expect(codingStreamCut(text), isNull);
    });

    test('途中に同じ行が続いても、そのあと別の内容へ進んでいれば切らない', () {
      final text = [
        for (var i = 0; i < 8; i++) '- 同じ見出しの行です',
        '別の内容に進みました。',
        '',
      ].join('\n');
      expect(codingStreamCut(text), isNull);
    });

    test('複数行のまとまりが3回続いたら2回目の頭で切る', () {
      const block =
          '次に関連するファイルの内容を確認していきます。\n'
          'テーマの定義がどこにあるかを確認する必要があります。';
      final text = '調査します。\n$block\n$block\n$block\n';

      final cut = codingStreamCut(text);

      expect(cut, isNotNull);
      expect(cut!.kind, CodingStreamCutKind.repeatedLines);
      expect(cut.kept, '調査します。\n$block');
      expect(cut.actionable, isFalse);
    });

    test('同じ段落が3回出たら（従来の検知）2回目の頭で切る', () {
      final paragraph = '同じ説明を繰り返しています。' * 4;
      final text = '$paragraph\n\n別の文。\n\n$paragraph\n\n別の文2。\n\n$paragraph';
      expect(codingGenerationRepeats(text), isTrue);

      final cut = codingStreamCut(text);

      expect(cut, isNotNull);
      expect(cut!.kind, CodingStreamCutKind.repeatedParagraph);
      expect(cut.kept, '$paragraph\n\n別の文。');
    });

    test('閉じた Patch に加え、救済できる書きかけ Patch も残す', () {
      const done =
          '*** Begin Patch\n'
          '*** Update File: lib/a.dart\n'
          '@@\n'
          '-old\n'
          '+new\n'
          '*** End Patch';
      final text = [
        done,
        '*** Begin Patch',
        '*** Update File: lib/b.dart',
        '@@',
        for (var i = 0; i < 12; i++) '+  final value = compute();',
        '',
      ].join('\n');

      final cut = codingStreamCut(text);

      expect(cut, isNotNull);
      expect(cut!.actionable, isTrue);
      expect(cut.kept, contains('lib/a.dart'));
      expect(cut.kept, contains('lib/b.dart'));
      final patches = CodingFenceParser.parse(cut.kept).patches;
      expect(
        patches.map((p) => p.relativePath).toList(),
        ['lib/a.dart', 'lib/b.dart'],
      );
    });

    test('見出しの無い書きかけ Patch は落とす', () {
      const done =
          '*** Begin Patch\n'
          '*** Update File: lib/a.dart\n'
          '@@\n'
          '-old\n'
          '+new\n'
          '*** End Patch';
      final text = [
        done,
        '*** Begin Patch',
        '@@',
        for (var i = 0; i < 12; i++) 'テーマカラーを確認します。',
        '',
      ].join('\n');

      final cut = codingStreamCut(text);

      expect(cut, isNotNull);
      expect(cut!.kept, done);
      expect(cut.actionable, isTrue);
      expect(
        CodingFenceParser.parse(cut.kept).patches.single.relativePath,
        'lib/a.dart',
      );
    });

    test('繰り返しの手前に何も無ければ採用できない', () {
      final text = [
        for (var i = 0; i < 10; i++) 'テーマカラーを確認します。',
        '',
      ].join('\n');

      final cut = codingStreamCut(text);

      expect(cut, isNotNull);
      expect(cut!.actionable, isFalse);
    });
  });

  group('CodingFenceParser: 末尾の閉じ忘れ', () {
    test('閉じの ``` が無くても、中身が読める tool は呼び出しにする', () {
      const reply =
          '定義を探します。\n'
          '```tool\n'
          '{"name":"grep","args":{"pattern":"ThemeData","path":"lib"}}';

      final parsed = CodingFenceParser.parse(reply);

      expect(parsed.toolCalls.single.name, 'grep');
      // 表示文に、閉じ忘れた生の JSON を残さない。
      expect(parsed.displayText, startsWith('定義を探します。'));
      expect(parsed.displayText.contains('```tool'), isFalse);
      expect(parsed.displayText.contains('"name"'), isFalse);
    });

    test('途中で切れた JSON は呼び出しにしない', () {
      const reply = '```tool\n{"name":"grep","args":{"pattern":"The';
      expect(CodingFenceParser.parse(reply).toolCalls, isEmpty);
    });

    test('閉じたフェンスのあとに開いたフェンスがあれば両方拾う', () {
      final reply =
          '${grepFence('Color')}\n'
          '```tool\n'
          '{"name":"list_dir","args":{"path":"lib"}}';
      final calls = CodingFenceParser.parse(reply).toolCalls;
      expect(calls.map((call) => call.name), ['grep', 'list_dir']);
    });
  });

  group('codingMalformedToolFenceCount', () {
    test('読めない tool フェンスを数える', () {
      const reply =
          '```tool\ngrep Colors lib\n```\n'
          '```tool\n{"name":"grep","args":{"pattern":"a"}}\n```';
      expect(codingMalformedToolFenceCount(reply), 1);
      expect(CodingFenceParser.parse(reply).toolCalls, hasLength(1));
    });

    test('読めるフェンスだけなら 0', () {
      expect(codingMalformedToolFenceCount(grepFence('a')), 0);
      expect(codingMalformedToolFenceCount('ツールは使いません。'), 0);
    });
  });

  group('codingPlanToolBatch', () {
    bool neverRead(String path) => false;

    test('同じ応答の重複は1件だけ実行する', () {
      final plan = codingPlanToolBatch(
        [grepCall('Colors'), grepCall('Colors'), grepCall('Theme')],
        ledger: CodingToolLedger(),
        alreadyRead: neverRead,
      );

      expect(plan.execute.map((call) => call.args['pattern']), [
        'Colors',
        'Theme',
      ]);
      expect(plan.skipped.single.reason, CodingToolSkipReason.duplicateInReply);
      expect(plan.noProgress, isFalse);
    });

    test('このターンで実行済みの呼び出しは実行しない', () {
      final ledger = CodingToolLedger()
        ..record(grepCall('Colors'), 'lib/main.dart:3:  Colors.red');

      final plan = codingPlanToolBatch(
        [grepCall('Colors', path: './lib/'), grepCall('ThemeData')],
        ledger: ledger,
        alreadyRead: neverRead,
      );

      expect(plan.execute.single.args['pattern'], 'ThemeData');
      expect(plan.skipped.single.reason, CodingToolSkipReason.alreadyRun);
      expect(plan.noProgress, isFalse);
    });

    test('実行済みの呼び出しだけなら進捗なし', () {
      final ledger = CodingToolLedger()
        ..record(grepCall('Colors'), 'ヒットなし（literal: Colors）');

      final plan = codingPlanToolBatch(
        [grepCall('Colors'), grepCall('Colors')],
        ledger: ledger,
        alreadyRead: neverRead,
      );

      expect(plan.execute, isEmpty);
      expect(plan.skipped, hasLength(2));
      expect(plan.noProgress, isTrue);
    });

    test('上限を超えた分は実行しない', () {
      final plan = codingPlanToolBatch(
        [for (var i = 0; i < 9; i++) grepCall('p$i')],
        ledger: CodingToolLedger(),
        alreadyRead: neverRead,
      );

      expect(plan.execute, hasLength(codingToolCallsPerReply));
      expect(plan.skipped, hasLength(3));
      expect(
        plan.skipped.every(
          (skip) => skip.reason == CodingToolSkipReason.overLimit,
        ),
        isTrue,
      );
    });

    test('既読の read_file は実行側へ渡すが、それだけなら進捗なし', () {
      final plan = codingPlanToolBatch(
        [readCall('lib/main.dart')],
        ledger: CodingToolLedger(),
        alreadyRead: (path) => path == 'lib/main.dart',
      );

      expect(plan.execute, hasLength(1));
      expect(plan.noProgress, isTrue);
    });

    test('未読の read_file が1件でもあれば進捗あり', () {
      final ledger = CodingToolLedger()..record(grepCall('Colors'), 'ヒットなし');
      final plan = codingPlanToolBatch(
        [grepCall('Colors'), readCall('lib/theme.dart')],
        ledger: ledger,
        alreadyRead: (path) => false,
      );

      expect(plan.execute.single.name, 'read_file');
      expect(plan.noProgress, isFalse);
    });

    test('呼び出しが無い応答は進捗なしにしない', () {
      final plan = codingPlanToolBatch(
        const [],
        ledger: CodingToolLedger(),
        alreadyRead: neverRead,
      );
      expect(plan.noProgress, isFalse);
    });
  });

  group('CodingToolLedger', () {
    test('grep の結果を件数と主なファイルに要約する', () {
      final ledger = CodingToolLedger()
        ..record(
          grepCall('Colors'),
          'lib/main.dart:10:    primarySwatch: Colors.red,\n'
          'lib/main.dart:22:    color: Colors.white,\n'
          'lib/theme/app_theme.dart:5:  static const seed = Colors.red;',
        );

      final entry = ledger.entries.single;
      expect(entry.label, 'grep "Colors" (lib)');
      expect(entry.outcome, '3件: lib/main.dart(2), lib/theme/app_theme.dart(1)');
    });

    test('ヒットなしと上限到達を区別する', () {
      final ledger = CodingToolLedger()
        ..record(grepCall('accent'), 'ヒットなし（literal: accent）')
        ..record(grepCall('Color'), 'lib/a.dart:1:Color x;\n…（上限 40）');

      expect(ledger.entries[0].outcome, 'ヒットなし');
      expect(ledger.entries[1].outcome, startsWith('1件以上'));
    });

    test('read_file は記録しない（既読はツール側が管理する）', () {
      final ledger = CodingToolLedger()..record(readCall('lib/a.dart'), '本文');
      expect(ledger.isEmpty, isTrue);
    });

    test('grep と list_dir は1回で済み。言語サーバのツールは1回やり直せる', () {
      final ledger = CodingToolLedger();
      final hover = CodingToolCall(
        name: 'hover',
        args: {'path': 'lib/a.dart', 'line': 3, 'symbol': 'foo'},
      );
      final hoverSig = codingToolCallSignature(hover.name, hover.args);
      final grepSig = codingToolCallSignature('grep', grepCall('a').args);

      ledger
        ..record(grepCall('a'), 'ヒットなし')
        ..record(hover, '言語サーバが未起動です');
      expect(ledger.hasRun(grepSig), isTrue);
      expect(ledger.hasRun(hoverSig), isFalse);

      ledger.record(hover, '言語サーバが未起動です');
      expect(ledger.hasRun(hoverSig), isTrue);
    });

    test('ヒットの多いファイルから順に候補を返す', () {
      final ledger = CodingToolLedger()
        ..record(
          grepCall('Colors'),
          'lib/main.dart:10:a\nlib/main.dart:11:b\nlib/widgets/x.dart:1:c',
        )
        ..record(
          grepCall('ThemeData'),
          'lib/theme.dart:1:a\nlib/main.dart:20:b\nbuild/gen.dart:1:c',
        );

      expect(ledger.topHitFiles(limit: 2), ['lib/main.dart', 'lib/widgets/x.dart']);
      expect(
        ledger.topHitFiles(accept: (path) => !path.startsWith('build/')),
        ['lib/main.dart', 'lib/widgets/x.dart', 'lib/theme.dart'],
      );
    });

    test('報告に、実行済みの一覧と実行しなかった理由を載せる', () {
      final ledger = CodingToolLedger()
        ..record(grepCall('Colors'), 'lib/main.dart:10:a')
        ..record(grepCall('accent'), 'ヒットなし（literal: accent）');
      final plan = codingPlanToolBatch(
        [grepCall('Colors'), grepCall('Colors'), grepCall('Colors')],
        ledger: ledger,
        alreadyRead: (path) => false,
      );

      final report = ledger.report(
        skipped: plan.skipped,
        noProgress: plan.noProgress,
        nextHint: codingToolLedgerNextHint(omitReadFile: false),
      );

      expect(report, startsWith('【ツールの記録】'));
      expect(report, contains('- grep "Colors" (lib) → 1件: lib/main.dart(1)'));
      expect(report, contains('- grep "accent" (lib) → ヒットなし'));
      expect(report, contains('【実行しなかった呼び出し】'));
      // 同じ理由の同じ呼び出しは1行に畳む。
      expect(report, contains('grep "Colors" (lib)（実行済み。結果は上の記録） ×3'));
      expect(report, contains('新しく実行した呼び出しは無い'));
      expect(report, contains('read_file で開く'));
    });

    test('自動実行で read_file を使わない設定では「不足:」を案内する', () {
      final hint = codingToolLedgerNextHint(omitReadFile: true);
      expect(hint, contains('不足:'));
      expect(hint.contains('read_file'), isFalse);
    });

    test('一覧は新しい12件まで。古い分は件数だけ', () {
      final ledger = CodingToolLedger();
      for (var i = 0; i < 15; i++) {
        ledger.record(grepCall('p$i'), 'ヒットなし');
      }
      final lines = ledger.summaryLines();
      expect(lines, hasLength(codingToolLedgerReportEntries + 1));
      expect(lines.first, contains('3 件は省略'));
      expect(lines.last, contains('"p14"'));
    });
  });

  group('codingEffectiveToolCallLimit（パターン連動）', () {
    test('軽快（読取3）は上限4、標準（読取5）は K08 まで', () {
      expect(codingEffectiveToolCallLimit(readFilesPerBatch: 3), 4);
      expect(codingEffectiveToolCallLimit(readFilesPerBatch: 5), 6);
      expect(codingEffectiveToolCallLimit(readFilesPerBatch: 5), codingToolCallsPerReply);
    });

    test('読取バッチよりは小さくしない', () {
      expect(codingEffectiveToolCallLimit(readFilesPerBatch: 10), 10);
    });
  });

  group('codingIsSearchOnlyBatch', () {
    test('grep／list_dir だけなら真。read_file が混ざれば偽', () {
      expect(
        codingIsSearchOnlyBatch([
          grepCall('Colors'),
          CodingToolCall(name: 'list_dir', args: {'path': 'lib'}),
        ]),
        isTrue,
      );
      expect(
        codingIsSearchOnlyBatch([grepCall('Colors'), readCall('lib/a.dart')]),
        isFalse,
      );
      expect(codingIsSearchOnlyBatch(const []), isFalse);
    });
  });

  group('止めたときの案内', () {
    test('調べた内容と、候補ファイルのリンクを載せる', () {
      final ledger = CodingToolLedger()
        ..record(grepCall('Colors'), 'lib/main.dart:10:a');

      final text = codingNoProgressStopText(
        ledger: ledger,
        candidates: const ['lib/main.dart'],
      );

      expect(text, contains('同じツール呼び出しが続いたため'));
      expect(text, contains('ファイルは変更していません'));
      expect(text, contains('【ここまでの調査】'));
      expect(text, contains('[lib/main.dart](coding-file:lib/main.dart)'));
      expect(text, contains('【次にやること】'));
    });

    test('検索だけが続いたときは理由を変える', () {
      final text = codingNoProgressStopText(
        ledger: CodingToolLedger(),
        searchOnly: true,
      );
      expect(text, contains('grep／list_dir だけの調査が続いたため'));
    });

    test('ステップ上限で止めたときは理由を変える', () {
      final text = codingNoProgressStopText(
        ledger: CodingToolLedger(),
        stepLimit: true,
      );
      expect(text, contains('ステップ上限まで続いたため'));
      expect(text.contains('【ここまでの調査】'), isFalse);
    });

    test('アプリが開いたファイルを知らせる', () {
      final note = codingAppRetrievalNote(['lib/main.dart', 'lib/theme.dart']);
      expect(note, startsWith('【アプリ】'));
      expect(note, contains('- lib/main.dart'));
      expect(note, contains('- lib/theme.dart'));
    });
  });
}
