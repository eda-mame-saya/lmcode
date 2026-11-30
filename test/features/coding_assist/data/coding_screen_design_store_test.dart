import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/data/coding_screen_design_store.dart';
import 'package:lmcode/features/coding_assist/domain/coding_screen_design.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('lmcode_screen_');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  CodingScreenDesignSaveRequest request({
    String id = 'S01',
    bool isNew = true,
    Set<String> unsaved = const {},
    bool rebuild = false,
    String name = 'ログイン',
  }) {
    return CodingScreenDesignSaveRequest(
      id: id,
      isNew: isNew,
      name: name,
      role: '入る',
      designFile: codingScreenDesignFileName(id, name),
      fileContent: '# $id $name\n',
      transitions: [CodingScreenTransition(from: id, to: id, condition: '再')],
      unsavedPaths: unsaved,
      rebuildList: rebuild,
    );
  }

  String path(String rel) => p.joinAll([temp.path, ...rel.split('/')]);

  test('送信前は何も作らない。document が無くても S01', () async {
    final store = CodingScreenDesignStore(temp.path);
    final snap = await store.load();
    expect(snap.screens, isEmpty);
    expect(snap.nextId, 'S01');
    expect(await Directory(path('document')).exists(), isFalse);
  });

  test('保存するとフォルダ・一覧・画面ファイルができる', () async {
    final store = CodingScreenDesignStore(temp.path);
    final result = await store.save(request());
    expect(result.ok, isTrue, reason: result.error);
    expect(
      await File(path('$codingScreenDesignDir/S01_ログイン.md')).exists(),
      isTrue,
    );
    final list = await File(path(codingScreenListPath)).readAsString();
    expect(codingParseScreenList(list).screens.single.id, 'S01');
    final snap = await store.load();
    expect(snap.nextId, 'S02');
  });

  test('新規で保存先が既にあれば上書きしない', () async {
    final store = CodingScreenDesignStore(temp.path);
    await store.save(request());
    final again = await store.save(request());
    expect(again.ok, isFalse);
    expect(again.error, contains('上書きしません'));
  });

  test('未保存タブがあれば書かない', () async {
    final store = CodingScreenDesignStore(temp.path);
    final result = await store.save(request(unsaved: {codingScreenListPath}));
    expect(result.ok, isFalse);
    expect(await Directory(path('document')).exists(), isFalse);
  });

  test('修正は画面ファイルを置き換え、人が編集した一覧の他の行を残す', () async {
    final store = CodingScreenDesignStore(temp.path);
    await store.save(request());
    await store.save(request(id: 'S02', name: 'ホーム'));
    final listFile = File(path(codingScreenListPath));
    final edited = (await listFile.readAsString()).replaceFirst(
      '# 画面一覧',
      '# 画面一覧\n\n人が足した説明',
    );
    await listFile.writeAsString(edited);
    final result = await store.save(request(isNew: false, name: 'ログイン'));
    expect(result.ok, isTrue, reason: result.error);
    final after = await listFile.readAsString();
    expect(after, contains('人が足した説明'));
    expect(codingParseScreenList(after).screens.length, 2);
  });

  test('一覧の書き込みに失敗したら画面ファイルとディレクトリを戻す（新規）', () async {
    final store = CodingScreenDesignStore(
      temp.path,
      write: (target, content) async {
        if (target.endsWith('画面一覧.md')) throw const FileSystemException('x');
        await File(target).writeAsString(content);
      },
    );
    final result = await store.save(request());
    expect(result.ok, isFalse);
    expect(result.error, contains('元へ戻しました'));
    expect(
      await File(path('$codingScreenDesignDir/S01_ログイン.md')).exists(),
      isFalse,
    );
    expect(await Directory(path('document')).exists(), isFalse);
  });

  test('一覧の書き込みに失敗したら元の本文を書き戻す（修正）', () async {
    final ok = CodingScreenDesignStore(temp.path);
    await ok.save(request());
    final designFile = File(path('$codingScreenDesignDir/S01_ログイン.md'));
    await designFile.writeAsString('元の本文');
    final failing = CodingScreenDesignStore(
      temp.path,
      write: (target, content) async {
        if (target.endsWith('画面一覧.md')) throw const FileSystemException('x');
        await File(target).writeAsString(content);
      },
    );
    final result = await failing.save(request(isNew: false));
    expect(result.ok, isFalse);
    expect(await designFile.readAsString(), '元の本文');
  });

  test('壊れた一覧は確認なしに作り直さない。確認後は作り直す', () async {
    await Directory(path(codingScreenDesignDir)).create(recursive: true);
    await File(path(codingScreenListPath)).writeAsString('壊れている');
    await File(path('$codingScreenDesignDir/S01_ログイン.md')).writeAsString('x');
    final store = CodingScreenDesignStore(temp.path);
    final snap = await store.load();
    expect(snap.listBroken, isTrue);
    expect(snap.screens.single.id, 'S01');
    expect(snap.nextId, 'S02');
    final blocked = await store.save(request(id: 'S02', name: 'ホーム'));
    expect(blocked.needsListRebuild, isTrue);
    expect(await File(path(codingScreenListPath)).readAsString(), '壊れている');
    final done = await store.save(
      request(id: 'S02', name: 'ホーム', rebuild: true),
    );
    expect(done.ok, isTrue, reason: done.error);
    final list = codingParseScreenList(
      await File(path(codingScreenListPath)).readAsString(),
    );
    expect(list.screens.map((s) => s.id), ['S01', 'S02']);
  });

  test('一覧の設計リンクを優先してファイル名を決める', () async {
    final store = CodingScreenDesignStore(temp.path);
    final name = await store.designFileFor(
      id: 'S01',
      name: '改名後',
      entry: const CodingScreenEntry(
        id: 'S01',
        name: '改名後',
        designFile: 'S01_ログイン.md',
      ),
    );
    expect(name, 'S01_ログイン.md');
    final derived = await store.designFileFor(id: 'S04', name: 'ホーム');
    expect(derived, 'S04_ホーム.md');
  });
}
