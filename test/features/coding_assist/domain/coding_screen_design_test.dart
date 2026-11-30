import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_screen_design.dart';

void main() {
  group('画面ID', () {
    test('1桁は0埋めし、全角・小文字をそろえる', () {
      expect(codingNormalizeScreenId('S3'), 'S03');
      expect(codingNormalizeScreenId('s03'), 'S03');
      expect(codingNormalizeScreenId('Ｓ０３'), 'S03');
      expect(codingNormalizeScreenId('S100'), isNull);
      expect(codingNormalizeScreenId('S00'), isNull);
      expect(codingNormalizeScreenId('X01'), isNull);
    });

    test('本文から読む。3桁と単語の一部は読まない', () {
      expect(codingExtractScreenIds('S3 と s05 と S3'), ['S03', 'S05']);
      expect(codingExtractScreenIds('S100 を見る'), isEmpty);
      expect(codingExtractScreenIds('Class3 を見る'), isEmpty);
      expect(codingExtractScreenIds('Ｓ０１を直す'), ['S01']);
    });

    test('採番は最大+1。欠番は詰めず、S99 の次は無い', () {
      expect(codingNextScreenId(const []), 'S01');
      expect(codingNextScreenId(const ['S01', 'S03']), 'S04');
      expect(codingNextScreenId(const ['S98']), 'S99');
      expect(codingNextScreenId(const ['S99']), isNull);
    });
  });

  group('整形', () {
    test('画面名は30文字まで。空は「画面」', () {
      expect(codingSanitizeScreenName('  ホーム\n画面  '), 'ホーム 画面');
      expect(codingSanitizeScreenName('あ' * 40).runes.length, 30);
      expect(codingSanitizeScreenName(' \n '), '画面');
    });

    test('役割は80文字まで', () {
      expect(codingSanitizeScreenRole('い' * 100).runes.length, 80);
      expect(codingSanitizeScreenRole('a\nb'), 'a b');
    });

    test('濁点の分解形は NFC にそろう', () {
      expect(codingScreenDesignNfc('か\u3099'), 'が');
      expect(codingScreenDesignNfc('ハ\u309A'), 'パ');
      expect(codingScreenDesignNfc('ウ\u3099'), 'ヴ');
    });

    test('表セルは | をエスケープし改行を空白にする', () {
      expect(codingEscapeScreenTableCell('a|b\nc'), r'a\|b c');
    });

    test('ファイル名', () {
      expect(codingScreenDesignFileName('S03', 'ホーム 画面'), 'S03_ホーム_画面.md');
      expect(codingScreenDesignFileName('S03', 'a/b:c'), 'S03_abc.md');
      expect(codingScreenDesignFileName('S03', '/'), 'S03_画面.md');
      expect(codingScreenDesignFileName('S03', '.x.'), 'S03_x.md');
    });
  });

  const listText = '''
# 画面一覧

人が書いた説明。

## 画面

| 画面ID | 画面名 | 役割 | 設計 |
|--------|--------|------|------|
| S01 | ログイン | メールとパスワードで入る | [S01_ログイン.md](./S01_ログイン.md) |
| S02 | ホーム | 一覧を見る | [S02_ホーム.md](./S02_ホーム.md) |

## 画面遷移

| 元 | 先 | 条件 |
|----|----|------|
| S01 | S02 | ログイン成功 |
| S02 | S01 | ログアウト |

末尾の説明。
''';

  group('画面一覧の読み取り', () {
    test('表を読む', () {
      final parse = codingParseScreenList(listText);
      expect(parse.broken, isFalse);
      expect(parse.screens.map((s) => s.id), ['S01', 'S02']);
      expect(parse.screens.first.designFile, 'S01_ログイン.md');
      expect(parse.transitions.length, 2);
    });

    test('空は壊れていない。表が無い本文は壊れている', () {
      expect(codingParseScreenList(null).broken, isFalse);
      expect(codingParseScreenList('  ').broken, isFalse);
      expect(codingParseScreenList('ただの文章').broken, isTrue);
    });

    test('ファイル名から ID と画面名だけを拾う', () {
      final screens = codingScreensFromFileNames([
        'S02_ホーム.md',
        'S01_ログイン_画面.md',
        'memo.md',
        'S1_x.md',
      ]);
      expect(screens.map((s) => s.id), ['S01', 'S02']);
      expect(screens.first.name, 'ログイン 画面');
    });
  });

  group('画面一覧の更新', () {
    test('一覧が無ければ作る。自身の ID を含む遷移も入る', () {
      final update = codingUpdateScreenList(
        currentText: null,
        id: 'S01',
        name: 'ログイン',
        role: '入る',
        designFile: 'S01_ログイン.md',
        transitions: const [
          CodingScreenTransition(from: 'S01', to: 'S01', condition: '再入力'),
          CodingScreenTransition(from: 'S01', to: 'S09', condition: '一覧に無い'),
        ],
      );
      expect(update.rebuilt, isTrue);
      final parse = codingParseScreenList(update.text);
      expect(parse.screens.single.id, 'S01');
      expect(parse.transitions.single.condition, '再入力');
      expect(update.warnings.single, contains('S09'));
    });

    test('新規は行を足し、表以外の本文は触らない', () {
      final update = codingUpdateScreenList(
        currentText: listText,
        id: 'S03',
        name: '設定',
        role: '設定する',
        designFile: 'S03_設定.md',
        transitions: const [
          CodingScreenTransition(from: 'S03', to: 'S02', condition: '戻る'),
          CodingScreenTransition(from: 'S02', to: 'S03', condition: '開く'),
        ],
      );
      expect(update.text, contains('人が書いた説明。'));
      expect(update.text, contains('末尾の説明。'));
      final parse = codingParseScreenList(update.text);
      expect(parse.screens.map((s) => s.id), ['S01', 'S02', 'S03']);
      expect(parse.transitions.length, 4);
      expect(
        parse.transitions.any((t) => t.from == 'S02' && t.to == 'S03'),
        isTrue,
      );
    });

    test('修正は画面名・役割を更新。元が当該画面の遷移は置き換え、他は消さない', () {
      final update = codingUpdateScreenList(
        currentText: listText,
        id: 'S01',
        name: 'サインイン',
        role: '新しい役割',
        designFile: 'S01_サインイン.md',
        transitions: const [
          CodingScreenTransition(from: 'S01', to: 'S02', condition: '成功'),
          CodingScreenTransition(from: 'S02', to: 'S01', condition: '重複'),
        ],
      );
      final parse = codingParseScreenList(update.text);
      final s01 = parse.screenById('S01')!;
      expect(s01.name, 'サインイン');
      expect(s01.role, '新しい役割');
      // ファイル名は変えない
      expect(s01.designFile, 'S01_ログイン.md');
      final out = parse.transitions.where((t) => t.from == 'S01').toList();
      expect(out.single.condition, '成功');
      // 先が当該画面で元が別の既存行は、同じ（元,先）があれば足さず、消さない
      final incoming = parse.transitions.where((t) => t.to == 'S01').toList();
      expect(incoming.length, 1);
      expect(incoming.single.condition, 'ログアウト');
    });

    test('遷移なしのときは既存の遷移に触らない', () {
      final update = codingUpdateScreenList(
        currentText: listText,
        id: 'S01',
        name: 'ログイン',
        role: '',
        designFile: 'S01_ログイン.md',
        transitions: const [],
      );
      expect(codingParseScreenList(update.text).transitions.length, 2);
    });

    test('遷移の表が無ければ足す', () {
      const noTransition = '''
# 画面一覧

## 画面

| 画面ID | 画面名 | 役割 | 設計 |
|--------|--------|------|------|
| S01 | ログイン |  | [S01_ログイン.md](./S01_ログイン.md) |
''';
      final update = codingUpdateScreenList(
        currentText: noTransition,
        id: 'S02',
        name: 'ホーム',
        role: '見る',
        designFile: 'S02_ホーム.md',
        transitions: const [
          CodingScreenTransition(from: 'S01', to: 'S02', condition: '成功'),
        ],
      );
      final parse = codingParseScreenList(update.text);
      expect(parse.screens.length, 2);
      expect(parse.transitions.single.to, 'S02');
    });

    test('| を含む役割でも表が壊れない', () {
      final update = codingUpdateScreenList(
        currentText: listText,
        id: 'S03',
        name: 'a|b',
        role: 'x|y',
        designFile: 'S03_ab.md',
        transitions: const [],
      );
      final parse = codingParseScreenList(update.text);
      expect(parse.broken, isFalse);
      final s03 = parse.screenById('S03')!;
      expect(s03.name, 'a|b');
      expect(s03.role, 'x|y');
    });

    test('壊れた表は作り直し、ファイル名走査の画面を残す', () {
      final update = codingUpdateScreenList(
        currentText: '壊れている',
        id: 'S02',
        name: 'ホーム',
        role: '見る',
        designFile: 'S02_ホーム.md',
        transitions: const [],
        rebuild: true,
        fallbackScreens: const [
          CodingScreenEntry(id: 'S01', name: 'ログイン', designFile: 'S01_ログイン.md'),
        ],
      );
      final parse = codingParseScreenList(update.text);
      expect(parse.screens.map((s) => s.id), ['S01', 'S02']);
    });
  });

  group('新規か修正かの判定', () {
    final screens = [
      const CodingScreenEntry(id: 'S01', name: 'ログイン'),
      const CodingScreenEntry(id: 'S02', name: 'ホーム'),
    ];

    CodingScreenResolution resolve(String body) =>
        codingResolveScreenTarget(body: body, screens: screens);

    test('一覧が無ければ新規', () {
      final r = codingResolveScreenTarget(body: 'なんでも', screens: const []);
      expect(r.kind, CodingScreenResolutionKind.createNew);
    });

    test('明示の形の ID は確認なしで修正', () {
      expect(resolve('S01: ボタンを下へ').kind, CodingScreenResolutionKind.modify);
      expect(resolve('  s1：ボタンを下へ').screenId, 'S01');
      expect(resolve('S02を修正して').kind, CodingScreenResolutionKind.modify);
      expect(resolve('次の S02の変更をお願い').screenId, 'S02');
    });

    test('空白区切りの ID は確認A', () {
      final r = resolve('S01 から進むホームを作って');
      // S01 と別画面（ホーム）の名前が両方あるので質問B
      expect(r.kind, CodingScreenResolutionKind.ask);
      final r2 = resolve('S01 ボタンを下へ');
      expect(r2.kind, CodingScreenResolutionKind.confirm);
      expect(r2.screenId, 'S01');
    });

    test('名前だけ一致は確認A。複数一致は質問B', () {
      final one = resolve('ログインのボタンを下へ');
      expect(one.kind, CodingScreenResolutionKind.confirm);
      expect(one.screenId, 'S01');
      final two = resolve('ログインから進むホームを作って');
      expect(two.kind, CodingScreenResolutionKind.ask);
      expect(two.candidateIds, ['S01', 'S02']);
    });

    test('一覧に無い ID は理由つきで質問B', () {
      final r = resolve('S09: 直して');
      expect(r.kind, CodingScreenResolutionKind.ask);
      expect(r.reason, contains('S09'));
    });

    test('複数 ID は質問B。何も無ければ質問B', () {
      expect(resolve('S01 と S02').kind, CodingScreenResolutionKind.ask);
      expect(resolve('┌──┐\n└──┘').kind, CodingScreenResolutionKind.ask);
    });
  });

  const reply = '''
前置き。
画面ID: S3
画面: ホーム
役割: 一覧を見る
目的: 一覧を見られる。

```text
┌──────┐
│ ホーム │
└──────┘
```

領域:
1. 画面名 — 表示テキスト
2. 一覧 — リスト

遷移:
- S03→S01: ログアウト
- S01->S03：ログイン成功
- 読めない行

未確定:
- なし
''';

  group('応答の読み取り', () {
    test('見出し・図・領域・遷移を読む', () {
      final draft = codingParseScreenDesignReply(reply)!;
      expect(draft.id, 'S3');
      expect(draft.name, 'ホーム');
      expect(draft.role, '一覧を見る');
      expect(draft.purpose, '一覧を見られる。');
      expect(draft.figures.length, 1);
      expect(draft.figures.single.text, contains('ホーム'));
      expect(draft.regions.map((r) => r.name), ['画面名', '一覧']);
      expect(draft.regions.first.detail, '表示テキスト');
      expect(draft.transitions.map((t) => t.toString()), [
        'S03→S01: ログアウト',
        'S01→S03: ログイン成功',
      ]);
      expect(draft.warnings.single, contains('読めない行'));
      expect(draft.unresolved, isEmpty);
    });

    test('完了の形。値は問わない。ツールや Patch が混ざっても形は完成', () {
      expect(codingScreenDesignReplyIsComplete(reply), isTrue);
      final mixed =
          '$reply\n```tool\n{"name":"read_file"}\n```\n'
          '*** Begin Patch\n*** Add File: a.dart\n+x\n*** End Patch\n';
      expect(codingScreenDesignReplyIsComplete(mixed), isTrue);
      final draft = codingParseScreenDesignReply(mixed)!;
      expect(draft.figures.length, 1);
      expect(draft.transitions.length, 2);
    });

    test('形が欠けたら不完全。2回目は緩い条件で採用', () {
      expect(codingScreenDesignReplyIsComplete('図だけ ┌─┐ └─┘'), isFalse);
      const noFence = '''
画面ID: S01
画面: ログイン
領域:
1. 名前 — x

┌──┐
│ x │
└──┘
''';
      expect(codingScreenDesignReplyIsComplete(noFence), isFalse);
      expect(codingScreenDesignReplyIsComplete(noFence, strict: false), isTrue);
      final draft = codingParseScreenDesignReply(noFence)!;
      expect(draft.figures.single.text, contains('┌'));
    });

    test('状態つきの図は最大3枚', () {
      const many = '''
画面ID: S01
画面: ログイン
目的: x
状態: 通常
```text
┌┐
└┘
```
状態: エラー
```text
┌┐
└┘
```
状態: 3
```text
┌┐
└┘
```
状態: 4
```text
┌┐
└┘
```
領域:
1. a — b
''';
      final draft = codingParseScreenDesignReply(many)!;
      expect(draft.figures.map((f) => f.state), ['通常', 'エラー', '3']);
      expect(draft.warnings, isNotEmpty);
    });

    test('見出しの装飾（# と **）を許す', () {
      const decorated = '''
**画面ID:** S02
## 画面： 設定
領域：
1. 設定 — 項目
```text
┌┐
└┘
```
''';
      final draft = codingParseScreenDesignReply(decorated)!;
      expect(draft.id, 'S02');
      expect(draft.name, '設定');
      expect(draft.regions.length, 1);
    });

    test('遷移なしと未確定', () {
      const none = '''
画面ID: S01
画面: ログイン
遷移:
- なし
未確定:
- 文言を決める
''';
      final draft = codingParseScreenDesignReply(none)!;
      expect(draft.transitionsNone, isTrue);
      expect(draft.unresolved, ['文言を決める']);
    });
  });

  group('画面ファイル', () {
    test('見出しを並べる', () {
      final draft = codingParseScreenDesignReply(reply)!;
      final text = codingBuildScreenDesignFile(
        id: 'S03',
        name: 'ホーム',
        role: '一覧を見る',
        draft: draft,
      );
      expect(text, startsWith('# S03 ホーム\n'));
      expect(text, contains('役割: 一覧を見る'));
      expect(text, contains('## 下絵'));
      expect(text, contains('```text\n┌──────┐'));
      expect(text, contains('1. 画面名 — 表示テキスト'));
      expect(text, contains('- S03→S01: ログアウト'));
      expect(text, contains('## 未確定\n\n- なし'));
    });

    test('前提ブロックとラベル', () {
      final context = codingBuildScreenDesignContext(
        id: 'S01',
        listText: '一覧本文',
        targetFileName: 'S01_ログイン.md',
        targetBody: '対象本文',
      );
      expect(context, contains('【画面ID】\nS01'));
      expect(context, contains('【画面一覧】\n一覧本文'));
      expect(context, contains('【修正対象の画面設計: S01_ログイン.md】\n対象本文'));
      expect(codingScreenDesignLabel(id: 'S03', isNew: true), '画面設計: S03 新規');
      expect(
        codingScreenDesignLabel(id: 'S01', name: 'ログイン', isNew: false),
        '画面設計: S01 ログイン 修正',
      );
    });
  });

  group('表示と添付ラベル', () {
    test('混ざったツールと Patch は表示から除く', () {
      const mixed =
          '画面ID: S01\n```tool\n{"name":"read_file"}\n```\n本文\n'
          '*** Begin Patch\n+x\n*** End Patch\n';
      final shown = codingScreenDesignDisplayText(mixed);
      expect(shown, contains('画面ID: S01'));
      expect(shown, contains('本文'));
      expect(shown, isNot(contains('read_file')));
      expect(shown, isNot(contains('Begin Patch')));
    });

    test('添付ラベルを読み戻す', () {
      expect(codingParseScreenDesignLabel('画面設計: S03 新規'), (
        id: 'S03',
        name: null,
        isNew: true,
      ));
      expect(codingParseScreenDesignLabel('画面設計: S01 ログイン 画面 修正'), (
        id: 'S01',
        name: 'ログイン 画面',
        isNew: false,
      ));
      expect(codingParseScreenDesignLabel('フォルダ構造: x'), isNull);
    });
  });
}
